//
//  SkinFontManager.swift
//  GPSTracker — v2.18.2
//
//  皮肤包自带字体：装饰层（decor）文字可换用皮肤 ZIP 里捎带的字体文件。
//
//  工作链路：
//    1) 皮肤包内放任意 .ttf/.otf/.ttc 字体文件（可放任意层级子目录）；
//    2) 导入时把字体文件写入沙盒 Documents/SkinPacks/Fonts/<facePackKey>/，
//       并用 CoreText 注册到进程（CTFontManagerRegisterFontsForURL）；
//    3) 从字体文件解析出 PostScript 字体名，存到该皮肤目录的 fontmap.json；
//    4) skin.json 里可写 "decorFont": "字体名" 显式指定，留空则用包内第一个字体；
//    5) 每次 App 启动/回前台，扫描 Fonts/ 下所有字体重新注册（进程重启后注册失效）；
//    6) GenericDecorLayer 用 settings.currentDecorFont 作为 fontName，
//       decor 元素也可用 "font" 字段单独覆盖。
//
//  无字体、字体损坏、名字找不到时一律回退系统字体（Noto Serif SC / 系统宋体），不影响原皮肤。
//

import Foundation
import CoreText
import UIKit

enum SkinFontManager {

    /// 系统回退字体名（与 GenericDecorLayer 默认一致）
    static let fallbackName = "Noto Serif SC"

    /// 支持的字体扩展名
    private static let fontExts = ["ttf", "otf", "ttc"]

    // MARK: - 目录

    /// 字体根沙盒目录（不存在则创建）
    static func fontsRootDir() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("SkinPacks", isDirectory: true)
            .appendingPathComponent("Fonts", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// 某个皮肤的字体专属目录
    static func fontsDir(packKey: String) -> URL {
        let dir = fontsRootDir().appendingPathComponent(packKey.isEmpty ? "_default" : packKey, isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func isFontFile(_ name: String) -> Bool {
        fontExts.contains((name as NSString).pathExtension.lowercased())
    }

    // MARK: - 注册

    /// 注册一个字体文件到当前进程，返回解析到的 PostScript 字体名列表。
    @discardableResult
    static func registerFont(at url: URL) -> [String] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        var err: Unmanaged<CFError>?
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, &err)
        // 解析 PostScript 名（注册成功与否都尝试，容错）
        var names: [String] = []
        if let descs = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] {
            for d in descs {
                let font = CTFontCreateWithFontDescriptor(d, 0, nil)
                if let n = CTFontCopyPostScriptName(font) as? String, !n.isEmpty {
                    names.append(n)
                }
            }
        }
        return names
    }

    /// 注册某个皮肤目录下的全部字体，返回所有可用字体名（去重，保持稳定顺序）。
    @discardableResult
    static func registerFonts(in packKey: String) -> [String] {
        let dir = fontsDir(packKey: packKey)
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir,
                includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return [] }
        var all: [String] = []
        for f in files where isFontFile(f.lastPathComponent) {
            all.append(contentsOf: registerFont(at: f))
        }
        // 读 fontmap.json 里记录的名字（含用户声明名），一并纳入
        let mapURL = dir.appendingPathComponent("fontmap.json")
        if let data = try? Data(contentsOf: mapURL),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [String] {
            for n in arr where !all.contains(n) { all.append(n) }
        }
        return dedup(all)
    }

    /// App 启动/回前台：扫描 Fonts/ 下所有皮肤目录，重新注册全部字体。
    /// 进程重启后 CoreText 注册会失效，必须重来。
    @discardableResult
    static func registerAllFonts() -> Int {
        let root = fontsRootDir()
        guard let subs = try? FileManager.default.contentsOfDirectory(at: root,
                includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return 0 }
        var count = 0
        for sub in subs {
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: sub.path, isDirectory: &isDir)
            guard isDir.boolValue else { continue }
            count += registerFonts(in: sub.lastPathComponent).count
        }
        return count
    }

    /// 判断某个字体名是否已被系统识别（Font.custom 能否命中）。
    static func isFontAvailable(_ name: String) -> Bool {
        guard !name.isEmpty, name != fallbackName else { return false }
        let ctFont = CTFontCreateWithName(name as CFString, 12, nil)
        guard let actual = CTFontCopyPostScriptName(ctFont) as? String else { return false }
        // 若请求的字体不存在，CoreText 会回退到系统字体，名字会不同
        return actual.caseInsensitiveCompare(name) == .orderedSame
    }

    // MARK: - 导入

    /// 把字体文件写入皮肤专属目录并注册，返回该皮肤应使用的装饰字体名。
    /// - parameter files: 皮肤包解压出的文件（name/data）
    /// - parameter packKey: 皮肤归属键
    /// - parameter declaredName: skin.json 里显式声明的 decorFont（可为空）
    @discardableResult
    static func installFonts(from files: [(name: String, data: Data)],
                             packKey: String,
                             declaredName: String = "") -> String {
        let fontFiles = files.filter { isFontFile(($0.name as NSString).lastPathComponent) }
        guard !fontFiles.isEmpty else { return declaredName }

        let dir = fontsDir(packKey: packKey)
        var resolvedNames: [String] = []
        for f in fontFiles {
            let fn = (f.name as NSString).lastPathComponent
            let dest = dir.appendingPathComponent(fn)
            try? f.data.write(to: dest)
            resolvedNames.append(contentsOf: registerFont(at: dest))
        }
        // 保存名字表，供下次启动注册（进程重启后需重新注册，但名字无需再解析）
        if let data = try? JSONSerialization.data(withJSONObject: dedup(resolvedNames), options: []) {
            try? data.write(to: dir.appendingPathComponent("fontmap.json"))
        }
        // 选定最终字体名：显式声明 > 解析到的第一个字体名
        let chosen = declaredName.isEmpty ? (dedup(resolvedNames).first ?? declaredName) : declaredName
        return chosen
    }

    private static func dedup(_ arr: [String]) -> [String] {
        var seen = Set<String>()
        return arr.filter { seen.insert($0).inserted }
    }
}
