import Foundation
import Combine

/// 一行歌词（带时间戳，秒）
struct LyricLine {
    let time: TimeInterval
    let text: String
    /// 【v2.4.2】预计算归一化文本：去重/比对从「每次遍历字符」变成「一次字符串相等」，
    /// 避免歌词区每帧调用 normalize 导致主线程卡顿。
    let norm: String
}

/// 歌词服务：按「歌名 + 歌手 + 时长」联网搜索并解析 LRC，按播放进度取当前行。
///
/// 设计原则（吸取 MediaRemote ABI 崩溃的教训）：
/// 1. 纯 Foundation + URLSession，不碰任何私有 API；
/// 2. 全程异步、失败静默降级为「暂无歌词」，绝不影响表盘/地图；
/// 3. 内存 + 磁盘缓存，同一首歌只请求一次；
/// 4. 【v2.4.2】搜索结果按时长校验，杜绝「匹配到另一版伴奏/Live，歌词整首错位」。
final class LyricsService: ObservableObject {

    static let shared = LyricsService()

    @Published private(set) var lines: [LyricLine] = []
    @Published private(set) var loadedTitle: String = ""
    /// 正在加载（UI 可显示「加载中」而不是「暂无歌词」）
    @Published private(set) var loading: Bool = false

    private var cache: [String: [LyricLine]] = [:]
    private var lastKey: String = ""
    private var task: URLSessionDataTask?

    /// 【v2.13.1 歌词防闪】稳定身份锁：某些音乐 App（网易云「有声歌词」）会把
    /// *当前歌词行* 当成 NowPlaying 的 title 上报，导致 title 每句都变（截图中
    /// 「他淡淡的」「多数时候生活剧情能有多平」其实都是歌词，不是歌名）。
    /// 一旦用某首歌成功加载歌词，就锁住 artist+durationBucket；此后同歌手同长度的
    /// title 抖动一律视为同一首歌，直接复用已加载歌词，不再重新联网搜索。
    private var lockedIdentity: String = ""
    /// 上次请求的歌手（稳定锚点，与抖动的 title 无关）
    private var lastArtist: String = ""
    /// 防抖任务：title 快速抖动时只处理最后一次
    private var debounceWork: DispatchWorkItem?
    /// 请求代际：切歌后旧回调一律丢弃，避免两次搜索结果互相覆盖造成歌词错乱
    private var generation: Int = 0
    /// 失败冷却：同一首歌 30s 内不重复请求（避免反复失败拖慢主线程）
    private var failedAt: [String: Date] = [:]
    /// 【v2.13.1】按稳定身份（歌手+时长）的失败冷却，防止换个歌词行 title 反复搜
    private var failedIdentityAt: [String: Date] = [:]
    /// 【v2.13.1】上一次请求的稳定身份，用于识别"歌词行当 title"的抖动
    private var lastArtistIdentity: String = ""
    /// 【v2.13.1】正在请求的稳定身份，加载成功后提升为 lockedIdentity
    private var pendingIdentity: String = ""

    // 取行结果缓存（同一时刻被多处调用时只算一次）
    private var cacheT: TimeInterval = -9999
    private var cacheDelay: TimeInterval = -9999
    private var cacheResult: (prev: String, cur: String, next: String) = ("", "", "")

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 12
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        // 歌词请求不该和音乐播放抢带宽/连接：低优先级
        cfg.httpMaximumConnectionsPerHost = 2
        cfg.networkServiceType = .background
        return URLSession(configuration: cfg)
    }()

    private let io = DispatchQueue(label: "lyrics.io", qos: .utility)

    private init() {}

    // MARK: - 请求

    /// 播放曲目变化时调用；同一首不会重复请求。
    /// - Parameter duration: 播放器给出的总时长（秒），用于在搜索结果里挑「同一版本」，0 表示未知。
    func request(title: String, artist: String, duration: TimeInterval = 0) {
        let rawTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawTitle.isEmpty else { return }
        let cleanTitle = Self.cleanTitle(rawTitle)
        let cleanArtist = Self.cleanArtist(artist)
        // 时长按 5 秒分桶参与 key：时长未知→已知时会补一次请求；
        // 同一版本时长抖动（236.1/236.4）不会反复重搜。
        let durBucket = duration > 30 ? Int((duration / 5).rounded()) : 0
        let key = "\(Self.normalize(cleanTitle))|\(Self.normalize(cleanArtist))|\(durBucket)"
        // 【v2.13.1】稳定身份只看歌手+时长，不含抖动的 title
        let identity = "\(Self.normalize(cleanArtist))|\(durBucket)"

        // ① 已成功加载过同一首歌（同歌手同长度），title 抖动 → 直接复用，绝不重搜
        if !lockedIdentity.isEmpty, identity == lockedIdentity, !lines.isEmpty {
            lastKey = key
            return
        }
        // ② 新 title 命中已加载歌词里的某一行（网易云把歌词行当 title 上报）→ 抖动，忽略
        if !lines.isEmpty, identity == lastArtistIdentity,
           lines.contains(where: { Self.isSameLine($0.text, cleanTitle) || $0.text.contains(cleanTitle) }) {
            lastKey = key
            return
        }
        // ③ 冷启动/时长未知(0)时歌手可能还没上来，先记住；等歌手稳定再判抖动
        lastArtistIdentity = identity

        if key == lastKey { return }
        // 冷却中：不重复打网络（不写 lastKey，30s 后同一首还能自动重试）
        if let t = failedAt[key], Date().timeIntervalSince(t) < 30 {
            return
        }
        if let t = failedIdentityAt[identity], Date().timeIntervalSince(t) < 30 {
            return
        }

        // 【v2.13.1 防抖】title 连续抖动（整首歌词逐句上报）时，0.7s 内只响应最后一次，
        // 避免每句歌词都触发一次「加载中→搜不到→暂无歌词」的闪烁。
        debounceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.lastKey != key else { return }
            self.performRequest(key: key, identity: identity, title: cleanTitle,
                                artist: cleanArtist, duration: duration)
        }
        debounceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
    }

    /// 真正执行请求（从 request 拆出，便于防抖调用）
    private func performRequest(key: String, identity: String, title: String,
                                artist: String, duration: TimeInterval) {
        if key == lastKey { return }
        if let cached = cache[key], !cached.isEmpty {
            lastKey = key
            lockedIdentity = identity
            publish(cached, title: title)
            return
        }
        // 命中磁盘缓存：立刻显示，零网络（磁盘读取放到 io 队列，主线程不做 IO）
        lastKey = key
        pendingIdentity = identity
        let snapKey = key
        let snapTitle = title
        io.async { [weak self] in
            guard let self else { return }
            let disk = Self.loadDisk(key: snapKey)
            DispatchQueue.main.async {
                guard self.lastKey == snapKey else { return }
                if let disk, !disk.isEmpty {
                    self.cache[snapKey] = disk
                    self.lockedIdentity = identity
                    self.publish(disk, title: snapTitle)
                } else {
                    self.startNetwork(key: snapKey, title: snapTitle, artist: artist, duration: duration)
                }
            }
        }
    }

    /// 真正的联网搜索（在主线程只做参数拼装，网络在 URLSession 线程）
    private func startNetwork(key: String, title: String, artist: String, duration: TimeInterval) {
        generation += 1
        loading = true
        // 【v2.13.1】搜索词优先用「稳定歌手信息」而非抖动的 title：
        // 网易云「有声歌词」会把当前歌词行当成 title 上报（截图里「他淡淡的」等），
        // 拿它去搜必然搜不到 → 一直闪「加载中/暂无歌词」。
        // artist 常含「歌手--歌名」，把 -- 转空格即得标准「歌手 歌名」搜索词。
        let kw = Self.searchKeyword(title: title, artist: artist)
        // 第一轮：歌手 + 歌名（命中率最高）；没找到同版本再退到「只搜歌名」。
        // 这是解决「搜到别人翻唱 → 歌词整首错位」的关键：多一轮候选池 + 时长硬校验。
        search(keyword: kw, key: key, title: title, artist: artist,
               duration: duration, gen: generation, allowFallback: true)
    }

    /// 构造稳健搜索词：artist 若含「歌手--歌名/专辑」，转成「歌手 歌名」；
    /// 仅当 artist 是纯歌手名时才拼上 title。
    static func searchKeyword(title: String, artist: String) -> String {
        let a = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !a.isEmpty else { return title }
        // 含 -- / — / 破折号：说明已带歌名/专辑，直接把它当搜索词（分隔符转空格）
        var normalized = a
        for sep in ["--", "——", "—", "-"] {
            normalized = normalized.replacingOccurrences(of: sep, with: " ")
        }
        normalized = normalized.replacingOccurrences(of: "  ", with: " ")
        normalized = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        // 若归一化后 artist 已明显比 title 长（含附加信息），直接用它，避免歌词行污染
        if normalized.count > title.count { return normalized }
        return "\(a) \(title)"
    }

    /// 从「歌手--歌名」里提取歌名部分（用于 title 是歌词行时兜底匹配）。
    static func songName(fromArtist artist: String) -> String {
        var a = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        for sep in ["--", "——", "—"] {
            if let r = a.range(of: sep) {
                a = String(a[r.upperBound...])
                break
            }
        }
        return a.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func search(keyword: String, key: String, title: String, artist: String,
                        duration: TimeInterval, gen: Int, allowFallback: Bool) {
        guard let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://music.163.com/api/search/get/web?s=\(encoded)&type=1&offset=0&limit=10") else {
            if allowFallback {
                search(keyword: title, key: key, title: title, artist: artist,
                       duration: duration, gen: gen, allowFallback: false)
            } else {
                fail(key: key)
            }
            return
        }

        let t = session.dataTask(with: url) { [weak self] data, _, _ in
            guard let self, gen == self.generation else { return }
            let songs: [[String: Any]] = {
                guard let data,
                      let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                      let result = json["result"] as? [String: Any],
                      let list = result["songs"] as? [[String: Any]] else { return [] }
                return list
            }()

            // 【v2.13.1】title 可能是被当成歌名上报的歌词行，与真实歌名无关。
            // 若按 title 匹配不到，再用 artist 里提取的歌名（如「许嵩--忽略不计」→「忽略不计」）重试。
            let picked: Int?
            if let p = Self.pickSong(songs, duration: duration, artist: artist, title: title) {
                picked = p
            } else {
                picked = Self.pickSong(songs, duration: duration, artist: artist,
                                       title: Self.songName(fromArtist: artist))
            }
            if let picked = picked {
                self.fetchLyric(songId: picked, key: key, title: title, gen: gen)
            } else if allowFallback && !songs.isEmpty {
                // 回主线程再发第二轮，保证 task/generation 都只在主线程被改写
                DispatchQueue.main.async {
                    guard gen == self.generation else { return }
                    self.search(keyword: title, key: key, title: title, artist: artist,
                                duration: duration, gen: gen, allowFallback: false)
                }
            } else {
                self.fail(key: key)
            }
        }
        task = t
        t.resume()
    }

    /// 在搜索结果里挑「同一版本」。
    /// 【v2.4.2】不再无脑取第一条：网易云搜「林宥嘉 说谎」第一条常是别人的翻唱，
    /// 歌词文本一样但时间轴完全不同 → 表现为「歌词和唱的对不上」。
    /// 这里按 歌名匹配度 + 歌手匹配 + 时长差 打分，宁缺勿错。
    private static func pickSong(_ songs: [[String: Any]], duration: TimeInterval,
                                 artist: String, title: String) -> Int? {
        guard !songs.isEmpty else { return nil }
        func dur(_ s: [String: Any]) -> Double {
            if let ms = s["duration"] as? NSNumber { return ms.doubleValue / 1000.0 }
            if let ms = s["dt"] as? NSNumber { return ms.doubleValue / 1000.0 }
            return 0
        }
        func name(_ s: [String: Any]) -> String {
            (s["name"] as? String) ?? ""
        }
        func singers(_ s: [String: Any]) -> String {
            let arr = (s["artists"] as? [[String: Any]]) ?? (s["ar"] as? [[String: Any]]) ?? []
            return arr.compactMap { $0["name"] as? String }.joined(separator: "/")
        }

        let nTitle = normalize(title)
        let nArtist = normalize(artist)
        guard let first = songs.first, let firstId = first["id"] as? Int else { return nil }

        // 播放器没给时长：先看歌名+歌手都对的，否则只能信第一条
        var scored: [(id: Int, score: Double, diff: Double)] = []
        for s in songs {
            guard let id = s["id"] as? Int else { continue }
            let nName = normalize(name(s))
            // 歌名必须相关（互相包含），否则直接排除（避免「说谎」搜到「先说谎的人」这种）
            let related = !nTitle.isEmpty && (nName == nTitle || nName.hasPrefix(nTitle) || nTitle.hasPrefix(nName))
            guard related || nTitle.isEmpty else { continue }
            let nSing = normalize(singers(s))
            let artistHit = !nArtist.isEmpty && (nSing.contains(nArtist) || nArtist.contains(nSing))
            let d = dur(s)
            let diff = d > 30 && duration > 30 ? abs(d - duration) : 999
            var score = 0.0
            if nName == nTitle { score += 3 } else if related { score += 1 }
            if artistHit { score += 4 }
            if diff <= 8 { score += 5 } else if diff <= 15 { score += 2 }
            scored.append((id, score, diff))
        }
        guard !scored.isEmpty else { return nil }

        if duration > 30 {
            // 先看时长对得上的（±8s），其中歌名/歌手更匹配者优先
            let exact = scored.filter { $0.diff <= 8 }.sorted { a, b in
                if a.score != b.score { return a.score > b.score }
                return a.diff < b.diff
            }
            if let best = exact.first { return best.id }
            // 时长差 8~15s 且歌手完全对得上：容忍（不同平台片头片尾修剪）
            let loose = scored.filter { $0.diff <= 15 && $0.score >= 4 }.sorted { $0.diff < $1.diff }
            if let best = loose.first { return best.id }
            return nil    // 没有可信版本 → 不显示，避免整首错位
        }

        // 时长未知：歌名+歌手都命中的第一条
        if let best = scored.filter({ $0.score >= 4 }).first { return best.id }
        return firstId
    }

    private func fetchLyric(songId: Int, key: String, title: String, gen: Int) {
        guard let url = URL(string: "https://music.163.com/api/song/lyric?id=\(songId)&lv=1&kv=1&tv=-1") else {
            fail(key: key)
            return
        }
        task = session.dataTask(with: url) { [weak self] data, _, _ in
            guard let self, gen == self.generation else { return }
            guard let data,
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let lrc = json["lrc"] as? [String: Any],
                  let text = lrc["lyric"] as? String else {
                self.fail(key: key)
                return
            }
            let parsed = self.parseLRC(text, title: title)
            guard !parsed.isEmpty else {
                self.fail(key: key)
                return
            }
            self.cache[key] = parsed
            Self.saveDisk(key: key, lines: parsed)
            self.publish(parsed, title: title)
        }
        task?.resume()
    }

    private func fail(key: String) {
        failedAt[key] = Date()
        if !pendingIdentity.isEmpty { failedIdentityAt[pendingIdentity] = Date() }
        DispatchQueue.main.async {
            self.loading = false
            // 允许之后重试（但由 failedAt / failedIdentityAt 冷却兜住）
            self.lastKey = ""
            if self.loadedTitle.isEmpty { self.lines = [] }
        }
    }

    private func publish(_ parsed: [LyricLine], title: String) {
        DispatchQueue.main.async {
            self.lines = parsed
            self.loadedTitle = title
            self.loading = false
            // 【v2.13.1】加载成功 → 锁定稳定身份，此后同歌手同长度的 title 抖动不再重搜
            if !self.pendingIdentity.isEmpty { self.lockedIdentity = self.pendingIdentity }
            self.cacheT = -9999           // 换歌后取行缓存作废
        }
    }

    // MARK: - 解析

    /// 解析 LRC。
    ///
    /// 之前的实现用 `\[mm:ss.xx\](.+)` 逐条匹配，遇到一行带多个时间戳时
    /// （`[00:12.00][00:45.00]同一句`）会把 `[00:45.00]同一句` 当成歌词，
    /// 于是同一句被显示两遍。这里改成「先吃掉整串时间戳，再取剩下文本」。
    /// 【v2.4.2】支持 `[offset:±毫秒]` 整体校正；一次算好 norm 供 UI 直接比对。
    private func parseLRC(_ lrc: String, title: String) -> [LyricLine] {
        var result: [LyricLine] = []
        let tagPattern = "\\[(\\d{1,3}):(\\d{2})(?:[.：](\\d{1,3}))?\\]"
        guard let tagRegex = try? NSRegularExpression(pattern: tagPattern) else { return result }

        let metaKeywords = ["作词", "作曲", "编曲", "制作人", "混音", "录音", "演唱:", "lyrics by", "music by"]

        // 全局偏移（网易云偶尔带 offset，单位毫秒，正值表示歌词整体提前）
        var offset: TimeInterval = 0
        if let r = lrc.range(of: "\\[offset:\\s*([+-]?\\d+)\\s*\\]", options: .regularExpression) {
            let seg = String(lrc[r])
            if let v = Int(seg.filter { "0123456789+-".contains($0) }) {
                offset = -Double(v) / 1000.0
            }
        }

        for rawLine in lrc.split(separator: "\n") {
            let line = String(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let ns = line as NSString

            var times: [TimeInterval] = []
            var cursor = 0
            while cursor < ns.length {
                let range = NSRange(location: cursor, length: ns.length - cursor)
                guard let m = tagRegex.firstMatch(in: line, range: range) else { break }
                let minute = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let second = Double(ns.substring(with: m.range(at: 2))) ?? 0
                var frac = 0.0
                if m.range(at: 3).location != NSNotFound {
                    let s = ns.substring(with: m.range(at: 3))
                    frac = (Double(s) ?? 0) / pow(10, Double(s.count))
                }
                times.append(minute * 60 + second + frac)
                cursor = m.range.location + m.range.length
            }
            guard !times.isEmpty else { continue }

            let text = ns.substring(from: cursor).trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty, !text.hasPrefix("[") else { continue }
            if metaKeywords.contains(where: { text.localizedCaseInsensitiveContains($0) }) { continue }
            // 【v2.1.9 歌词重复根治】LRC 首行往往是「歌名」或「歌名 - 歌手」，与曲名行重复。
            if Self.isTitleLine(text, title: title) { continue }

            let norm = Self.normalize(text)
            guard !norm.isEmpty else { continue }
            for t in times { result.append(LyricLine(time: t + offset, text: text, norm: norm)) }
        }

        result.sort { $0.time < $1.time }

        // 相邻重复行合并：同一句在 1.2 秒内出现多次只保留第一次
        var dedup: [LyricLine] = []
        for l in result {
            if let last = dedup.last, last.norm == l.norm, l.time - last.time < 1.2 { continue }
            dedup.append(l)
        }
        return dedup
    }

    /// 判断某一行是否是「歌名」元信息行（网易云 LRC 首行常见），避免与曲名重复显示。
    private static func isTitleLine(_ text: String, title: String) -> Bool {
        let a = normalize(text)
        let b = normalize(title)
        guard !a.isEmpty, !b.isEmpty else { return false }
        if a == b { return true }
        if a.hasPrefix(b) && b.count >= a.count * 2 / 3 { return true }
        return false
    }

    /// 歌词归一化：去空白、去常见标点、转小写，用于重复比对
    private static func normalize(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for ch in s.lowercased() {
            if ch.isWhitespace || ch.isPunctuation || ch.isSymbol { continue }
            out.append(ch)
        }
        return out
    }

    /// 清洗歌名：去掉 (Live)【伴奏】[Remastered] 等括号后缀，提升搜索命中率
    static func cleanTitle(_ s: String) -> String {
        var t = s
        for (open, close) in [("(", ")"), ("（", "）"), ("[", "]"), ("【", "】")] {
            while let a = t.range(of: open), let b = t.range(of: close, range: a.upperBound..<t.endIndex) {
                t.removeSubrange(a.lowerBound..<b.upperBound)
            }
        }
        // " - Remastered" / "- Live" / "feat. xxx" 尾巴
        for sep in [" - ", " – ", " — "] {
            if let r = t.range(of: sep) {
                let tail = String(t[r.upperBound...]).lowercased()
                let junk = ["live", "remaster", "remastered", "acoustic", "demo", "instrumental",
                            "伴奏", "纯音乐", "现场", "翻自", "cover", "feat", "ft."]
                if junk.contains(where: { tail.contains($0) }) {
                    t = String(t[..<r.lowerBound])
                }
            }
        }
        if let r = t.range(of: " feat", options: .caseInsensitive) { t = String(t[..<r.lowerBound]) }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? s : t
    }

    /// 清洗歌手：多歌手只取第一个（"林宥嘉/某某" → "林宥嘉"）
    static func cleanArtist(_ s: String) -> String {
        var a = s
        for sep in ["/", "&", "、", ",", "，", "feat.", "Feat."] {
            if let r = a.range(of: sep) { a = String(a[..<r.lowerBound]) }
        }
        return a.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - 取行

    /// 按播放进度返回 上一行 / 当前行 / 下一行。
    /// 【v2.4.2】改二分查找 + 同刻缓存：歌词区每次 body 重算会调用 3 次，不再各算一遍。
    func line(at t: TimeInterval, delay: TimeInterval = 0) -> (prev: String, cur: String, next: String) {
        guard !lines.isEmpty else { return ("", "", "") }
        // 同一时刻（千分位内）直接复用上次结果
        if abs(cacheT - t) < 0.02 && abs(cacheDelay - delay) < 0.001 { return cacheResult }

        let tt = t - max(0, delay)
        let target = tt + 0.12

        // 二分：最后一个 time <= target
        var idx = 0
        var lo = 0, hi = lines.count - 1
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].time <= target { idx = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        // 还没到第一句：显示空，别硬顶第一句造成「一开始就错乱」
        if lines[0].time > target + 0.2 { idx = -1 }

        var cur = idx >= 0 ? lines[idx].text : ""
        var curNorm = idx >= 0 ? lines[idx].norm : ""
        let title = loadedTitle

        // 当前行若仍是歌名元信息（旧缓存场景），往后找第一句真正的歌词
        if idx >= 0 && Self.isTitleLine(cur, title: title) {
            cur = ""
            curNorm = ""
            var i = idx + 1
            while i < lines.count {
                let c = lines[i]
                if !c.norm.isEmpty && !Self.isTitleLine(c.text, title: title) {
                    cur = c.text; curNorm = c.norm; break
                }
                i += 1
            }
        }

        var prev = ""
        if idx > 0 {
            var i = idx - 1
            while i >= 0 {
                let c = lines[i]
                if c.norm != curNorm && !c.norm.isEmpty && !Self.isTitleLine(c.text, title: title) {
                    prev = c.text; break
                }
                i -= 1
            }
        }

        var next = ""
        var ni = idx + 1
        if idx < 0 { ni = 0 }            // 前奏阶段：下一行就是第一句
        if ni < lines.count {
            while ni < lines.count {
                let c = lines[ni]
                if c.norm.isEmpty || c.text.hasPrefix("[") || Self.isTitleLine(c.text, title: title) {
                    ni += 1; continue
                }
                // 去掉标点/空格后与当前行相同就跳过，杜绝「当前大字」和「下一行小字」显示同一句
                if !curNorm.isEmpty && c.norm == curNorm { ni += 1; continue }
                next = c.text
                break
            }
        }

        let r = (prev, cur, next)
        cacheT = t
        cacheDelay = delay
        cacheResult = r
        return r
    }

    /// 判断两段文字是否「同一句」（归一化后相等），供 UI 做歌手行/歌词行去重。
    static func isSameLine(_ a: String, _ b: String) -> Bool {
        let x = normalize(a), y = normalize(b)
        return !x.isEmpty && x == y
    }

    // MARK: - 磁盘缓存（下次进 App 秒开，且离线也有歌词）

    private static func cacheDir() -> URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("LyricsCache", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func fileKey(_ key: String) -> String {
        var h: UInt64 = 5381
        for b in key.utf8 { h = (h &<< 5) &+ h &+ UInt64(b) }
        return String(h, radix: 16)
    }

    private static func loadDisk(key: String) -> [LyricLine]? {
        guard let dir = cacheDir() else { return nil }
        let url = dir.appendingPathComponent(fileKey(key) + ".json")
        guard let data = try? Data(contentsOf: url),
              let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return nil }
        let lines: [LyricLine] = arr.compactMap { d in
            guard let t = d["t"] as? Double, let s = d["s"] as? String else { return nil }
            return LyricLine(time: t, text: s, norm: normalize(s))
        }
        return lines.isEmpty ? nil : lines
    }

    private static func saveDisk(key: String, lines: [LyricLine]) {
        guard let dir = cacheDir() else { return }
        let arr: [[String: Any]] = lines.map { ["t": $0.time, "s": $0.text] }
        guard let data = try? JSONSerialization.data(withJSONObject: arr) else { return }
        try? data.write(to: dir.appendingPathComponent(fileKey(key) + ".json"), options: .atomic)
    }
}
