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
            let parsed = self.parseLRC(text)
            guard !parsed.isEmpty else {
                DispatchQueue.main.async { self?.lastKey = "" }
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
    private func parseLRC(_ lrc: String) -> [LyricLine] {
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

    /// 按播放进度返回 上一行 / 当前行 / 下一行。
    /// 相邻行文字相同时继续往后找，避免屏幕上出现两句一模一样的歌词。
    func line(at t: TimeInterval) -> (prev: String, cur: String, next: String) {
        guard !lines.isEmpty else { return ("", "", "") }
        var idx = 0
        for (i, l) in lines.enumerated() {
            if l.time <= t + 0.12 { idx = i } else { break }
        }
        let cur = lines[idx].text

        var prev = ""
        if idx > 0 {
            for i in stride(from: idx - 1, through: 0, by: -1) {
                if lines[i].text != cur { prev = lines[i].text; break }
            }
        }

        var next = ""
        if idx + 1 < lines.count {
            for i in (idx + 1)..<lines.count {
                let candidate = lines[i].text
                if candidate == cur || candidate.isEmpty || candidate.hasPrefix("[") { continue }
                next = candidate
                break
            }
        }
        return (prev, cur, next)
    }
}
