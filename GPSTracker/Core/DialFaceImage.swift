import Foundation
import SwiftUI
import UIKit

/// 【v2.16.5】玩家自定义盘面背景图加载器（按皮肤隔离）
///
/// 盘面图不是全局独立的一张，而是归属于各自皮肤：每个皮肤包可自带自己的
/// dial_speed / dial_music，导入后落到该皮肤专属目录：
///     Documents/SkinPacks/Faces/<facePackKey>/dial_speed.jpg
/// 切换皮肤时按当前皮肤的 facePackKey 读取，实现"每个皮肤都不一样"；
/// 皮肤没带盘面图时返回 nil，渲染层回退到该皮肤自带的纹理/纯色（默认）。
///
/// 命名约定（固定保留名，写在 skin.json 同级的 ZIP 根目录）：
///   - dial_speed.jpg / dial_speed.png  → 车速盘 / 雷达盘（左盘）盘面背景
///   - dial_music.jpg / dial_music.png  → 音乐盘（右盘）盘面背景
///
/// 兼容：
///   - 旧版写在根目录的 dial_speed/dial_music 作为"全局自定义图"，
///     仅当皮肤未声明 facePackKey 时读取（老用户升级后图不丢）。
///   - Bundle 同名资源作为全局默认兜底。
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

    /// 当前皮肤声明的盘面图归属键（空 = 未声明 → 走根目录全局图 / Bundle 默认）。
    static var currentPackKey: String {
        CustomSkinManager.shared.skin?.facePackKey ?? ""
    }

    /// 按槽位加载"当前皮肤"的盘面图；找不到返回 nil（调用方回退皮肤自带纹理/纯色）。
    static func image(for slot: Slot) -> UIImage? {
        image(for: slot, packKey: currentPackKey)
    }

    /// 按槽位 + 归属键加载。
    /// - packKey 非空：只读该皮肤专属目录；没有图就返回 nil（保证"无图用默认"，
    ///   不会串到别的皮肤或旧的全局图）。
    /// - packKey 为空：读根目录旧版全局图，再回退 Bundle 同名资源。
    static func image(for slot: Slot, packKey: String) -> UIImage? {
        let cacheKey = "\(packKey)|" + slot.rawValue
        lock.lock()
        if let hit = cache[cacheKey] { lock.unlock(); return hit }
        lock.unlock()

        var image: UIImage?

        if !packKey.isEmpty {
            // 皮肤专属目录：每个皮肤各读各的，互不影响
            let dir = SkinPackageImporter.facesDir(packKey: packKey)
            for ext in extensions {
                let url = dir.appendingPathComponent("\(slot.rawValue).\(ext)")
                if let img = UIImage(contentsOfFile: url.path) { image = img; break }
            }
        } else {
            // 未声明归属：旧版根目录全局自定义图
            let dir = SkinPackageImporter.skinsDir()
            for ext in extensions {
                let url = dir.appendingPathComponent("\(slot.rawValue).\(ext)")
                if let img = UIImage(contentsOfFile: url.path) { image = img; break }
            }
        }

        // Bundle 同名资源作为全局默认兜底（皮肤无自定义图时的默认盘面）
        if image == nil {
            for ext in extensions {
                if let url = Bundle.main.url(forResource: slot.rawValue, withExtension: ext),
                   let img = UIImage(contentsOfFile: url.path) { image = img; break }
            }
        }

        if let img = image {
            lock.lock(); cache[cacheKey] = img; lock.unlock()
        }
        return image
    }

    /// 该文件名是否为盘面图保留名（供 ZIP 导入器分流，避免被误选为整屏壁纸）。
    static func isCustomFace(file: String) -> Bool {
        slot(forFile: file) != nil
    }

    /// 由包内文件名解析槽位（忽略路径、大小写、扩展名）。
    static func slot(forFile file: String) -> Slot? {
        let base = (((file as NSString).lastPathComponent) as NSString).deletingPathExtension.lowercased()
        return Slot(rawValue: base)
    }

    /// 统一保留名 + 小写后缀（dial_speed.PNG → dial_speed.png），供落盘使用。
    static func normalizedName(forFile file: String) -> String? {
        guard let slot = slot(forFile: file) else { return nil }
        let ext = ((file as NSString).pathExtension).lowercased()
        return "\(slot.rawValue).\(ext)"
    }

    /// 导入新皮肤包后清缓存，避免同名文件仍读到旧图。
    static func clearCache() {
        lock.lock(); cache.removeAll(); lock.unlock()
    }
}
