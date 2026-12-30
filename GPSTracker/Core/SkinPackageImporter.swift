//
//  SkinPackageImporter.swift
//  zip 皮肤包注入器（v2.11.0）
//
//  皮肤包格式（普通 zip，任意压缩软件打包即可）：
//    skin.zip
//      ├─ skin.json     必需：CustomSkin 字段字典（name/accent/dialArc/.../decorJSON/wallpaper）
//      └─ *.jpg/png     可选：壁纸图片；skin.json 的 wallpaper 字段指向其中一张
//
//  导入后：解压到沙盒 Documents/SkinPacks/，壁纸优先从沙盒读取（SkinWallpaper 已改为沙盒优先），
//  皮肤字段写入 CustomSkinManager 存档。整个过程不依赖网络、不依赖 Bundle，无需重做 IPA。
//
//  ZIP 解析自包含： Foundation + Compression（系统自带），支持 stored(0) / deflate(8)。
//

import Foundation
import UIKit
import Compression

enum SkinPackageImporter {

    /// Result 的 Failure 必须是 Error；用轻量结构体包装错误信息。
    struct PackageError: Error, LocalizedError {
        let msg: String
        var errorDescription: String? { msg }
        init(_ m: String) { msg = m }
    }

    struct Installed {
        var skin: CustomSkin
        var packName: String
        var hasWallpaper: Bool
        /// 【v2.16.5】该皮肤包的盘面图归属键（皮肤包才有；链接/内置皮肤为空）
        var facePackKey: String = ""
    }

    private struct UnzippedFile {
        let name: String
        let data: Data
    }

    // 【v2.18.61 安全加固】ZIP / 目录导入上限：防损坏中央目录越界、解压 OOM 与 ZIP 炸弹
    private static let maxZipBytes = 60 * 1024 * 1024
    private static let maxEntryUncompressed = 25 * 1024 * 1024
    private static let maxTotalUncompressed = 80 * 1024 * 1024
    private static let maxEntryCount = 120
    private static let maxCompressionRatio = 250

    // MARK: - 入口

    /// 统一入口：既接受 zip 文件，也接受已解压的文件夹（iOS 文件 App 点 zip 只会展开，
    /// 所以“选文件夹”是最可靠的兜底方式）。
    static func install(from url: URL) -> Result<Installed, PackageError> {
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)

        let files: [UnzippedFile]
        if exists && isDir.boolValue {
            files = filesInDirectory(url)
        } else {
            // 先查文件大小，避免把几百 MB 的文件直接读进内存
            let fileSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
            if fileSize > maxZipBytes {
                return .failure(PackageError("皮肤包超过 60MB，已拒绝导入"))
            }
            let data: Data
            do {
                data = try Data(contentsOf: url)
            } catch {
                return .failure(PackageError("读取皮肤包失败：\(error.localizedDescription)"))
            }
            guard data.count <= maxZipBytes else {
                return .failure(PackageError("皮肤包超过 60MB，已拒绝导入"))
            }
            switch unzip(data) {
            case .failure(let msg):
                return .failure(msg)
            case .success(let f):
                files = f
            }
        }

        guard !files.isEmpty else {
            return .failure(PackageError("皮肤包里没有可读取的文件"))
        }
        return build(files: files, fallbackName: url.deletingPathExtension().lastPathComponent)
    }

    /// 兼容旧调用（zipURL:）
    static func install(zipURL: URL) -> Result<Installed, PackageError> {
        install(from: zipURL)
    }

    /// 读取文件夹里的 skin.json 与图片（含一层子目录，兼容 zip 展开后带一层文件夹的情况）。
    private static func filesInDirectory(_ dir: URL) -> [UnzippedFile] {
        let fm = FileManager.default
        var out: [UnzippedFile] = []
        let enumOpts: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles]
        guard let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: nil, options: enumOpts) else {
            return out
        }
        var total = 0
        for case let fileURL as URL in enumerator {
            if out.count >= Self.maxEntryCount || total >= Self.maxTotalUncompressed { break }
            let size = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? NSNumber)?.intValue ?? 0
            guard size <= Self.maxEntryUncompressed, total + size <= Self.maxTotalUncompressed else { continue }
            guard let data = try? Data(contentsOf: fileURL) else { continue }
            total += data.count
            out.append(UnzippedFile(name: fileURL.lastPathComponent, data: data))
        }
        return out
    }

    private static func build(files: [UnzippedFile], fallbackName: String) -> Result<Installed, PackageError> {
            guard let jsonFile = files.first(where: {
                ($0.name as NSString).lastPathComponent.lowercased() == "skin.json"
            }) else {
                return .failure(PackageError("皮肤包里缺少 skin.json（请用压缩软件把 skin.json 打进包内）"))
            }
            guard jsonFile.data.count <= 512 * 1024 else {
                return .failure(PackageError("skin.json 超过 512KB，已拒绝导入"))
            }
            guard let obj = try? JSONSerialization.jsonObject(with: jsonFile.data, options: []),
                  var dict = obj as? [String: Any] else {
                return .failure(PackageError("skin.json 不是合法的 JSON 对象"))
            }

            // 允许 skin.json 把 decor 直接写成 JSON 对象/数组（网页导出的 decor），统一转成字符串
            if dict["decorJSON"] as? String == nil, let decor = dict["decor"],
               let ddata = try? JSONSerialization.data(withJSONObject: decor, options: []),
               let dstr = String(data: ddata, encoding: .utf8) {
                dict["decorJSON"] = dstr
            }

            var skin = CustomSkinManager.fromDict(dict)
            if skin.name.isEmpty {
                skin.name = fallbackName
            }

            // 【v2.16.5】盘面图按皮肤隔离：每个皮肤包生成自己的归属键，
            // dial_speed/dial_music 落到该键专属目录，切换皮肤时各读各的。
            // 归属键优先取 skin.json 显式声明的 facePackKey，否则用包名派生（稳定唯一）。
            let faceKey = facePackKey(for: dict, fallbackName: fallbackName, skinName: skin.name)
            skin.facePackKey = faceKey

            // 图片写入沙盒：普通壁纸 → SkinPacks/ 根目录；盘面图 → Faces/<faceKey>/ 专属目录
            let images = files.filter { isImage($0.name) }
            if !images.isEmpty {
                let dir = skinsDir()
                let fdir = facesDir(packKey: faceKey)
                for img in images {
                    let fn = (img.name as NSString).lastPathComponent
                    if let normalized = DialFaceImage.normalizedName(forFile: fn),
                       DialFaceImage.isCustomFace(file: fn) {
                        // 盘面图（dial_speed/dial_music）：规范化文件名后写入皮肤专属目录
                        try? img.data.write(to: fdir.appendingPathComponent(normalized))
                    } else if let frameName = DialFrameImage.normalizedName(forFile: fn),
                              DialFrameImage.isCustomFrame(file: fn) {
                        // 【v2.17.2】装饰框图（dial_frame.png/jpg）：写入皮肤专属目录
                        try? img.data.write(to: fdir.appendingPathComponent(frameName))
                    } else {
                        // 普通壁纸：写根目录
                        try? img.data.write(to: dir.appendingPathComponent(fn))
                    }
                }
                // 【v2.17.2】装饰框 JSON（dial_frame.json）也写入专属目录
                for f in files where ((f.name as NSString).lastPathComponent.lowercased() == DialFrameImage.jsonName) {
                    try? f.data.write(to: fdir.appendingPathComponent(DialFrameImage.jsonName))
                }
                // 【v2.16.2】盘面图（dial_speed/dial_music）是保留名，只做盘面纹理，
                // 不能被兜底当成整屏壁纸，否则玩家只放盘面图时整屏会铺一张方形盘面图。
                // 【v2.17.2】装饰框图 dial_frame 同样是保留名，排除。
                let wallpaperCandidates = images.filter {
                    !DialFaceImage.isCustomFace(file: $0.name) && !DialFrameImage.isCustomFrame(file: $0.name)
                }
                let wanted = skin.wallpaper
                if !wanted.isEmpty, images.contains(where: { ($0.name as NSString).lastPathComponent == wanted }) {
                    // 保持原样：skin.json 指定的壁纸名与包内文件一致
                } else if let first = wallpaperCandidates.first {
                    skin.wallpaper = (first.name as NSString).lastPathComponent
                } else {
                    // 包里只有盘面图、没有可用壁纸：留空，不误套内置壁纸
                    skin.wallpaper = ""
                }
            } else {
                // 包里没有图片：不误指向 Bundle 同名图，避免套错内置壁纸
                skin.wallpaper = ""
            }

            // 【v2.18.2】皮肤包自带字体（ttf/otf/ttc）：写入专属目录 → CoreText 注册 → 回填 decorFont。
            // 只影响装饰层文字，字体损坏/无字体一律回退系统字体，不影响皮肤其余部分。
            let fontTuples = files.map { (name: $0.name, data: $0.data) }
            let resolvedFont = SkinFontManager.installFonts(from: fontTuples,
                                                            packKey: faceKey,
                                                            declaredName: skin.decorFont)
            if !resolvedFont.isEmpty { skin.decorFont = resolvedFont }

        return .success(Installed(skin: skin,
                                  packName: skin.displayName,
                                  hasWallpaper: !skin.wallpaper.isEmpty,
                                  facePackKey: faceKey))
    }

    private static func isImage(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return ["jpg", "jpeg", "png"].contains(ext)
    }

    /// 沙盒皮肤包目录（不存在则创建）
    static func skinsDir() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("SkinPacks", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// 【v2.16.5】某个皮肤的盘面图专属目录（不存在则创建）。
    static func facesDir(packKey: String) -> URL {
        let base = skinsDir().appendingPathComponent("Faces", isDirectory: true)
        let dir = base.appendingPathComponent(packKey.isEmpty ? "_default" : packKey, isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// 【v2.16.5】生成盘面图归属键：
    ///  skin.json 里可显式写 "facePackKey": "xxx"（最稳，推荐皮肤作者用）；
    ///  否则用包名/皮肤名做 ASCII 安全化（去空格、斜杠、中文转拼音位由 hash 保证唯一）。
    /// 同一个皮肤包重复导入会得到同样的键，从而覆盖同一目录，不会堆叠。
    private static func facePackKey(for dict: [String: Any], fallbackName: String, skinName: String) -> String {
        if let explicit = dict["facePackKey"] as? String, !explicit.isEmpty {
            return safeKey(explicit)
        }
        let seed = skinName.isEmpty ? fallbackName : skinName
        return safeKey(seed)
    }

    /// 把任意字符串转成安全的目录名（保留中英文数字与 -_，其余转 _，限长 60）。
    private static func safeKey(_ raw: String) -> String {
        var out = ""
        for ch in raw.lowercased() {
            if ch.isLetter || ch.isNumber || ch == "-" || ch == "_" {
                out.append(ch)
            } else if !out.hasSuffix("_") {
                out.append("_")
            }
            if out.count >= 60 { break }
        }
        out = out.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        // 纯中文名也可能 Out 为空（isLetter 对中文为 true，通常不会），兜底
        return out.isEmpty ? "pack" : out
    }

    // MARK: - ZIP 解析（central directory 方式，稳定取到准确大小）

    /// 带边界检查的小端读取，损坏 ZIP 绝不越界访问
    private static func u16(_ b: [UInt8], _ i: Int) -> UInt16? {
        guard i >= 0, i + 2 <= b.count else { return nil }
        return UInt16(b[i]) | (UInt16(b[i + 1]) << 8)
    }

    private static func u32(_ b: [UInt8], _ i: Int) -> UInt32? {
        guard i >= 0, i + 4 <= b.count else { return nil }
        return UInt32(b[i]) | (UInt32(b[i + 1]) << 8) | (UInt32(b[i + 2]) << 16) | (UInt32(b[i + 3]) << 24)
    }

    private static func unzip(_ data: Data) -> Result<[UnzippedFile], PackageError> {
        let bytes = [UInt8](data)
        guard bytes.count >= 22 else { return .failure(PackageError("皮肤包文件过小或已损坏")) }

        // 从尾部回扫 EOCD（End of Central Directory），签名起始最大位置 = count - 22
        var eocd: Int? = nil
        let lower = max(0, bytes.count - (65535 + 22))
        for i in stride(from: bytes.count - 22, through: lower, by: -1) {
            if u32(bytes, i).map({ $0 == 0x06054b50 }) == true { eocd = i; break }
        }
        guard let eo = eocd,
              let rawCount = u16(bytes, eo + 10),
              let rawCdOffset = u32(bytes, eo + 16),
              let commentLen = u16(bytes, eo + 20),
              eo + 22 + Int(commentLen) <= bytes.count else {
            return .failure(PackageError("不是有效的 zip 皮肤包（缺少中央目录）"))
        }
        let count = Int(rawCount)
        let cdOffset = Int(rawCdOffset)
        guard count > 0, count <= maxEntryCount, cdOffset >= 0, cdOffset < bytes.count else {
            return .failure(PackageError("皮肤包目录偏移或条目数异常"))
        }

        var files: [UnzippedFile] = []
        var totalUncompressed = 0
        var p = cdOffset
        for _ in 0..<count {
            guard u32(bytes, p).map({ $0 == 0x02014b50 }) == true,
                  let method32 = u16(bytes, p + 10),
                  let comp32 = u32(bytes, p + 20),
                  let uncomp32 = u32(bytes, p + 24),
                  let nameLen32 = u16(bytes, p + 28),
                  let extraLen32 = u16(bytes, p + 30),
                  let commentLen32 = u16(bytes, p + 32),
                  let localOffset32 = u32(bytes, p + 42) else { break }
            let method = Int(method32)
            let compSize = Int(comp32)
            let uncompSize = Int(uncomp32)
            let nameLen = Int(nameLen32)
            let extraLen = Int(extraLen32)
            let entryCommentLen = Int(commentLen32)
            let localOffset = Int(localOffset32)
            let advance = 46 + nameLen + extraLen + entryCommentLen

            // ZIP 炸弹防护：单条目与累计解压上限 + 异常压缩比
            guard compSize <= maxZipBytes,
                  uncompSize <= maxEntryUncompressed,
                  totalUncompressed + uncompSize <= maxTotalUncompressed else {
                return .failure(PackageError("皮肤包解压后体积过大，已拒绝导入"))
            }
            if method == 8, compSize > 0, uncompSize / max(1, compSize) > maxCompressionRatio {
                return .failure(PackageError("皮肤包压缩比异常，已拒绝导入"))
            }
            guard p + 46 + nameLen <= bytes.count, advance > 0, p + advance <= bytes.count else { break }
            let nameBytes = Array(bytes[(p + 46)..<(p + 46 + nameLen)])
            let name = String(bytes: nameBytes, encoding: .utf8)
                ?? String(bytes: nameBytes, encoding: .isoLatin1) ?? ""

            if !name.hasSuffix("/") {
                // 定位 local header 的数据区
                if u32(bytes, localOffset).map({ $0 == 0x04034b50 }) == true,
                   let lNameLen32 = u16(bytes, localOffset + 26),
                   let lExtraLen32 = u16(bytes, localOffset + 28) {
                    let dataStart = localOffset + 30 + Int(lNameLen32) + Int(lExtraLen32)
                    if dataStart >= 0, compSize >= 0, dataStart + compSize <= bytes.count {
                        let comp = Data(bytes[dataStart..<(dataStart + compSize)])
                        let content: Data?
                        if method == 0 {
                            content = compSize == uncompSize ? comp : nil
                        } else if method == 8 {
                            content = inflate(comp, expected: uncompSize)
                        } else {
                            content = nil
                        }
                        if let c = content, c.count == uncompSize {
                            totalUncompressed += c.count
                            files.append(UnzippedFile(name: name, data: c))
                        }
                    }
                }
            }
            p += advance
        }

        if files.isEmpty {
            return .failure(PackageError("皮肤包内没有可读取的文件（或使用了不支持的压缩方式）"))
        }
        return .success(files)
    }

    // MARK: - deflate 解压

    private static func inflate(_ data: Data, expected: Int) -> Data? {
        guard expected > 0, expected <= maxEntryUncompressed else { return nil }
        if let d = inflateOnce(data, expected: expected) { return d }
        // 部分工具产出的是 raw deflate，补一个 zlib 头再试
        var wrapped = Data([0x78, 0x01])
        wrapped.append(data)
        return inflateOnce(wrapped, expected: expected)
    }

    private static func inflateOnce(_ data: Data, expected: Int) -> Data? {
        guard expected > 0, expected <= maxEntryUncompressed, !data.isEmpty else { return nil }
        // 多留 1 字节容量：若真实解压长度超过声明长度，解码返回 0，直接拒绝而不截断或越界
        let capacity = expected + 1
        var output = [UInt8](repeating: 0, count: capacity)
        let count = output.withUnsafeMutableBytes { dst -> Int in
            guard let dBase = dst.baseAddress else { return 0 }
            return data.withUnsafeBytes { src -> Int in
                guard let sBase = src.baseAddress else { return 0 }
                return compression_decode_buffer(
                    dBase.assumingMemoryBound(to: UInt8.self), capacity,
                    sBase.assumingMemoryBound(to: UInt8.self), data.count,
                    nil, COMPRESSION_ZLIB)
            }
        }
        guard count == expected else { return nil }
        return Data(output[0..<count])
    }
}
