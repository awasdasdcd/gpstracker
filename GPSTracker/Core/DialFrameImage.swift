import Foundation
import SwiftUI
import UIKit

/// 【v2.17.2】玩家自定义表盘装饰框（按皮肤隔离，图片优先 + JSON 参数兜底）
///
/// 皮肤包可自带自己的表盘外装饰框，导入后随皮肤切换：
///   - 图片：dial_frame.png / dial_frame.jpg / dial_frame.jpeg
///   - 参数：dial_frame.json（无图片时按参数矢量绘制）
/// 归属与盘面图一致：落到 Documents/SkinPacks/Faces/<facePackKey>/，
/// 切换皮肤各读各的；皮肤没带装饰框时返回 nil，渲染层回退内置默认装饰框。
///
/// 命名约定（固定保留名，写在 skin.json 同级的 ZIP 根目录）：
///   - dial_frame.png/.jpg/.jpeg → 装饰框图片（建议透明底方图，套在表盘外围）
///   - dial_frame.json            → 装饰框矢量参数
///
/// dial_frame.json 字段（都可选，缺省用默认值）：
///   {
///     "color": "#ff66aa",     // 框线颜色（默认跟随主题色）
///     "width": 2.0,           // 框线宽度 pt
///     "corner": 0.24,         // 圆角比例（0~0.5）
///     "dots": true,           // 是否画 8 个控制点
///     "dotColors": ["#33d9ff","#ff6b9d","#ffd64d","#9d73ff"],
///     "glow": 0.18            // 外辉光强度（0~1）
///   }
enum DialFrameImage {

    /// 装饰框保留名（不含扩展名 / 含 json）。
    static let baseName = "dial_frame"
    static let jsonName = "dial_frame.json"

    /// 图片扩展名（按优先级）。
    private static let imageExts = ["png", "jpg", "jpeg"]

    private static var imageCache: [String: UIImage] = [:]
    private static var specCache: [String: FrameSpec] = [:]
    private static let lock = NSLock()

    /// 矢量装饰框参数。
    struct FrameSpec {
        var colorHex: String? = nil      // nil = 跟随主题色
        var width: CGFloat = 1.8
        var corner: CGFloat = 0.24
        var dots: Bool = true
        var dotColors: [String]? = nil   // nil = 内置多彩
        var glow: CGFloat = 0.18

        static let `default` = FrameSpec()
    }

    /// 当前皮肤的归属键（与盘面图共用）。
    static var currentPackKey: String {
        CustomSkinManager.shared.skin?.facePackKey ?? ""
    }

    /// 该皮肤专属目录（有归属键）或根目录（无）。
    private static func dir(for packKey: String) -> URL {
        packKey.isEmpty ? SkinPackageImporter.skinsDir()
                        : SkinPackageImporter.facesDir(packKey: packKey)
    }

    /// 加载当前皮肤的装饰框图片；找不到返回 nil。
    static func image() -> UIImage? { image(packKey: currentPackKey) }

    static func image(packKey: String) -> UIImage? {
        let key = "\(packKey)|img"
        lock.lock()
        if let hit = imageCache[key] { lock.unlock(); return hit }
        lock.unlock()

        let d = dir(for: packKey)
        var image: UIImage?
        for ext in imageExts {
            let url = d.appendingPathComponent("\(baseName).\(ext)")
            if let img = UIImage(contentsOfFile: url.path) { image = img; break }
        }
        // Bundle 兜底（全局默认装饰框图）
        if image == nil {
            for ext in imageExts {
                if let url = Bundle.main.url(forResource: baseName, withExtension: ext),
                   let img = UIImage(contentsOfFile: url.path) { image = img; break }
            }
        }
        if let img = image {
            lock.lock(); imageCache[key] = img; lock.unlock()
        }
        return image
    }

    /// 加载当前皮肤的装饰框矢量参数；找不到返回 nil（nil = 用内置默认框）。
    static func spec() -> FrameSpec? { spec(packKey: currentPackKey) }

    static func spec(packKey: String) -> FrameSpec? {
        let key = "\(packKey)|spec"
        lock.lock()
        if let hit = specCache[key] { lock.unlock(); return hit }
        lock.unlock()

        let d = dir(for: packKey)
        var spec: FrameSpec? = nil
        let jsonURL = d.appendingPathComponent(jsonName)
        if let data = try? Data(contentsOf: jsonURL),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            var s = FrameSpec.default
            if let c = obj["color"] as? String { s.colorHex = c }
            if let w = obj["width"] as? NSNumber { s.width = CGFloat(w.doubleValue) }
            if let r = obj["corner"] as? NSNumber { s.corner = CGFloat(r.doubleValue) }
            if let dots = obj["dots"] as? Bool { s.dots = dots }
            if let dc = obj["dotColors"] as? [String] { s.dotColors = dc }
            if let g = obj["glow"] as? NSNumber { s.glow = CGFloat(g.doubleValue) }
            spec = s
        }
        // Bundle 兜底
        if spec == nil, let url = Bundle.main.url(forResource: baseName, withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            var s = FrameSpec.default
            if let c = obj["color"] as? String { s.colorHex = c }
            if let w = obj["width"] as? NSNumber { s.width = CGFloat(w.doubleValue) }
            if let r = obj["corner"] as? NSNumber { s.corner = CGFloat(r.doubleValue) }
            if let dots = obj["dots"] as? Bool { s.dots = dots }
            if let dc = obj["dotColors"] as? [String] { s.dotColors = dc }
            if let g = obj["glow"] as? NSNumber { s.glow = CGFloat(g.doubleValue) }
            spec = s
        }
        if let s = spec {
            lock.lock(); specCache[key] = s; lock.unlock()
        }
        return spec
    }

    /// 该文件名是否为装饰框保留名（图片或 JSON），供导入器分流。
    static func isCustomFrame(file: String) -> Bool {
        let base = (((file as NSString).lastPathComponent) as NSString).deletingPathExtension.lowercased()
        return base == baseName
    }

    /// 统一保留名 + 小写后缀，供落盘使用。
    static func normalizedName(forFile file: String) -> String? {
        guard isCustomFrame(file: file) else { return nil }
        let ext = ((file as NSString).pathExtension).lowercased()
        return "\(baseName).\(ext)"
    }

    /// 导入新皮肤包后清缓存。
    static func clearCache() {
        lock.lock(); imageCache.removeAll(); specCache.removeAll(); lock.unlock()
    }
}
