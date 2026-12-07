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
        lastKey = key

        if let cached = cache[key] {
            DispatchQueue.main.async {
                self.lines = cached
                self.loadedTitle = cleanTitle
            }
            return
        }

        task?.cancel()
        let keyword = (artist.isEmpty ? cleanTitle : "\(artist) \(cleanTitle)")
        guard let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://music.163.com/api/search/get/web?s=\(encoded)&type=1&offset=0&limit=1") else {
            return
        }

        task = session.dataTask(with: url) { [weak self] data, _, _ in
            guard let self, let data,
                  let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let result = json["result"] as? [String: Any],
                  let songs = result["songs"] as? [[String: Any]],
                  let first = songs.first,
                  let songId = first["id"] as? Int else { return }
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
                  let text = lrc["lyric"] as? String else { return }
            let parsed = self.parseLRC(text)
            guard !parsed.isEmpty else { return }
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

    /// 解析标准 LRC：[mm:ss.xx]歌词
    private func parseLRC(_ lrc: String) -> [LyricLine] {
        var result: [LyricLine] = []
        let pattern = "\\[(\\d{1,3}):(\\d{2})(?:[.：](\\d{1,3}))?\\](.+)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return result }
        let ns = lrc as NSString
        regex.enumerateMatches(in: lrc, range: NSRange(location: 0, length: ns.length)) { match, _, _ in
            guard let m = match else { return }
            func group(_ i: Int) -> String {
                guard i < m.numberOfRanges, m.range(at: i).location != NSNotFound else { return "" }
                return ns.substring(with: m.range(at: i))
            }
            let minute = Double(group(1)) ?? 0
            let second = Double(group(2)) ?? 0
            let fracStr = group(3)
            var frac = 0.0
            if !fracStr.isEmpty {
                frac = (Double(fracStr) ?? 0) / pow(10, Double(fracStr.count))
            }
            let text = group(4).trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return }
            result.append(LyricLine(time: minute * 60 + second + frac, text: text))
        }
        return result.sorted { $0.time < $1.time }
    }

    /// 按播放进度返回 上一行 / 当前行 / 下一行
    func line(at t: TimeInterval) -> (prev: String, cur: String, next: String) {
        guard !lines.isEmpty else { return ("", "", "") }
        var idx = 0
        for (i, l) in lines.enumerated() {
            if l.time <= t + 0.15 { idx = i } else { break }
        }
        let prev = idx > 0 ? lines[idx - 1].text : ""
        let cur = lines[idx].text
        let next = idx + 1 < lines.count ? lines[idx + 1].text : ""
        return (prev, cur, next)
    }
}
