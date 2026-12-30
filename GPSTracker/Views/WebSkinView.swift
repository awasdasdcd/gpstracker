import SwiftUI
import WebKit

/// 【v2.6.0】网页皮肤：真实高德地图打底 + 透明网页皮肤叠加。
/// 网页只画红蓝双盘 + 马里奥像素动画 + 装饰，背景全透明；
/// 触摸分区穿透：盘区拦截（可点击），其余区域穿透给底层地图（可拖动/缩放/POI）。
struct WebSkinView: UIViewRepresentable {

    var presetId: String
    var speedKmh: Double
    var song: String
    var artist: String
    var elapsed: Double
    var duration: Double
    var distanceKm: Double
    var avgSpeed: Double
    var tripSeconds: Double

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> HitTestWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.suppressesIncrementalRendering = false
        // 【v2.5.1】禁止用 preferences.setValue(forKey:) 设置安卓专有键（iOS 会 NSUnknownKeyException 闪退）。
        // file:// 资源访问统一由 loadFileURL(_:allowingReadAccessTo:) 授权。

        let web = HitTestWebView(frame: .zero, configuration: config)
        web.hitDelegate = context.coordinator
        web.navigationDelegate = context.coordinator
        // 透明：让底下真实地图透上来
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false      // 页面本身不滚；地图手势由底层原生处理
        web.scrollView.bounces = false
        web.scrollView.showsVerticalScrollIndicator = false
        web.scrollView.showsHorizontalScrollIndicator = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsBackForwardNavigationGestures = false
        // 关闭长按放大镜/文本选择（不遮挡触摸）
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

    func updateUIView(_ web: HitTestWebView, context: Context) {
        let c = context.coordinator
        c.parent = self
        if c.lastPresetId != presetId {
            c.lastPresetId = presetId
            c.pendingPreset = presetId
        }
    }

    static func dismantleUIView(_ web: HitTestWebView, coordinator: Coordinator) {
        coordinator.stopTimer()
        web.navigationDelegate = nil
        web.hitDelegate = nil
        web.configuration.userContentController.removeAllUserScripts()
    }

    private func loadPage(_ web: HitTestWebView) {
        guard let url = Bundle.main.url(forResource: "index", withExtension: "html") else {
            NSLog("[WebSkin] index.html 未找到"); return
        }
        web.loadFileURL(url, allowingReadAccessTo: Bundle.main.bundleURL)
        NSLog("[WebSkin] load %@", url.lastPathComponent)
    }

    // MARK: - Coordinator
    final class Coordinator: NSObject, WKNavigationDelegate, HitTestWebViewDelegate {
        weak var webView: HitTestWebView?
        var parent: WebSkinView
        var timer: Timer?
        var lastPresetId: String = ""
        var pendingPreset: String? = nil
        var didFinish = false

        /// 页面布局（viewBox 852×393），从 JS 读取后缓存；用于 hitTest 判断盘区
        var layout: (cxL: Double, cy: Double, cxR: Double, rOut: Double) = (178, 166, 675, 124.7)

        private lazy var dateFmt: DateFormatter = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.dateFormat = "yyyy年M月d日 EEEE HH:mm"
            return f
        }()

        init(_ p: WebSkinView) { self.parent = p }

        func startTimer() {
            // 【v2.18.61】用 Timer(timeInterval:) 单次加入 .common，
            // 不再用 scheduledTimer 后再 add 导致同一 timer 重复注册 RunLoop
            timer?.invalidate()
            let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                self?.pushData()
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
        func stopTimer() { timer?.invalidate(); timer = nil }

        // MARK: HitTestWebViewDelegate —— 只有落在双盘圆内才让 WebView 拦截，其余穿透给地图
        func webViewShouldCaptureTouch(_ web: HitTestWebView, at point: CGPoint) -> Bool {
            let w = web.bounds.width, h = web.bounds.height
            guard w > 0, h > 0 else { return false }
            // SVG viewBox 852×393，preserveAspectRatio=xMidYMid meet → 等比缩放 + 居中偏移
            let scale = min(w / 852.0, h / 393.0)
            let offX = (w - 852.0 * scale) / 2.0
            let offY = (h - 393.0 * scale) / 2.0
            func pt(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: offX + CGFloat(x) * scale, y: offY + CGFloat(y) * scale)
            }
            let r = CGFloat(layout.rOut) * scale * 1.06   // 略放大，含外圈辉光
            let pL = pt(layout.cxL, layout.cy)
            let pR = pt(layout.cxR, layout.cy)
            let inL = hypot(point.x - pL.x, point.y - pL.y) <= r
            let inR = hypot(point.x - pR.x, point.y - pR.y) <= r
            return inL || inR
        }

        func webView(_ web: HitTestWebView, didCaptureTapAt point: CGPoint) {
            // 落在右盘 → 播放/暂停；左盘暂不动作（保留地图交互）
            let w = web.bounds.width, h = web.bounds.height
            let scale = min(w / 852.0, h / 393.0)
            let offX = (w - 852.0 * scale) / 2.0
            let offY = (h - 393.0 * scale) / 2.0
            let pR = CGPoint(x: offX + CGFloat(layout.cxR) * scale,
                             y: offY + CGFloat(layout.cy) * scale)
            if hypot(point.x - pR.x, point.y - pR.y) <= CGFloat(layout.rOut) * scale * 1.06 {
                NowPlayingService.shared.playPause()
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            didFinish = true
            // 页面就绪后读一次布局，供 hitTest 使用
            webView.evaluateJavaScript("window.__getSkinLayout__?window.__getSkinLayout__():null") { [weak self] obj, _ in
                guard let self, let d = obj as? [String: Any] else { return }
                if let cxL = d["cxL"] as? Double, let cy = d["cy"] as? Double,
                   let cxR = d["cxR"] as? Double, let rOut = d["rOut"] as? Double {
                    self.layout = (cxL, cy, cxR, rOut)
                }
            }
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
            if let sk = pendingPreset {
                web.evaluateJavaScript("(typeof setSkin==='function')&&setSkin(\(jsq(sk)))", completionHandler: nil)
                pendingPreset = nil
            }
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

// MARK: - 自定义 WKWebView：触摸分区穿透
protocol HitTestWebViewDelegate: AnyObject {
    func webViewShouldCaptureTouch(_ web: HitTestWebView, at point: CGPoint) -> Bool
    func webView(_ web: HitTestWebView, didCaptureTapAt point: CGPoint)
}

final class HitTestWebView: WKWebView {
    weak var hitDelegate: HitTestWebViewDelegate?

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        // 只有表盘区交给 WebView 处理；其余返回 nil，让触摸穿透到下方的原生地图
        guard let d = hitDelegate, d.webViewShouldCaptureTouch(self, at: point) else {
            return nil
        }
        return super.hitTest(point, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let t = touches.first else { return }
        let p = t.location(in: self)
        hitDelegate?.webView(self, didCaptureTapAt: p)
    }
}

/// 把 Swift 字符串转成安全的 JS 双引号字面量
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
