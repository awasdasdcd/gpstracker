import SwiftUI
import WebKit

/// 【v2.4.1】网页皮肤：加载换肤台官方皮肤页面（本地化 embed 版），
/// 网页自渲染完整皮肤（壁纸/光效/开窗/双盘），App 通过 JS 桥注入真实 GPS/音乐数据。
///
/// v2.4.1 修复：
/// 1. HTML 里 `<base>` 指向站点绝对路径，file:// 下壁纸全部 404 → 改相对路径 + loadFileURL；
/// 2. 页面默认带编辑器/标题，App 内必须走 embed 全屏 → HTML 启动即打 embed 标记；
/// 3. 首次加载未调用 setSkin，用户选的非默认套系不生效 → 加载完成强制下发一次；
/// 4. 触屏误缩放/长按选中 → 关闭捏合缩放与文本选择。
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
        // 【v2.5.1 修复闪退】切勿用 preferences.setValue(_,forKey:) 设置
        // "allowFileAccessFromFileURLs" / "allowUniversalAccessFromFileURLs"：
        // 这是安卓 WebKit 的键，iOS 的 WKPreferences 不支持，KVC 会抛 NSUnknownKeyException
        // → SIGABRT（横屏一进网页皮肤就闪退）。file:// 资源访问统一由
        // loadFileURL(_:allowingReadAccessTo:) 授权，见 loadPage。
        config.allowsInlineMediaPlayback = true
        config.suppressesIncrementalRendering = false

        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.backgroundColor = .black
        web.isOpaque = true
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.showsHorizontalScrollIndicator = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.pinchGestureRecognizer?.isEnabled = false
        web.allowsBackForwardNavigationGestures = false
        // 触屏别弹放大镜/选择菜单
        web.configuration.userContentController.addUserScript(
            WKUserScript(source: """
            var s=document.createElement('style');
            s.textContent='*{-webkit-user-select:none!important;-webkit-touch-callout:none!important;}';
            document.documentElement.appendChild(s);
            """, injectionTime: .atDocumentEnd, forMainFrameOnly: true))

        context.coordinator.webView = web
        loadPage(web)
        context.coordinator.startTimer()
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        let c = context.coordinator
        c.parent = self
        // 套系变化才重新 setSkin（首次由 lastPresetId="" 触发）
        if c.lastPresetId != presetId {
            c.lastPresetId = presetId
            c.pendingPreset = presetId
        }
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        coordinator.stopTimer()
        web.navigationDelegate = nil
        web.configuration.userContentController.removeAllUserScripts()
    }

    private func loadPage(_ web: WKWebView) {
        // Xcode 把资源拍平到 bundle 根目录（无 WebSkin 子目录），直接按名字找
        guard let url = Bundle.main.url(forResource: "index", withExtension: "html") else {
            NSLog("[WebSkin] index.html 未找到")
            return
        }
        // loadFileURL 比 loadHTMLString 更可靠：页面与同目录壁纸共享 file 源
        web.loadFileURL(url, allowingReadAccessTo: Bundle.main.bundleURL)
        NSLog("[WebSkin] load %@", url.lastPathComponent)
    }

    // MARK: - Coordinator
    final class Coordinator: NSObject, WKNavigationDelegate {
        weak var webView: WKWebView?
        var parent: WebSkinView
        var timer: Timer?
        // 空串：首帧必定下发一次 setSkin，保证用户选的套系生效
        var lastPresetId: String = ""
        var pendingPreset: String? = nil
        var didFinish = false
        /// 10Hz 刷新用的日期格式化器：只创建一次，别在定时器里反复 new
        private lazy var dateFmt: DateFormatter = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "yyyy年M月d日 EEEE HH:mm"
            return f
        }()

        init(_ p: WebSkinView) { self.parent = p }

        func startTimer() {
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                self?.pushData()
            }
            RunLoop.main.add(timer!, forMode: .common)
        }
        func stopTimer() { timer?.invalidate(); timer = nil }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            didFinish = true
            // 页面 load 事件后桥接口才挂上，这里补发一次套系，避免首帧竞态
            let sk = jsq(parent.presetId)
            webView.evaluateJavaScript("""
            (function(){ try{
              document.documentElement.classList.add('embed');
              if(typeof setSkin==='function') setSkin(\(sk));
              if(typeof forceRender==='function') forceRender();
            }catch(e){} })();
            """, completionHandler: nil)
            pendingPreset = nil
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            NSLog("[WebSkin] didFail %@", error.localizedDescription)
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            NSLog("[WebSkin] didFailProvisional %@", error.localizedDescription)
        }

        private func pushData() {
            guard let web = webView, web.isLoading == false else { return }

            // 套系切换（只发一次）
            if let sk = pendingPreset {
                let arg = jsq(sk)
                web.evaluateJavaScript("(typeof setSkin==='function')&&setSkin(\(arg))", completionHandler: nil)
                pendingPreset = nil
            }

            // 【v2.4.3】直接读单例的实时值，不依赖父视图传进来的 struct 快照。
            // SwiftUI 只在父视图重算时更新 parent，音乐进度(4Hz)根本不会触发 → 网页里的歌名/进度会是死的。
            let np = NowPlayingService.shared
            let loc = LocationService.shared
            let stats = MotionStats.shared
            let date = jsq(dateFmt.string(from: Date()))
            let song = jsq(np.title)
            let artist = jsq(np.artist)
            let speed = loc.speedKmh.rounded(.toNearestOrAwayFromZero)
            let js = """
            (function(){
              if(typeof updateLive!=='function') return;
              updateLive({
                speed:\(speed), song:\(song), artist:\(artist),
                elapsed:\(np.elapsed), duration:\(np.duration),
                distanceKm:\(stats.distanceKm), avgSpeed:\(stats.avgSpeed),
                tripSeconds:\(stats.duration), dateText:\(date)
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
