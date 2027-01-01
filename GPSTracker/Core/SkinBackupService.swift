//
//  SkinBackupService.swift
//  GPSTracker
//
//  【v2.18.71】已导入皮肤备份 / 恢复。
//  导入皮肤注册表与壁纸/盘面图/装饰框/字体都只存在 App 沙盒里，重装 TrollStore App
//  或换机即丢失。本服务把注册表连同对应资源打包成一个 .gpsskin JSON 备份文件
//  （资源以 base64 内嵌，系统分享面板存到「文件」；恢复时按相对路径写回沙盒）。
//  不依赖 ZIP 二进制格式，iOS 15 兼容，沿用导入器的大小与条目安全上限。
//

import Foundation

enum SkinBackupService {

    private static let format = "gpstracker-skin-backup"
    private static let version = 1
    /// 与 SkinPackageImporter 一致的安全上限
    private static let maxFileBytes = 60 * 1024 * 1024
    private static let maxAssetBytes = 25 * 1024 * 1024
    private static let maxTotalAssets = 80 * 1024 * 1024
    private static let maxAssetCount = 120

    /// 导出结果：备份文件 URL + 套数 + 资源数
    struct ExportResult {
        let url: URL
        let skinCount: Int
        let assetCount: Int
        let sizeBytes: Int
    }

    enum BackupError: Error, LocalizedError {
        case empty
        case tooLarge
        case invalidFormat
        case unsafePath
        case writeFailed(String)

        var errorDescription: String? {
            switch self {
            case .empty:           return "还没有已导入的皮肤可备份"
            case .tooLarge:        return "备份资源超过 60MB 安全上限，已取消"
            case .invalidFormat:   return "不是有效的皮肤备份文件（.gpsskin）"
            case .unsafePath:      return "备份内含非法路径，已拒绝恢复"
            case .writeFailed(let m): return "恢复失败：\(m)"
            }
        }
    }

    // MARK: - 导出

    static func exportBackup() -> Result<ExportResult, BackupError> {
        let entries = CustomSkinManager.shared.importedSkins
        guard !entries.isEmpty else { return .failure(.empty) }

        let root = SkinPackageImporter.skinsDir()
        var totalAssets = 0
        var totalBytes = 0
        var skinPayloads: [[String: Any]] = []

        for e in entries {
            var assets: [String: String] = [:]
            // 壁纸：skin.json 的 wallpaper 字段指向 SkinPacks/ 根目录下的文件
            if let wp = e.dict["wallpaper"] as? String, !wp.isEmpty {
                let name = (wp as NSString).lastPathComponent
                if let data = safeRead(root.appendingPathComponent(name)) {
                    assets[name] = data.base64EncodedString()
                    totalAssets += 1
                    totalBytes += data.count
                }
            }
            // 皮肤专属资源：盘面图 / 装饰框图 / 装饰框 JSON / 字体，按 facePackKey 隔离
            if let faceKey = e.dict["facePackKey"] as? String, !faceKey.isEmpty {
                for sub in ["Faces", "Fonts"] {
                    let dir = root.appendingPathComponent(sub, isDirectory: true)
                        .appendingPathComponent(faceKey, isDirectory: true)
                    for rel in filesUnder(dir, prefix: "\(sub)/\(faceKey)/") {
                        if let data = safeRead(root.appendingPathComponent(rel.path)) {
                            assets[rel.path] = data.base64EncodedString()
                            totalAssets += 1
                            totalBytes += data.count
                        }
                    }
                }
            }
            if totalAssets > maxAssetCount || totalBytes > maxTotalAssets {
                return .failure(.tooLarge)
            }

            skinPayloads.append([
                "key": e.key,
                "name": e.name,
                "source": e.source,
                "importedAt": e.importedAt,
                "dict": e.dict,
                "assets": assets
            ])
        }

        let payload: [String: Any] = [
            "format": format,
            "version": version,
            "exportedAt": Date().timeIntervalSince1970,
            "skins": skinPayloads
        ]
        guard JSONSerialization.isValidJSONObject(payload),
              let data = try? JSONSerialization.data(withJSONObject: payload, options: []) else {
            return .failure(.writeFailed("无法序列化备份数据"))
        }
        guard data.count <= maxFileBytes else { return .failure(.tooLarge) }

        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("GPSTracker_皮肤备份_\(df.string(from: Date())).gpsskin")
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            return .failure(.writeFailed(error.localizedDescription))
        }
        return .success(ExportResult(url: url, skinCount: entries.count,
                                     assetCount: totalAssets, sizeBytes: data.count))
    }

    // MARK: - 恢复

    /// 从 .gpsskin 文件恢复已导入皮肤（保留原导入时间，按 key 去重合并）
    @discardableResult
    static func restore(from url: URL) -> Result<Int, BackupError> {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0, size <= maxFileBytes else { return .failure(.tooLarge) }
        guard let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data, options: []),
              let root = obj as? [String: Any],
              root["format"] as? String == format,
              let skins = root["skins"] as? [[String: Any]] else {
            return .failure(.invalidFormat)
        }

        let destRoot = SkinPackageImporter.skinsDir()
        var restored: [CustomSkinManager.ImportedSkin] = []

        for s in skins {
            guard let key = s["key"] as? String,
                  let name = s["name"] as? String,
                  let source = s["source"] as? String,
                  let dict = s["dict"] as? [String: Any] else { continue }
            let importedAt = s["importedAt"] as? Double ?? Date().timeIntervalSince1970
            let assets = s["assets"] as? [String: String] ?? [:]

            for (rel, b64) in assets {
                guard isSafeRelative(rel), let raw = Data(base64Encoded: b64),
                      raw.count <= maxAssetBytes else { return .failure(.unsafePath) }
                let target = destRoot.appendingPathComponent(rel)
                do {
                    try FileManager.default.createDirectory(at: target.deletingLastPathComponent(),
                                                            withIntermediateDirectories: true)
                    try raw.write(to: target, options: .atomic)
                } catch {
                    return .failure(.writeFailed(error.localizedDescription))
                }
            }
            restored.append(CustomSkinManager.ImportedSkin(key: key, name: name,
                                                           source: source, dict: dict,
                                                           importedAt: importedAt))
        }
        guard !restored.isEmpty else { return .failure(.invalidFormat) }
        CustomSkinManager.shared.restoreImported(entries: restored)
        SkinWallpaper.clearCache()
        return .success(restored.count)
    }

    // MARK: - 工具

    /// 只允许 SkinPacks 根目录内的相对路径，禁止 .. 与绝对路径穿越
    private static func isSafeRelative(_ path: String) -> Bool {
        guard !path.isEmpty, !path.hasPrefix("/"), !path.contains(".."),
              !path.contains("\\") else { return false }
        return true
    }

    private static func safeRead(_ url: URL) -> Data? {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0, size <= maxAssetBytes else { return nil }
        return try? Data(contentsOf: url)
    }

    private struct RelFile {
        let path: String
    }
    private static func filesUnder(_ dir: URL, prefix: String) -> [RelFile] {
        let fm = FileManager.default
        guard let e = fm.enumerator(at: dir, includingPropertiesForKeys: nil,
                                    options: [.skipsHiddenFiles]) else { return [] }
        var out: [RelFile] = []
        for case let f as URL in e {
            let rel = prefix + f.lastPathComponent
            out.append(RelFile(path: rel))
        }
        return out
    }
}
