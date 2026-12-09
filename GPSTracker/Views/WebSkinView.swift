import SwiftUI
import WebKit

/// 【v2.4.0】网页皮肤：加载换肤台官方为 App 准备的 embed 皮肤页面（本地化版），
/// 网页自渲染完整皮肤（壁纸/光效/开窗/双盘），App 通过 JS 桥注入真实 GPS/音乐数据。
///
/// 数据是"实时注入"的：页面里原本写死的 kmh=62 / 歌名 / 时间全部改成读 window.__LIVE__，
/// Coordinator 定时调用 updateLive() 把真实数据喂进去并触发重绘。
struct WebSkinView: UIViewRepresentable {

    var presetId: String                 // 套系 id，如 set_console / set_xusong
    var speedKmh: Double
    var song: String
    var artist: String
    var elapsed: Double
    var duration: Double
    var distanceKm: Double
    var avgSpeed: Double
    var tripSeconds: Double

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // 允许 file:// 内嵌资源互相加载（壁纸 assets/*.jpg）
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        config.allowsInlineMediaPlayback = true
        let web = WKWebView(frame: .zero, configuration: config)
        web.backgroundColor = .black
        web.isOpaque = true
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.showsHorizontalScrollIndicator = false
        // 内容按比例铺满，不改用户缩放
        web.contentMode = .scaleAspectFit

        context.coordinator.webView = web
        loadPage(web, presetId: presetId)

        // 数据刷新定时器：10Hz 足够跟手，且不会因频繁重绘掉帧
        context.coordinator.startTimer()
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        let c = context.coordinator
        c.parent = self
        // 套系变化才重新 setSkin（避免每帧切）
        if c.lastPresetId != presetId {
            c.lastPresetId = presetId
            c.pendingPreset = presetId
        }
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        coordinator.stopTimer()
    }

    private func loadPage(_ web: WKWebView, presetId: String) {
        guard let url = Bundle.main.url(forResource: "index", withExtension: "html",
                                         subdirectory: "WebSkin") else {
            NSLog("[WebSkin] index.html 未找到")
            return
        }
        // baseURL 指向 WebSkin 目录，页面内 assets/xxx.jpg 才能解析到 bundle
        let base = url.deletingLastPathComponent()
        let html = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        web.loadHTMLString(html, baseURL: base)
    }

    // MARK: - Coordinator
    final class Coordinator: NSObject, WKNavigationDelegate {
        weak var webView: WKWebView?
        var parent: WebSkinView
        var timer: Timer?
        var lastPresetId: String = ""
        var pendingPreset: String? = nil
        var isReady = false

        init(_ p: WebSkinView) { self.parent = p; self.lastPresetId = p.presetId }

        func startTimer() {
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                self?.pushData()
            }
            RunLoop.main.add(timer!, forMode: .common)
        }
        func stopTimer() { timer?.invalidate(); timer = nil }

        private func pushData() {
            guard let web = webView, web.isLoading == false else { return }
            let p = parent

            // 套系切换（只发一次）
            if let sk = pendingPreset {
                let arg = jsq(sk)
                web.evaluateJavaScript("(typeof setSkin==='function')&&setSkin(\(arg))", completionHandler: nil)
                pendingPreset = nil
            }

            // 日期/时钟
            let now = Date()
            let df = DateFormatter()
            df.locale = Locale(identifier: "zh_CN")
            df.dateFormat = "yyyy年M月d日 EEEE HH:mm"
            let dateText = df.string(from: now)

            // 组装 JS 对象。字符串用 JSON 序列化确保转义安全
            let song = jsq(p.song)
            let artist = jsq(p.artist)
            let date = jsq(dateText)
            let js = """
            (function(){
              if(typeof updateLive!=='function') return;
              updateLive({
                speed:\(p.speedKmh.rounded(.toNearestOrAwayFromZero)),
                song:\(song), artist:\(artist),
                elapsed:\(p.elapsed), duration:\(p.duration),
                distanceKm:\(p.distanceKm), avgSpeed:\(p.avgSpeed),
                tripSeconds:\(p.tripSeconds), dateText:\(date)
              });
            })();
            """
            web.evaluateJavaScript(js, completionHandler: nil)
        }

    }
}

/// 把 Swift 字符串转成安全的 JS 双引号字面量（避免歌名里的引号/换行破坏脚本）
private func jsq(_ s: String) -> String {
    var out = "\""
    for ch in s.unicodeScalars {
        switch ch {
        case "\"": out += "\\\""
        case "\\": out += "\\\\"
        case "\n": out += "\\n"
        case "\r": out += "\\r"
        case "\t": out += "\\t"
        default:
            if ch.value < 0x20 { out += String(format: "\\u%04x", ch.value) }
            else { out.unicodeScalars.append(ch) }
        }
    }
    return out + "\""
}
