import Foundation
import SwiftUI
import UIKit

/// 【v2.16.2】玩家自定义盘面背景图加载器
///
/// 用途：让玩家自己制作"表盘中心背景纹理"（雷达壁纸那张盘面图），放进皮肤包 ZIP 即可生效，
/// 不依赖 Bundle 内置资源、无需重打包 App。
///
/// 命名约定（固定保留文件名，写在 skin.json 同级的 ZIP 根目录）：
///   - dial_speed.jpg / dial_speed.png  → 车速盘（左盘）盘面背景
///   - dial_music.jpg / dial_music.png  → 音乐盘（右盘）盘面背景
///
/// 加载优先级：沙盒 Documents/SkinPacks/（ZIP 导入落地）→ App Bundle 同名资源。
/// 两张盘彼此独立：只放其中一张，就只有那张盘换背景，另一张保持皮肤自带纹理。
enum DialFaceImage {

    /// 两个盘面槽位。rawValue 即保留文件名（不含扩展名）。
    enum Slot: String {
        case speed = "dial_speed"
        case music = "dial_music"
    }

    /// 支持的扩展名（按优先级）。
    private static let extensions = ["jpg", "jpeg", "png"]

    private static var cache: [String: UIImage] = [:]
    private static let lock = NSLock()

    /// 按槽位加载盘面图；找不到返回 nil（调用方回退皮肤自带纹理/纯色）。
    static func image(for slot: Slot) -> UIImage? {
        let key = slot.rawValue
        lock.lock()
        if let hit = cache[key] { lock.unlock(); return hit }
        lock.unlock()

        var image: UIImage?

        // 1) 沙盒优先：ZIP 皮肤包导入后图片落在 Documents/SkinPacks/
        let dir = SkinPackageImporter.skinsDir()
        for ext in extensions {
            let url = dir.appendingPathComponent("\(key).\(ext)")
            if let img = UIImage(contentsOfFile: url.path) { image = img; break }
        }

        // 2) 回退 Bundle 内置同名资源（兼容未来打包进去的盘面图）
        if image == nil {
            for ext in extensions {
                if let url = Bundle.main.url(forResource: key, withExtension: ext),
                   let img = UIImage(contentsOfFile: url.path) { image = img; break }
            }
        }

        if let img = image {
            lock.lock(); cache[key] = img; lock.unlock()
        }
        return image
    }

    /// 该文件名是否为盘面图保留名（供 ZIP 导入器排除，避免被误选为整屏壁纸）。
    static func isCustomFace(file: String) -> Bool {
        let base = (file as NSString).deletingPathExtension.lowercased()
        return base == Slot.speed.rawValue || base == Slot.music.rawValue
    }

    /// 导入新皮肤包后清缓存，避免同名文件仍读到旧图。
    static func clearCache() {
        lock.lock(); cache.removeAll(); lock.unlock()
    }
}
