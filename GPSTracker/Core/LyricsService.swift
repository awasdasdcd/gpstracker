import Foundation
import Combine

/// 一行歌词（带时间戳，秒）
struct LyricLine {
    let time: TimeInterval
    let text: String
}

/// 歌词服务：按「歌名 + 歌手」联网搜索并解析 LRC，按播放进度取当前行。
///
/// 设计原则（吸取 MediaRemote ABI 崩溃的教训）：
/// 1. 纯 Foundation + URLSession，不碰任何私有 API；
/// 2. 全程异步、失败静默降级为「暂无歌词」，绝不影响表盘/地图；
/// 3. 内存缓存，同一首歌只请求一次。
final class LyricsService: ObservableObject {

    static let shared = LyricsService()

    @Published private(set) var lines: [LyricLine] = []
    @Published private(set) var loadedTitle: String = ""

    private var cache: [String: [LyricLine]] = [:]
    private var lastKey: String = ""
    private var task: URLSessionDataTask?
    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 8
        cfg.timeoutIntervalForResource = 12
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: cfg)
    }()

    private init() {}

    /// 播放曲目变化时调用；同一首不会重复请求
    func request(title: String, artist: String) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        let key = cleanTitle + "|" + artist
        guard key != lastKey else { return }

        if let cached = cache[key] {
            lastKey = key
            DispatchQueue.main.async {
                self.lines = cached
                self.loadedTitle = cleanTitle
            }
            return
        }

        // 上一首的请求还没回来就切歌了：取消并允许之后重试
        task?.cancel()
        lastKey = key
        let keyword = (artist.isEmpty ? cleanTitle : "\(artist) \(cleanTitle)")
        guard let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://music.163.com/api/search/get/web?s=\(encoded)&type=1&offset=0&limit=1") else {
            lastKey = ""
            return
        }

        task = session.dataTask(with: url) { [weak self] data, _, _ in
            guard let self, let data,
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let result = json["result"] as? [String: Any],
                  let songs = result["songs"] as? [[String: Any]],
                  let first = songs.first,
                  let songId = first["id"] as? Int else {
                DispatchQueue.main.async { self?.lastKey = "" }
                return
            }
            self.fetchLyric(songId: songId, key: key, title: cleanTitle)
        }
        task?.resume()
    }

    private func fetchLyric(songId: Int, key: String, title: String) {
        guard let url = URL(string: "https://music.163.com/api/song/lyric?id=\(songId)&lv=1&kv=1&tv=-1") else { return }
        task = session.dataTask(with: url) { [weak self] data, _, _ in
            guard let self, let data,
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let lrc = json["lrc"] as? [String: Any],
                  let text = lrc["lyric"] as? String else {
                DispatchQueue.main.async { self?.lastKey = "" }
                return
            }
            let parsed = self.parseLRC(text, title: title)
            guard !parsed.isEmpty else {
                DispatchQueue.main.async { self.lastKey = "" }
                return
            }
            self.cache[key] = parsed
            DispatchQueue.main.async {
                // 防止切歌竞态：只显示最后一次请求的结果
                guard self.lastKey == key else { return }
                self.lines = parsed
                self.loadedTitle = title
            }
        }
        task?.resume()
    }

    /// 解析 LRC。
    ///
    /// 之前的实现用 `\[mm:ss.xx\](.+)` 逐条匹配，遇到一行带多个时间戳时
    /// （`[00:12.00][00:45.00]同一句`）会把 `[00:45.00]同一句` 当成歌词，
    /// 于是同一句被显示两遍。这里改成「先吃掉整串时间戳，再取剩下文本」。
    private func parseLRC(_ lrc: String, title: String) -> [LyricLine] {
        var result: [LyricLine] = []
        let tagPattern = "\\[(\\d{1,3}):(\\d{2})(?:[.：](\\d{1,3}))?\\]"
        guard let tagRegex = try? NSRegularExpression(pattern: tagPattern) else { return result }

        let metaKeywords = ["作词", "作曲", "编曲", "制作人", "混音", "录音", "演唱:", "lyrics by", "music by"]

        for rawLine in lrc.split(separator: "\n") {
            let line = String(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            let ns = line as NSString

            // 一行可能有多个时间戳，全部摘出来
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
            // 网易云 LRC 头部常带这些元信息，不展示
            if metaKeywords.contains(where: { text.localizedCaseInsensitiveContains($0) }) { continue }
            // 【v2.1.9 歌词重复根治】LRC 首行往往是「歌名」或「歌名 - 歌手」，与曲名行重复。
            // 归一化后（去空格/标点/大小写）与歌名一致的行直接丢弃。
            if Self.isTitleLine(text, title: title) { continue }

            for t in times { result.append(LyricLine(time: t, text: text)) }
        }

        result.sort { $0.time < $1.time }

        // 相邻重复行合并：同一句在 1.2 秒内出现多次只保留第一次
        var dedup: [LyricLine] = []
        for l in result {
            if let last = dedup.last,
               last.text == l.text, l.time - last.time < 1.2 { continue }
            dedup.append(l)
        }
        return dedup
    }

    /// 判断某一行是否是「歌名」元信息行（网易云 LRC 首行常见），避免与曲名重复显示。
    /// 归一化：去掉所有空白与标点、统一大小写；完全相等，或「歌名 - 歌手」形式的前段等于歌名。
    private static func isTitleLine(_ text: String, title: String) -> Bool {
        let a = normalize(text)
        let b = normalize(title)
        guard !a.isEmpty, !b.isEmpty else { return false }
        if a == b { return true }
        // 「歌名 - 歌手」形式：归一化后歌名是行首前缀，且歌名占大半行
        // （分隔符已被 normalize 去掉，直接比对前缀即可，避免逐字符遍历 Unicode 标量）
        if a.hasPrefix(b) && b.count >= a.count * 2 / 3 { return true }
        return false
    }

    /// 歌词归一化：去空白、去常见标点、转小写，用于重复比对
    private static func normalize(_ s: String) -> String {
        var out = ""
        for ch in s.lowercased() {
            if ch.isWhitespace || ch.isPunctuation || ch.isSymbol { continue }
            out.append(ch)
        }
        return out
    }

    /// 按播放进度返回 上一行 / 当前行 / 下一行。
    /// 相邻行文字相同时继续往后找，避免屏幕上出现两句一模一样的歌词。
    /// 【v2.2.9】delay：歌词延迟秒数（>=0），用 t-delay 取行，让歌词比音乐稍晚切换。
    func line(at t: TimeInterval, delay: TimeInterval = 0) -> (prev: String, cur: String, next: String) {
        guard !lines.isEmpty else { return ("", "", "") }
        let t = t - max(0, delay)
        var idx = 0
        for (i, l) in lines.enumerated() {
            if l.time <= t + 0.12 { idx = i } else { break }
        }
        var cur = lines[idx].text
        let title = loadedTitle

        // 【v2.1.9】当前行若仍是歌名元信息（旧缓存场景），往后找第一句真正的歌词
        if Self.isTitleLine(cur, title: title) {
            cur = ""
            if idx + 1 < lines.count {
                for i in (idx + 1)..<lines.count {
                    let c = lines[i].text
                    if c.isEmpty || Self.isTitleLine(c, title: title) { continue }
                    cur = c
                    break
                }
            }
        }

        var prev = ""
        if idx > 0 {
            for i in stride(from: idx - 1, through: 0, by: -1) {
                let c = lines[i].text
                if c != cur && !c.isEmpty && !Self.isTitleLine(c, title: title) { prev = c; break }
            }
        }

        var next = ""
        if idx + 1 < lines.count {
            let curN = Self.normalize(cur)
            for i in (idx + 1)..<lines.count {
                let candidate = lines[i].text
                if candidate.isEmpty || candidate.hasPrefix("[") { continue }
                if Self.isTitleLine(candidate, title: title) { continue }
                // 【v2.2.9】归一化去重：去掉标点/空格后与当前行相同就跳过，
                // 杜绝"当前彩色大字"和"下一行小字"显示同一句（用户截图里的重复）。
                if !curN.isEmpty && Self.normalize(candidate) == curN { continue }
                next = candidate
                break
            }
        }
        return (prev, cur, next)
    }

    /// 【v2.2.9】判断两段文字是否"同一句"（归一化后相等），供 UI 做歌手行/歌词行去重。
    static func isSameLine(_ a: String, _ b: String) -> Bool {
        let x = normalize(a), y = normalize(b)
        return !x.isEmpty && x == y
    }
}
