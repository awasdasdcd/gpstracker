import Foundation
import SwiftUI
import UIKit

/// 内置壁纸加载器（v2.1.0）
/// 从 App Bundle 的 SkinWallpapers 目录按文件名加载图片，带内存缓存。
/// 壁纸来自用户提供的 RideSpeed-skins.zip（28 张 1600x800 JPG）。
enum SkinWallpaper {

    private static var cache: [String: UIImage] = [:]
    private static let lock = NSLock()

    /// 按文件名加载壁纸（如 "mecha.jpg"），找不到返回 nil。
    static func image(named file: String) -> UIImage? {
        guard !file.isEmpty else { return nil }
        lock.lock()
        if let hit = cache[file] { lock.unlock(); return hit }
        lock.unlock()

        var image: UIImage?
        // 【v2.11.0】沙盒优先：zip 皮肤包注入的壁纸写在 Documents/SkinPacks/，
        // 先读这里，命中就不用重做 IPA；找不到再回退 Bundle 内置壁纸。
        let sandboxURL = SkinPackageImporter.skinsDir().appendingPathComponent(file)
        if let img = UIImage(contentsOfFile: sandboxURL.path) {
            image = img
        }

        let name = (file as NSString).deletingPathExtension   // 去掉 .jpg
        // XcodeGen 默认把 jpg 作为资源复制到 bundle 根目录
        if image == nil, let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
           let img = UIImage(contentsOfFile: url.path) {
            image = img
        }
        // 再尝试 SkinWallpapers 子目录
        if image == nil, let url = Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "SkinWallpapers"),
           let img = UIImage(contentsOfFile: url.path) {
            image = img
        }
        // 带扩展名整名找（folder reference 情形）
        if image == nil, let path = Bundle.main.path(forResource: "SkinWallpapers/\(file)", ofType: nil),
           let img = UIImage(contentsOfFile: path) {
            image = img
        }

        if let img = image {
            lock.lock(); cache[file] = img; lock.unlock()
        }
        return image
    }

    /// 导入新皮肤包后清缓存，避免同名壁纸仍读到旧图。
    static func clearCache() {
        lock.lock(); cache.removeAll(); lock.unlock()
        // 【v2.16.2】联动清盘面图缓存：ZIP 里新增/替换 dial_speed、dial_music 后立即生效
        DialFaceImage.clearCache()
        // 【v2.17.2】联动清装饰框缓存：dial_frame 图片/JSON 替换后立即生效
        DialFrameImage.clearCache()
    }
}
