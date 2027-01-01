import Foundation
import SwiftUI

/// 自定义皮肤：粘贴「RideSpeed 皮肤换肤预览台」网址后，从页面内嵌的 JS 皮肤定义中
/// 解析出当前选中的皮肤组合（背景遮罩 / 速度盘 / 音乐盘）并应用。
///
/// 该页面结构（已核实）：
///   const MASK_SKINS  = { cyber:{name,accent,wash:[..],...}, ... }
///   const DIAL_SKINS  = { cyber:{name,accent,arc,tick,big,unit,needle,face:[..],...}, ... }
///   const MUSIC_SKINS = { cyber:{name,accent,ring,cover:[..],card:[..],title,sub,prog,...}, ... }
///   const PRESETS     = { cyber:{mask:"cyber",dial:"cyber",music:"cyber"}, ... }
///   const state = { mask:"cyber", dial:"cyber", music:"cyber", ... }
///
/// 我们读取 state 指定的 key，从各表里取对应配色，转成 App 可用的颜色字段。
struct CustomSkin: Equatable {

    var name: String = ""
    var accent: String = ""
    // 速度盘
    var dialArc: String = ""
    var dialTick: String = ""
    var dialBig: String = ""
    var dialUnit: String = ""
    var needle: String = ""
    var dialFace: [String] = []
    // 背景遮罩
    var wash: [String] = []
    var background: String = ""
    /// 背景壁纸文件名（Bundle 内，如 mecha.jpg）；空=纯色渐变（v2.1.0）
    var wallpaper: String = ""
    // 音乐盘
    var musicCard: [String] = []
    var musicTitle: String = ""
    var musicSub: String = ""
    // 形状（v2.0.5：来自网址预设 shape/winShape，让圆盘/方盘 + 开窗形状真正生效）
    var shape: String = "circle"      // circle / squircle
    var winShape: String = "arc"      // arc / round / square
    // 【v2.1.9 动态效果】来自 PRESETS 的 rhythm / needle / bezel，让导入皮肤自带律动与光效
    var rhythm: String = ""           // off / soft / beat
    var needleFx: String = ""         // off / pulse / laser / both
    var bezelStyle: String = ""       // classic / glow / glass / mechaBezel ...
    // 【v2.2.6】换肤台盘内特效 fx（energy/track/platinum/dunhuang/xusong…）与背景动态 motion。
    // 通用字段：任何新皮肤导入即带上，渲染层按 fx 自动套对应特效，不硬编码皮肤名。
    var fx: String = ""               // 来自 DIAL_SKINS.fx
    var motion: String = ""           // 来自 MASK_SKINS.motion
    /// 【v2.15.0】表盘形态与指针形状：由皮肤数据驱动，导入即切换，无需重打包 App。
    /// dialStyle 对应 DialStyle(rawValue)：classic/radar/hud/ring/arc/wave/polar/seg/dual
    /// needleStyle 对应 NeedleStyle(rawValue)：standard/slim/blade/diamond/glow/none
    var dialStyle: String = ""
    var needleStyle: String = ""
    /// 【v2.16.5】盘面图归属键：皮肤包自带的 dial_speed/dial_music 存在该键专属目录，
    /// 切换皮肤时各读各的，实现"每个皮肤盘面不一样"。空=无专属盘面图，走默认/旧全局图。
    var facePackKey: String = ""
    /// 【v2.18.2】装饰层文字字体名（皮肤包可捎带 ttf/otf，导入时注册到系统）。
    /// skin.json 的 "decorFont" 显式指定；留空则用包内第一个字体的 PostScript 名。
    /// 为空/字体不存在时，GenericDecorLayer 回退系统字体。仅影响 decor 文字，不影响表盘数字/歌词。
    var decorFont: String = ""
    /// 【v2.10.0 B方案】网页 MASK_SKINS[key].decor 的原始 JSON 字面量（{canvas,elements}）。
    /// 由 SkinJSParser 括号配对提取，交给 GenericDecorLayer 通用渲染器解释执行。
    /// 为空表示该皮肤无声明式装饰（走传统 wash / motion 分支）。
    var decorJSON: String? = nil

    /// 【v2.18.26 动态特效】网页四季场景的粒子类型显式声明：petal/sun/leaf/snow。
    /// 打通断链：以前网页写了 particle 但皮肤包不解析，导入 App 后靠名称关键词猜，
    /// 现在显式读取，四季粒子皮肤导入即精确生效。空=沿用关键词自动匹配。
    var particle: String = ""
    /// 【v2.18.26】粒子数量覆盖（0=用各场景默认：雪54/雨58/花叶24）。皮肤作者可调。
    var particleCount: Int = 0
    /// 【v2.18.26】粒子速度倍率（0=用默认1.0；如 1.5 表示粒子飘落快 50%）。
    var particleSpeed: Double = 0
    /// 【v2.18.26】车速联动开关：动效强度随实时车速变化（低速安静、高速燃烧）。空/1=开。
    var speedReactive: String = ""
    /// 【v2.18.26】触发动效开关：起步扫描加速、急刹涟漪、超速红边。空/1=开。
    var triggerFx: String = ""

    /// 【v2.18.27】桌面宠物表情：空/0=关闭（老皮肤完全不变）；
    /// "robot"=蓝眼机器人（默认样式），"cat"=猫耳宠物。也接受 "1"=robot。
    var petFace: String = ""
    /// 【v2.18.27】宠物表情大小占表盘半径比例（0=默认0.52；范围建议 0.3~0.8）。
    var petSize: Double = 0

    // MARK: - 【v2.18.30】宠物皮肤接口（做皮肤时顺带配宠物）
    /// 宠物主题色（十六进制）。空=按样式取默认（robot 青 / cat 橘）。
    var petColor: String = ""
    /// 宠物位置：相对左盘中心的偏移，单位=盘半径倍数。默认 (-0.50, +0.62)=左下让开数字。
    /// 皮肤作者可调，例如 (-0.5, 0.6) 靠左下、(0.55, 0.55) 靠右下。
    var petX: Double = -0.50
    var petY: Double = 0.62
    /// 自主活动开关："1"/"on"=开（默认），"0"/"off"=关。空=跟随 App 全局设置。
    var petAuto: String = ""
    /// 状态条（心情/饱食/活力）开关："1"/"on"=开（默认），"0"/"off"=关。空=跟随全局。
    var petStats: String = ""
    /// 气泡台词开关："1"/"on"=开（默认），"0"/"off"=关。空=跟随全局。
    var petBubbles: String = ""
    /// 自定义气泡台词（可选）。皮肤作者可写专属口吻；空=用内置台词库。
    var petLines: [String] = []

    /// 解码后的装饰文档（供渲染层直接消费）。
    /// 【v2.12.2】运行时兜底：旧存档/已导入皮肤可能没存 decorJSON（网页动态字靠 HTML 覆盖层读不到），
    /// 这里按皮肤名或壁纸名关键词命中内置装饰，这样老用户无需重新导入即可显示装饰字。
    /// 注意：白地青花(set_qinghua_white)走 motion="white" 由 SkinDecorLayer 绘制，故排除以免重复。
    var decorDoc: DecorDoc? {
        if let doc = DecorDoc.decode(from: decorJSON) { return doc }
        let probe = (name + " " + wallpaper).lowercased()
        // (关键词数组, 内置装饰 key) —— 顺序：先长词后短词，避免"青花"误命中
        // 白地青花走 motion="white"，必须排除，否则与 SkinDecorLayer 重复渲染
        if probe.contains("白地") || probe.contains("qinghua_white") { return nil }
        let fallbacks: [([String], String)] = [
            (["出雨林记","yulin","雨林","夜林"], "set_yulin"),
            (["寒江箫剑","yumu","雨幕"], "set_yumu"),
            (["青绿山水","qinglv"], "set_qinglv"),
            (["宣纸水墨","shuimo_paper"], "set_shuimo_paper"),
            (["水墨写意","shuimo"], "set_shuimo"),
            (["宋韵天青","set_song"], "set_song"),
            (["青花瓷","qinghua"], "set_qinghua"),
            (["醒狮","xingshi","锦鲤"], "set_xingshi"),
            (["烟雨","yanyu","ip_xusong"], "set_yanyu"),
            (["忽略不计","hulve","夜山烟雨"], "set_hulve"),
            (["断桥残雪","duqiao","duanqiao"], "set_duqiao"),
            (["有何不可","hebuke"], "set_hebuke"),
            (["宿敌","sudi"], "set_sudi"),
        ]
        for (keywords, key) in fallbacks {
            if keywords.contains(where: { probe.contains($0) }),
               let json = BuiltInDecor.json(forKey: key) {
                return DecorDoc.decode(from: json)
            }
        }
        return nil
    }

    var displayName: String { name.isEmpty ? "网址皮肤" : name }

    /// 【v2.2.9】从链接解析出的一个可选套系（PRESETS 里的一项）
    struct LinkedSkin: Identifiable, Equatable {
        let key: String          // 套系 id（如 set_xusong），用于 ?skin= 与选中态
        var name: String         // 显示名（PRESETS.name，如"许嵩·荧光星海"）
        var skin: CustomSkin     // 解析出的完整皮肤
        var id: String { key }
    }

    /// 当前皮肤的表盘外形（含缺省保护）
    var skinShape: SkinShape { SkinShape(rawValue: shape) ?? .circle }
    /// 当前皮肤的开窗形状（含缺省保护）
    var windowShape: WindowShape { WindowShape(rawValue: winShape) ?? .arc }

    /// 把任意 hex 字符串转 Color，宽松处理，失败返回 fallback。
    /// v2.0.4：统一走 SafeColor（deviceRGB），彻底移除 Color(.sRGB,...) 桥接构造。
    static func color(_ hex: String?, fallback: Color) -> Color {
        SafeColor.make(hex, fallback: fallback)
    }
}

// MARK: - 轻量 JS 对象解析
// 这些皮肤表是「简单 JS 对象字面量」：key:{字段:值, 字段:[...], ...}，
// 没有嵌套函数/复杂表达式。用一个括号深度扫描器提取指定 const 对象的源码，
// 再用正则取字段，足够覆盖该页面，且不依赖任何第三方库。
enum SkinJSParser {

    /// 从源码里提取 `const NAME = { ... }` 的大括号内容（按深度配平）
    static func objectBody(_ src: String, named name: String) -> String? {
        guard let range = src.range(of: "const \(name)") else { return nil }
        var i = range.upperBound
        // 找到第一个 {
        while i < src.endIndex, src[i] != "{" { i = src.index(after: i) }
        guard i < src.endIndex else { return nil }
        let start = i
        var depth = 0
        var inStr = false
        var esc = false
        while i < src.endIndex {
            let ch = src[i]
            if inStr {
                if esc { esc = false }
                else if ch == "\\" { esc = true }
                else if ch == "\"" { inStr = false }
            } else {
                if ch == "\"" { inStr = true }
                else if ch == "{" { depth += 1 }
                else if ch == "}" {
                    depth -= 1
                    if depth == 0 {
                        return String(src[src.index(after: start)..<i])
                    }
                }
            }
            i = src.index(after: i)
        }
        return nil
    }

    /// 提取字符串字段： key:"value" 或 key:'value'
    static func string(_ body: String, key: String) -> String? {
        let p = "(?:^|[\\s,])\(key)\\s*:\\s*\"([^\"]*)\""
        guard let re = try? NSRegularExpression(pattern: p, options: []) else { return nil }
        let ns = body as NSString
        guard let m = re.firstMatch(in: body, options: [], range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    /// 【v2.10.0 B方案】从皮肤对象体里提取 `decor:{...}`（或 `decor:[...]`）的原文。
    /// 大括号/中括号配对扫描，忽略字符串内的括号与转义，返回含外层括号的合法 JSON 字面量。
    /// 网页实际写法是对象 `decor:{"canvas":{...},"elements":[...]}`，故同时支持 `{` 与 `[` 起始。
    static func decorLiteral(_ body: String, key: String = "decor") -> String? {
        guard let range = body.range(of: key) else { return nil }
        var i = range.upperBound
        // 找到 decor 后面第一个 { 或 [（跳过空白、冒号）
        var open: Character? = nil
        while i < body.endIndex {
            let c = body[i]
            if c == "{" || c == "[" { open = c; break }
            if c == "," || c == "}" { return nil }   // 越界到下一字段，说明没有 decor
            i = body.index(after: i)
        }
        guard let openChar = open else { return nil }
        let closeChar: Character = (openChar == "{") ? "}" : "]"
        let start = i
        var depth = 0
        var inStr = false
        var esc = false
        while i < body.endIndex {
            let c = body[i]
            if inStr {
                if esc { esc = false }
                else if c == "\\" { esc = true }
                else if c == "\"" { inStr = false }
            } else {
                if c == "\"" { inStr = true }
                else if c == openChar { depth += 1 }
                else if c == closeChar {
                    depth -= 1
                    if depth == 0 {
                        return String(body[start...i])   // 含外层括号 → 合法 JSON
                    }
                }
            }
            i = body.index(after: i)
        }
        return nil
    }

    /// 提取数组字段： key:["#aaa","#bbb"]
    static func array(_ body: String, key: String) -> [String] {
        let p = "(?:^|[\\s,])\(key)\\s*:\\s*\\[([^\\]]*)\\]"
        guard let re = try? NSRegularExpression(pattern: p, options: []) else { return [] }
        let ns = body as NSString
        guard let m = re.firstMatch(in: body, options: [], range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return [] }
        let raw = ns.substring(with: m.range(at: 1))
        let q = "\"([^\"]*)\""
        guard let qre = try? NSRegularExpression(pattern: q, options: []) else { return [] }
        let qns = raw as NSString
        var out: [String] = []
        for qm in qre.matches(in: raw, options: [], range: NSRange(location: 0, length: qns.length)) {
            if qm.numberOfRanges > 1 { out.append(qns.substring(with: qm.range(at: 1))) }
        }
        return out
    }
}

/// 自定义皮肤管理器
final class CustomSkinManager: ObservableObject {

    static let shared = CustomSkinManager()

    /// 【v2.18.61】外链换肤超时与体积上限：防止外网卡死或超大响应占满内存
    private static let remoteTimeout: TimeInterval = 10
    private static let maxRemoteBytes = 2 * 1024 * 1024
    private static let remoteSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = remoteTimeout
        cfg.timeoutIntervalForResource = 15
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    private let urlKey = "gpstracker.customSkinURL"
    private let archiveKey = "gpstracker.customSkinArchive"  // 存解析后的字段字典

    @Published var skin: CustomSkin?
    @Published var sourceURL: String = ""
    @Published var lastError: String = ""
    /// 【v2.2.9】从粘贴的链接解析出的全部套系选项（点选即套用，不再覆盖式导入单个）
    @Published var linkedSkins: [CustomSkin.LinkedSkin] = []
    /// 【v2.11.1】外部打开 zip（长按 zip→用本 App 打开）导入结果，供首页横幅提示。
    @Published var externalImportNotice: String = ""

    // MARK: - 【v2.11.8】已导入皮肤注册表
    /// zip 皮肤包导入后注册到这里，持久化为字典数组，供皮肤库"已导入"分区展示/点选/删除。
    /// 每条存：key（唯一 id）、name（显示名）、source（sourceURL，用于选中态）、dict（CustomSkin 字段字典）。
    private let importedRegistryKey = "gpstracker.importedSkinRegistry"
    struct ImportedSkin: Identifiable, Equatable {
        let key: String
        var name: String
        var source: String
        var dict: [String: Any]
        /// 【v2.18.67】导入时间（Unix 秒），快捷换肤与皮肤库按最新导入排最前
        var importedAt: Double = 0
        var id: String { key }
        var skin: CustomSkin { CustomSkinManager.fromDict(dict) }
        static func == (a: ImportedSkin, b: ImportedSkin) -> Bool { a.key == b.key && a.source == b.source && a.name == b.name }
    }
    @Published var importedSkins: [ImportedSkin] = []

    private init() {
        // 【v2.11.4】确保"皮肤包"收件文件夹存在（用户在文件 App 把 zip 丢进这里，App 自动识别）
        Self.ensureDropFolder()
        sourceURL = UserDefaults.standard.string(forKey: urlKey) ?? ""
        loadImportedRegistry()
        if let d = UserDefaults.standard.dictionary(forKey: archiveKey) {
            skin = Self.fromDict(d)
        } else if let console = SkinLibrary.preset(forKey: "set_console") {
            // 【v2.8.0】无存档时默认红蓝掌机（皮肤库保留其他套系，仅默认改为它）。
            // 直接构造 CustomSkin，不调用 apply(preset:)（避免 init 期访问 AppSettings.shared 造成初始化循环）。
            skin = SkinLibrary.customSkin(console)
            sourceURL = "内置·set_console"
            let d = self.toDict(skin!)
            UserDefaults.standard.set(sourceURL, forKey: urlKey)
            UserDefaults.standard.set(d, forKey: archiveKey)
            UserDefaults.standard.set(console.winShape.rawValue, forKey: "gpstracker.windowShapeOverride")
        }
    }

    var isActive: Bool { skin != nil }

    // MARK: - 存档（纯字典，Codable 友好）
    private func toDict(_ s: CustomSkin) -> [String: Any] {
        var dict: [String: Any] = [
            "name": s.name, "accent": s.accent,
            "dialArc": s.dialArc, "dialTick": s.dialTick, "dialBig": s.dialBig,
            "dialUnit": s.dialUnit, "needle": s.needle, "dialFace": s.dialFace,
            "wash": s.wash, "background": s.background, "wallpaper": s.wallpaper,
            "musicCard": s.musicCard, "musicTitle": s.musicTitle, "musicSub": s.musicSub,
            "shape": s.shape, "winShape": s.winShape,
            "rhythm": s.rhythm, "needleFx": s.needleFx, "bezelStyle": s.bezelStyle,
            "fx": s.fx, "motion": s.motion,
            "dialStyle": s.dialStyle, "needleStyle": s.needleStyle,
            "facePackKey": s.facePackKey, "decorFont": s.decorFont,
            // 【v2.18.26】动态特效字段
            "particle": s.particle, "particleCount": s.particleCount,
            "particleSpeed": s.particleSpeed, "speedReactive": s.speedReactive,
            "triggerFx": s.triggerFx, "petFace": s.petFace, "petSize": s.petSize,
            // 【v2.18.30】宠物皮肤接口
            "petColor": s.petColor, "petX": s.petX, "petY": s.petY,
            "petAuto": s.petAuto, "petStats": s.petStats, "petBubbles": s.petBubbles,
            "petLines": s.petLines
        ]
        if let dj = s.decorJSON { dict["decorJSON"] = dj }
        return dict
    }
    /// 【v2.11.0】供 zip 皮肤包导入器复用同一套字段解码规则（internal，模块内可见）。
    static func fromDict(_ d: [String: Any]) -> CustomSkin {
        var s = CustomSkin()
        s.name = d["name"] as? String ?? ""
        s.accent = d["accent"] as? String ?? ""
        s.dialArc = d["dialArc"] as? String ?? ""
        s.dialTick = d["dialTick"] as? String ?? ""
        s.dialBig = d["dialBig"] as? String ?? ""
        s.dialUnit = d["dialUnit"] as? String ?? ""
        s.needle = d["needle"] as? String ?? ""
        s.dialFace = d["dialFace"] as? [String] ?? []
        s.wash = d["wash"] as? [String] ?? []
        s.background = d["background"] as? String ?? ""
        s.wallpaper = d["wallpaper"] as? String ?? ""
        s.musicCard = d["musicCard"] as? [String] ?? []
        s.musicTitle = d["musicTitle"] as? String ?? ""
        s.musicSub = d["musicSub"] as? String ?? ""
        s.shape = d["shape"] as? String ?? "circle"
        s.winShape = d["winShape"] as? String ?? "arc"
        s.rhythm = d["rhythm"] as? String ?? ""
        s.needleFx = d["needleFx"] as? String ?? ""
        s.bezelStyle = d["bezelStyle"] as? String ?? ""
        s.fx = d["fx"] as? String ?? ""
        s.motion = d["motion"] as? String ?? ""
        s.dialStyle = d["dialStyle"] as? String ?? ""
        s.needleStyle = d["needleStyle"] as? String ?? ""
        // 【v2.16.5】盘面图归属键（皮肤包导入时写入；内置/链接皮肤为空→默认）
        s.facePackKey = d["facePackKey"] as? String ?? ""
        // 【v2.18.2】装饰层字体名（皮肤包声明；导入器会把实际注册到的名字回填）
        s.decorFont = d["decorFont"] as? String ?? ""
        // 【v2.18.26】动态特效字段（打通网页 particle 断链 + 参数化）
        s.particle = d["particle"] as? String ?? ""
        if let pc = d["particleCount"] as? Int { s.particleCount = pc }
        else if let pcd = d["particleCount"] as? Double { s.particleCount = Int(pcd) }
        if let ps = d["particleSpeed"] as? Double { s.particleSpeed = ps }
        else if let psi = d["particleSpeed"] as? Int { s.particleSpeed = Double(psi) }
        // 【v2.18.27】桌面宠物字段
        s.petFace = d["petFace"] as? String ?? ""
        if let pf = d["petFace"] as? Bool, pf { s.petFace = "robot" }
        if let pz = d["petSize"] as? Double { s.petSize = pz }
        else if let pzi = d["petSize"] as? Int { s.petSize = Double(pzi) }
        // 【v2.18.30】宠物皮肤接口
        s.petColor = d["petColor"] as? String ?? ""
        if let px = d["petX"] as? Double { s.petX = px }
        else if let pxi = d["petX"] as? Int { s.petX = Double(pxi) }
        if let py = d["petY"] as? Double { s.petY = py }
        else if let pyi = d["petY"] as? Int { s.petY = Double(pyi) }
        s.petAuto = d["petAuto"] as? String ?? ""
        s.petStats = d["petStats"] as? String ?? ""
        s.petBubbles = d["petBubbles"] as? String ?? ""
        s.petLines = d["petLines"] as? [String] ?? []
        s.speedReactive = d["speedReactive"] as? String ?? ""
        s.triggerFx = d["triggerFx"] as? String ?? ""
        // 兼容两种命名：needleStyle / needleShape（皮肤作者可能用后者）
        if s.needleStyle.isEmpty { s.needleStyle = d["needleShape"] as? String ?? "" }
        if s.dialStyle.isEmpty { s.dialStyle = d["dialShape"] as? String ?? "" }
        s.decorJSON = d["decorJSON"] as? String
        return s
    }

    // MARK: - 【v2.11.8】已导入皮肤注册表（皮肤库"已导入"分区数据源）
    private func loadImportedRegistry() {
        guard let arr = UserDefaults.standard.array(forKey: importedRegistryKey) as? [[String: Any]] else {
            importedSkins = []
            return
        }
        let total = arr.count
        importedSkins = arr.enumerated().compactMap { idx, d in
            guard let key = d["key"] as? String,
                  let name = d["name"] as? String,
                  let source = d["source"] as? String,
                  let dict = d["dict"] as? [String: Any] else { return nil }
            // 老注册表无 importedAt：按原数组顺序（越靠前越新）补一个递减时间，保证升级后顺序不变
            let at = d["importedAt"] as? Double ?? Double(total - idx)
            return ImportedSkin(key: key, name: name, source: source, dict: dict, importedAt: at)
        }
    }

    private func saveImportedRegistry() {
        let arr: [[String: Any]] = importedSkins.map { [
            "key": $0.key, "name": $0.name, "source": $0.source, "dict": $0.dict,
            "importedAt": $0.importedAt
        ] }
        UserDefaults.standard.set(arr, forKey: importedRegistryKey)
    }

    /// 导入成功时把皮肤注册进皮肤库（同名包重复导入会更新覆盖并刷新导入时间，不重复堆叠）。
    private func registerImported(skin s: CustomSkin, source: String) {
        let key = "imported." + source
        let entry = ImportedSkin(key: key, name: s.displayName, source: source,
                                 dict: toDict(s), importedAt: Date().timeIntervalSince1970)
        if let i = importedSkins.firstIndex(where: { $0.key == key }) {
            importedSkins[i] = entry
        } else {
            importedSkins.insert(entry, at: 0)
        }
        importedSkins.sort { $0.importedAt > $1.importedAt }
        saveImportedRegistry()
    }

    /// 皮肤库点选已导入皮肤：从存档 dict 还原并套用（含开窗形状/动效）。
    func applyImported(_ entry: ImportedSkin) {
        var s = entry.skin
        // 与内置套系一致：导出包常缺少 decor，按 key 补内置数据驱动装饰。
        if s.decorJSON == nil, let decor = BuiltInDecor.json(forKey: entry.key) {
            s.decorJSON = decor
            s.motion = ""
        }
        skin = s
        sourceURL = entry.source
        lastError = ""
        UserDefaults.standard.set(sourceURL, forKey: urlKey)
        UserDefaults.standard.set(toDict(s), forKey: archiveKey)
        applyDynamicEffects(s)
        // 已导入皮肤自带开窗形状，强制覆盖旧手动值，避免黑背景/错位。
        AppSettings.shared.windowShapeOverride = s.windowShape
        SkinWallpaper.clearCache()
    }

    /// 皮肤库长按删除已导入皮肤（仅从库移除，不影响当前正在用的皮肤）。
    func deleteImported(_ entry: ImportedSkin) {
        importedSkins.removeAll { $0.key == entry.key }
        saveImportedRegistry()
    }

    /// 【v2.18.71】从 .gpsskin 备份恢复已导入皮肤（保留原导入时间，按 key 去重合并）。
    func restoreImported(entries: [ImportedSkin]) {
        guard !entries.isEmpty else { return }
        for e in entries {
            if let i = importedSkins.firstIndex(where: { $0.key == e.key }) {
                importedSkins[i] = e
            } else {
                importedSkins.append(e)
            }
        }
        importedSkins.sort { $0.importedAt > $1.importedAt }
        saveImportedRegistry()
        AppSettings.shared.skinVersion += 1
    }

    // MARK: - 从网址 / 源码文本 / 本地文件加载
    /// urlString 可以是：① http(s) 网址；② 直接粘贴的 HTML 源码文本；③ file:// 本地文件路径。
    func load(from urlString: String, completion: @escaping (Bool, String) -> Void) {
        var trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            finish(false, "请输入皮肤网址或粘贴源码", completion); return
        }

        // 【v2.1.9】情形②：直接粘贴了 HTML 源码 → 本地解析，无需联网
        if trimmed.contains("MASK_SKINS") || trimmed.contains("DIAL_SKINS") || trimmed.contains("<script") {
            // 允许在源码里写 `skin=set_memphis`（独立一行或 ?skin=）指定套系
            var keyFromText: String? = nil
            if let re = try? NSRegularExpression(pattern: "(?:\\?|^|\\n)\\s*skin\\s*=\\s*([A-Za-z0-9_]+)") {
                let ns = trimmed as NSString
                if let match = re.firstMatch(in: trimmed, options: [],
                                             range: NSRange(location: 0, length: ns.length)),
                   match.numberOfRanges > 1 {
                    keyFromText = ns.substring(with: match.range(at: 1))
                }
            }
            self.applyParsed(trimmed, presetKey: keyFromText, source: "本地源码", completion: completion)
            return
        }

        // 【v2.1.9】情形③：file:// 本地文件（设置页文件导入用）
        if trimmed.hasPrefix("file://"), let fileURL = URL(string: trimmed) {
            do {
                let data = try Data(contentsOf: fileURL)
                let html = String(data: data, encoding: .utf8)
                    ?? String(data: data, encoding: .isoLatin1) ?? ""
                self.applyParsed(html, presetKey: nil, source: "本地文件", completion: completion)
            } catch {
                finish(false, "读取文件失败：\(error.localizedDescription)", completion)
            }
            return
        }

        // 情形①：网址
        if !trimmed.hasPrefix("http://") && !trimmed.hasPrefix("https://") {
            trimmed = "https://" + trimmed
        }
        guard let url = URL(string: trimmed) else {
            finish(false, "网址格式不正确", completion); return
        }
        // 【v2.1.9】解析 ?skin=set_memphis 这类 query，直接指定 PRESETS 里的成套皮肤 key
        let presetKey = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "skin" })?.value
        Self.remoteSession.dataTask(with: URLRequest(url: url)) { [weak self] data, _, error in
            guard let self = self else { return }
            guard let data = data, error == nil else {
                self.finish(false, "下载失败：\(error?.localizedDescription ?? "无数据")", completion)
                return
            }
            guard data.count <= Self.maxRemoteBytes else {
                self.finish(false, "外链内容超过 2MB，已拒绝导入", completion)
                return
            }
            let html = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .unicode)
                ?? String(data: data, encoding: .isoLatin1)
                ?? ""
            guard !html.isEmpty else {
                self.finish(false, "页面内容无法解码", completion); return
            }
            self.applyParsed(html, presetKey: presetKey, source: trimmed, completion: completion)
        }.resume()
    }

    /// 统一的"解析成功 → 落盘 + 动态效果 → 回调"流程
    private func applyParsed(_ html: String, presetKey: String?, source: String,
                             completion: @escaping (Bool, String) -> Void) {
        guard let skin = Self.parse(html, presetKey: presetKey) else {
            finish(false, "未找到皮肤定义（需是 RideSpeed 换肤台页面或源码）", completion)
            return
        }
        DispatchQueue.main.async {
            self.skin = skin
            self.sourceURL = source
            self.lastError = ""
            UserDefaults.standard.set(source, forKey: self.urlKey)
            UserDefaults.standard.set(self.toDict(skin), forKey: self.archiveKey)
            // 动态效果（律动/指针光效/边框/开窗形状）即时同步到设置，免重启
            self.applyDynamicEffects(skin)
            let extra = skin.rhythm.isEmpty ? "" : " · \(self.rhythmLabel(skin.rhythm))"
            completion(true, "已应用「\(skin.displayName)」\(extra)，动态效果已生效")
        }
    }

    private func finish(_ ok: Bool, _ msg: String, _ completion: @escaping (Bool, String) -> Void) {
        DispatchQueue.main.async { self.lastError = ok ? "" : msg; completion(ok, msg) }
    }

    /// 【v2.1.9】把网址皮肤携带的动态效果即时写入设置（律动 / 指针光效 / 边框辉光 / 开窗形状）
    private func applyDynamicEffects(_ s: CustomSkin) {
        let st = AppSettings.shared
        if !s.needleFx.isEmpty, let fx = NeedleFx(rawValue: s.needleFx) { st.needleFx = fx }
        // 【v2.15.0】表盘形态 / 指针形状：皮肤显式声明且值合法时才切换，
        // 空值不动用户当前选择（兼容所有旧皮肤包/链接）。
        if !s.dialStyle.isEmpty, let ds = DialStyle(rawValue: s.dialStyle) { st.dialStyle = ds }
        if !s.needleStyle.isEmpty, let ns = NeedleStyle(rawValue: s.needleStyle) { st.needleStyle = ns }
        if !s.bezelStyle.isEmpty {
            st.bezelGlowBoost = ["glow", "glass", "futureBezel", "hudBezel",
                                 "platinumBezel", "memphisBezel", "trackBezel", "energyBezel"].contains(s.bezelStyle)
        }
        // 开窗形状跟随皮肤（用户之前没手动覆盖时才自动跟随，避免覆盖手动选择）
        if st.windowShapeOverride == nil {
            st.windowShapeOverride = s.windowShape
        }
        // 【v2.11.5 根治】皮肤值存在本 manager，但画表盘的 SpeedometerView 观察的是 AppSettings。
        // 上面这些赋值都是有条件的，若都不满足则一次重绘都不触发 → 提示弹了、界面却纹丝不动。
        // 这里无条件自增令牌，强制表盘重算所有读 CustomSkinManager.shared.skin 的计算属性。
        st.skinVersion += 1
    }

    private func rhythmLabel(_ r: String) -> String {
        switch r {
        case "soft": return "轻柔律动"
        case "beat": return "动感节拍"
        default: return "静态"
        }
    }

    // MARK: - 解析 HTML
    /// presetKey：来自 `?skin=set_memphis` 的成套预设 key；有值时优先用它替代 state 的选择，
    /// 这样即使静态页面 state 恒为默认，也能按 URL 参数精确导入指定皮肤（v2.1.9）。
    static func parse(_ html: String, presetKey: String? = nil) -> CustomSkin? {
        let maskBody = SkinJSParser.objectBody(html, named: "MASK_SKINS")
        let dialBody = SkinJSParser.objectBody(html, named: "DIAL_SKINS")
        let musicBody = SkinJSParser.objectBody(html, named: "MUSIC_SKINS")
        let stateBody = SkinJSParser.objectBody(html, named: "state") ?? ""

        // state 里选中的 key（宽松：直接对整个 html 正则 state 片段）
        func stateKey(_ name: String, default d: String) -> String {
            let p = "\(name)\\s*:\\s*\"([^\"]+)\""
            // 只在 state 定义附近找，避免匹配到别处
            let searchArea = String(html.prefix(min(html.count, 32000)))
            guard let re = try? NSRegularExpression(pattern: p, options: []) else { return d }
            let ns = searchArea as NSString
            guard let m = re.firstMatch(in: searchArea, options: [], range: NSRange(location: 0, length: ns.length)),
                  m.numberOfRanges > 1 else { return d }
            return ns.substring(with: m.range(at: 1))
        }
        // state 定义在 html 后半段，直接全局找但限定 `const state = {` 之后 300 字符
        func selectedKey(_ name: String, default d: String) -> String {
            guard let r = html.range(of: "const state"),
                  let brace = html[r.upperBound...].firstIndex(of: "{") else { return d }
            let tail = String(html[brace...].prefix(400))
            let p = "(?:^|[\\s,:])\(name)\\s*:\\s*\"([^\"]+)\""
            guard let re = try? NSRegularExpression(pattern: p, options: []) else { return d }
            let ns = tail as NSString
            guard let m = re.firstMatch(in: tail, options: [], range: NSRange(location: 0, length: ns.length)),
                  m.numberOfRanges > 1 else { return d }
            return ns.substring(with: m.range(at: 1))
        }

        var maskKey = selectedKey("mask", default: "cyber")
        var dialKey = selectedKey("dial", default: "cyber")
        var musicKey = selectedKey("music", default: "cyber")

        // 【v2.2.8】确定实际套系，优先级：
        //   ① URL 带 ?skin=<presetKey>（显式指定，最高）
        //   ② 页面运行时的默认套系 Object.assign(state, PRESETS[id]) 的 fallback id（裸链接跟随网页真实显示）
        //   ③ 都没有才退回静态 const state 的选择（旧版页面兼容）
        // 这样裸链接不再解析成写死的 cyber，而是页面真正展示的默认皮肤。
        var effectivePresetKey = presetKey
        if effectivePresetKey == nil { effectivePresetKey = Self.runtimeDefaultPreset(html) }
        var presetBody: String? = nil
        if let pk = effectivePresetKey, let body = presetObject(forKey: pk, in: html) {
            presetBody = body
            if let v = SkinJSParser.string(body, key: "mask") { maskKey = v }
            if let v = SkinJSParser.string(body, key: "dial") { dialKey = v }
            if let v = SkinJSParser.string(body, key: "music") { musicKey = v }
        }

        // 从各表里取选中 key 的字段（用带 key 边界的正则取一段）
        func fields(_ body: String?, key: String) -> String {
            guard let body = body else { return "" }
            let p = "(?:^|[\\s,])\(key)\\s*:\\s*\\{"
            guard let re = try? NSRegularExpression(pattern: p, options: []) else { return "" }
            let ns = body as NSString
            guard let m = re.firstMatch(in: body, options: [], range: NSRange(location: 0, length: ns.length)) else { return "" }
            let from = Int(m.range.upperBound) - 1  // {
            let tail = String(body[body.index(body.startIndex, offsetBy: from)...].prefix(600))
            return tail
        }

        /// 【v2.10.0 B方案】取 maskBody 里某个 key 的完整对象体（含外层 {}，括号配平），
        /// 用于从中提取超长的 decor 字面量（fields 只取 600 字符会截断）。
        func fullObject(_ body: String?, key: String) -> String {
            guard let body = body else { return "" }
            let p = "(?:^|[\\s,])\(key)\\s*:\\s*\\{"
            guard let re = try? NSRegularExpression(pattern: p, options: []) else { return "" }
            let ns = body as NSString
            guard let m = re.firstMatch(in: body, options: [], range: NSRange(location: 0, length: ns.length)) else { return "" }
            let from = Int(m.range.upperBound) - 1  // 指向 {
            let brace = body.index(body.startIndex, offsetBy: from)
            var i = brace
            var depth = 0, inStr = false, esc = false
            while i < body.endIndex {
                let ch = body[i]
                if inStr {
                    if esc { esc = false }
                    else if ch == "\\" { esc = true }
                    else if ch == "\"" { inStr = false }
                } else {
                    if ch == "\"" { inStr = true }
                    else if ch == "{" { depth += 1 }
                    else if ch == "}" {
                        depth -= 1
                        if depth == 0 { return String(body[brace...i]) }
                    }
                }
                i = body.index(after: i)
            }
            return ""
        }

        let m = fields(maskBody, key: maskKey)
        let d = fields(dialBody, key: dialKey)
        let mu = fields(musicBody, key: musicKey)
        guard !d.isEmpty || !m.isEmpty || !mu.isEmpty else { return nil }

        var s = CustomSkin()
        s.name = SkinJSParser.string(d, key: "name") ?? SkinJSParser.string(m, key: "name") ?? "网址皮肤"
        s.accent = SkinJSParser.string(d, key: "accent") ?? SkinJSParser.string(m, key: "accent") ?? ""
        s.dialArc = SkinJSParser.string(d, key: "arc") ?? s.accent
        s.dialTick = SkinJSParser.string(d, key: "tick") ?? ""
        s.dialBig = SkinJSParser.string(d, key: "big") ?? ""
        s.dialUnit = SkinJSParser.string(d, key: "unit") ?? ""
        s.needle = SkinJSParser.string(d, key: "needle") ?? ""
        s.dialFace = SkinJSParser.array(d, key: "face")
        // 【v2.2.6】盘内特效 fx / 背景动态 motion：通用字段，新皮肤自动带全元素特效
        s.fx = SkinJSParser.string(d, key: "fx") ?? ""
        s.motion = SkinJSParser.string(m, key: "motion") ?? ""
        // 【v2.18.26】动态特效：从 mask/dial 对象体读 particle 等字段（打通网页断链）
        s.particle = SkinJSParser.string(m, key: "particle") ?? SkinJSParser.string(d, key: "particle") ?? ""
        // 【v2.18.27】桌面宠物：从 mask/dial 对象体读 petFace / petSize
        if let pf = SkinJSParser.string(m, key: "petFace") ?? SkinJSParser.string(d, key: "petFace") {
            s.petFace = pf
        }
        if let pzs = SkinJSParser.string(m, key: "petSize") ?? SkinJSParser.string(d, key: "petSize"),
           let pz = Double(pzs) { s.petSize = pz }
        // 【v2.18.30】宠物皮肤接口：颜色/位置/行为开关/自定义台词
        s.petColor = SkinJSParser.string(m, key: "petColor") ?? SkinJSParser.string(d, key: "petColor") ?? ""
        if let pxs = SkinJSParser.string(m, key: "petX") ?? SkinJSParser.string(d, key: "petX"),
           let px = Double(pxs) { s.petX = px }
        if let pys = SkinJSParser.string(m, key: "petY") ?? SkinJSParser.string(d, key: "petY"),
           let py = Double(pys) { s.petY = py }
        s.petAuto = SkinJSParser.string(m, key: "petAuto") ?? SkinJSParser.string(d, key: "petAuto") ?? ""
        s.petStats = SkinJSParser.string(m, key: "petStats") ?? SkinJSParser.string(d, key: "petStats") ?? ""
        s.petBubbles = SkinJSParser.string(m, key: "petBubbles") ?? SkinJSParser.string(d, key: "petBubbles") ?? ""
        s.petLines = SkinJSParser.array(m, key: "petLines").isEmpty
            ? SkinJSParser.array(d, key: "petLines")
            : SkinJSParser.array(m, key: "petLines")
        // 四季皮肤对象里的 weather 也能反推粒子（snow→snow 等），仅当 particle 缺省时
        if s.particle.isEmpty {
            let w = SkinJSParser.string(m, key: "weather") ?? ""
            if w.contains("snow") { s.particle = "snow" }
            else if w.contains("rain") { s.particle = "rain" }
        }
        // 【v2.10.0 B方案】从 mask 皮肤的完整对象体里抠 decor:{...} 原文字面量。
        // 网页实际把 decor 挂在 MASK_SKINS[maskKey]（如 paper），用完整对象体避免 600 字符截断。
        let maskFull = fullObject(maskBody, key: maskKey)
        if let lit = SkinJSParser.decorLiteral(maskFull) {
            s.decorJSON = lit
        }
        // 【v2.13.0 永久根治】网页文字主视觉有三种数据格式(decor / POEM_DATA / FLOAT_DATA)。
        // 标准 decor 没命中时，用通用转换器从 POEM_DATA / FLOAT_DATA 合成装饰层，
        // 这样任何新皮肤粘贴链接即自动带字带动效，无需再手写 BuiltInDecor 重新打包。
        if s.decorJSON == nil {
            s.decorJSON = DecorFromJS.synthesize(forHTML: html, mask: maskKey)
        }
        s.wash = SkinJSParser.array(m, key: "wash")
        s.background = s.wash.first ?? ""
        // 背景壁纸（v2.2.2）：
        // 旧格式 imgSrc:"assets/xxx.jpg" 直接取文件名；
        // 新格式 imgSrc:IMG+"hash"（拼接表达式）无法直接得 URL，改用 maskKey 推断内置文件名
        // ——内置库按同名 key 打包了壁纸（如 platinum→platinum.jpg），加载失败会安全回退 wash 渐变。
        if let src = SkinJSParser.string(m, key: "imgSrc"), src.contains("assets/") {
            s.wallpaper = (src as NSString).lastPathComponent
        } else if SkinJSParser.string(m, key: "imgSrc") == nil {
            // imgSrc 是 IMG+"..." 拼接，解析器取不到纯字符串 → 用 mask key 匹配内置壁纸
            s.wallpaper = maskKey + ".jpg"
        }
        s.musicCard = SkinJSParser.array(mu, key: "card")
        s.musicTitle = SkinJSParser.string(mu, key: "title") ?? ""
        s.musicSub = SkinJSParser.string(mu, key: "sub") ?? ""
        // 形状：优先用 URL 指定的预设，否则从 PRESETS 中 state 选中的预设读取（v2.0.5/v2.1.9）
        let shapeBody = presetBody ?? Self.presetBody(forMask: maskKey, in: html)
        if let pb = shapeBody {
            s.shape = SkinJSParser.string(pb, key: "shape") ?? "circle"
            s.winShape = SkinJSParser.string(pb, key: "winShape") ?? "arc"
            // 【v2.2.5】全屏贴盘开窗套系：这些皮肤在内置库里定义为 fitDisc，
            // 网址导入时页面 winShape 可能是 arc/square，统一覆盖为 fitDisc 保持一致的全屏开窗。
            // presetKey 形如 "set_dunhuang"；maskKey 形如 "dunhuang"。
            let fsKeys = ["set_dunhuang", "set_aurora", "set_lava", "set_xusong",
                          "dunhuang", "aurora", "lava", "xusong",
                          // 【v2.13.3】霓虹夜跑掌机皮肤：网页写 arc 会整屏黑背景，强制 fitDisc
                          "set_console2", "console2",
                          // 【v2.14.0】断桥残雪：全屏贴盘开窗，网页写 arc 会遮雪景，强制 fitDisc
                          "set_duqiao", "duqiao", "set_duanqiao", "duanqiao",
                          "set_hebuke", "hebuke", "set_sudi", "sudi"]
            let pk = presetKey ?? ""
            if fsKeys.contains(pk) || fsKeys.contains(maskKey) {
                s.winShape = "fitDisc"
            }
            // 【v2.1.9 动态效果】律动 / 指针 / 边框成套带入
            s.rhythm = SkinJSParser.string(pb, key: "rhythm") ?? ""
            let needle = SkinJSParser.string(pb, key: "needle") ?? ""
            s.needleFx = Self.fxFromNeedle(needle)
            s.bezelStyle = SkinJSParser.string(pb, key: "bezel") ?? ""
            // 【v2.15.0】表盘形态 / 指针形状：优先读预设(pb)，再回退到 dial/mask 皮肤对象体。
            // 皮肤作者在 PRESETS.set_xxx 里写 dialStyle:"radar", needleStyle:"blade" 即可随链接切换。
            s.dialStyle = SkinJSParser.string(pb, key: "dialStyle")
                ?? SkinJSParser.string(pb, key: "dialShape")
                ?? SkinJSParser.string(d, key: "dialStyle") ?? ""
            s.needleStyle = SkinJSParser.string(pb, key: "needleStyle")
                ?? SkinJSParser.string(pb, key: "needleShape")
                ?? SkinJSParser.string(d, key: "needleStyle") ?? ""
        }
        return s
    }

    /// 【v2.2.9】从换肤台 HTML 解析出 PRESETS 里的全部套系，生成可点选的皮肤选项列表。
    /// 与 parse(html) 只取单个不同：这里遍历 PRESETS 的每个 key，逐个生成 CustomSkin，
    /// 用户粘贴链接后即可看到所有套系并点选套用，不再"覆盖式导入单个还不生效"。
    static func parsePresetList(from html: String) -> [CustomSkin.LinkedSkin] {
        guard let body = SkinJSParser.objectBody(html, named: "PRESETS") else { return [] }
        // 提取 PRESETS 的所有顶层 key（形如 `set_xusong: {`）
        let keyPattern = "(?:^|[\\s,])(\\w+)\\s*:\\s*\\{"
        guard let keyRe = try? NSRegularExpression(pattern: keyPattern, options: []) else { return [] }
        let ns = body as NSString
        var keys: [String] = []
        for m in keyRe.matches(in: body, options: [], range: NSRange(location: 0, length: ns.length)) {
            if m.numberOfRanges > 1 {
                let k = ns.substring(with: m.range(at: 1))
                if !keys.contains(k) { keys.append(k) }
            }
        }
        var out: [CustomSkin.LinkedSkin] = []
        for key in keys {
            guard var skin = parse(html, presetKey: key) else { continue }
            // 显示名优先用 PRESETS 的 name（如"许嵩·荧光星海"），更直观
            if let pb = presetObject(forKey: key, in: html),
               let pname = SkinJSParser.string(pb, key: "name") {
                skin.name = pname
            }
            out.append(CustomSkin.LinkedSkin(key: key, name: skin.displayName, skin: skin))
        }
        return out
    }

    /// 由预设指针 key 推断光效：带 glow/laser/holo/future 字样的用更炫的特效
    private static func fxFromNeedle(_ needle: String) -> String {
        let n = needle.lowercased()
        if n.contains("glow") || n.contains("laser") || n.contains("holo") || n.contains("future") {
            return "both"
        }
        if n.contains("memphis") || n.contains("carbon") || n.contains("pirate") || n.contains("mecha") {
            return "pulse"
        }
        // 【v2.2.2】铂金流光等金属质感指针用 pulse 光效
        if n.contains("platinum") || n.contains("gold") || n.contains("classic") {
            return "pulse"
        }
        return ""
    }

    /// 【v2.2.8】提取页面运行时的默认套系 id。
    /// 新换肤台加载时执行
    ///   `var id = (p && PRESETS[p]) ? p : "set_console"; Object.assign(state, PRESETS[id]);`
    /// 用 JS 在运行时把默认皮肤写进 state —— 静态 `const state={mask:"cyber"...}` 只是占位符。
    /// App 必须读这个 fallback id，裸链接（无 ?skin=）才能解析到页面真正显示的默认皮肤，
    /// 而不是永远拿到写死的 cyber（这正是"导入不显示应有皮肤效果"的根因）。
    static func runtimeDefaultPreset(_ html: String) -> String? {
        let patterns = [
            "var\\s+id\\s*=\\s*\\(p\\s*&&\\s*PRESETS\\[p\\]\\)\\s*\\?\\s*p\\s*:\\s*\"([^\"]+)\"",
            ":\\s*\"([^\"]+)\"\\s*;?\\s*Object\\.assign\\(state\\s*,\\s*PRESETS\\[id\\]\\)"
        ]
        let ns = html as NSString
        for p in patterns {
            guard let re = try? NSRegularExpression(pattern: p, options: []) else { continue }
            if let m = re.firstMatch(in: html, options: [], range: NSRange(location: 0, length: ns.length)),
               m.numberOfRanges > 1 {
                return ns.substring(with: m.range(at: 1))
            }
        }
        return nil
    }

    /// 【v2.1.9】在 PRESETS 表里按外层 key（如 set_memphis）取该套对象体。
    /// PRESETS 的 key 就是 `set_xxx: {...}`，与 presetBody(forMask:) 按内部 mask 字段查找互补。
    private static func presetObject(forKey key: String, in html: String) -> String? {
        guard let body = SkinJSParser.objectBody(html, named: "PRESETS") else { return nil }
        let p = "(?:^|[\\s,])\(key)\\s*:\\s*\\{"
        guard let re = try? NSRegularExpression(pattern: p, options: []) else { return nil }
        let ns = body as NSString
        guard let m = re.firstMatch(in: body, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        let from = Int(m.range.upperBound) - 1  // 指向 {
        let brace = body.index(body.startIndex, offsetBy: from)
        var i = brace
        var depth = 0, inStr = false, esc = false
        while i < body.endIndex {
            let ch = body[i]
            if inStr {
                if esc { esc = false }
                else if ch == "\\" { esc = true }
                else if ch == "\"" { inStr = false }
            } else {
                if ch == "\"" { inStr = true }
                else if ch == "{" { depth += 1 }
                else if ch == "}" {
                    depth -= 1
                    if depth == 0 {
                        return String(body[body.index(after: brace) ..< i]) // 不含外层花括号
                    }
                }
            }
            i = body.index(after: i)
        }
        return nil
    }

    /// 在 PRESETS 表里按 mask key 找到对应预设对象体（用于取 shape/winShape）
    private static func presetBody(forMask mask: String, in html: String) -> String? {
        guard let body = SkinJSParser.objectBody(html, named: "PRESETS") else { return nil }
        // 找 "mask:\"cyber\"" 所在的那一项 {...}
        let pattern = "\\{[^}]*mask\\s*:\\s*\"\(mask)\"[^}]*\\}"
        guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let ns = body as NSString
        guard let m = re.firstMatch(in: body, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range)
    }

    /// v2.0.4：直接套用一套内置皮肤（来自网址皮肤库），无需联网、无需粘贴网址。
    func apply(preset: SkinPreset) {
        let s = SkinLibrary.customSkin(preset)
        skin = s
        sourceURL = "内置·\(preset.key)"
        lastError = ""
        UserDefaults.standard.set(sourceURL, forKey: urlKey)
        UserDefaults.standard.set(self.toDict(s), forKey: archiveKey)
        // 【v2.1.9】内置套系的动态效果即时生效（律动/指针光效/开窗形状）
        applyDynamicEffects(s)
        // 【v2.7.1 黑背景修复】内置预设的开窗形状是设计的一部分（红蓝掌机=fitDisc 地图铺满），
        // 必须强制覆盖旧的手动开窗覆盖，否则残留的 .arc 会让整屏变黑背景。
        // 网址皮肤仍走 applyDynamicEffects 里的 nil 保护，不影响用户手动选择的开窗形状。
        AppSettings.shared.windowShapeOverride = s.windowShape
    }

    /// 【v2.2.9】套用从链接解析出的某个套系（点选选项时调用）。
    /// 与"覆盖式导入"不同：这里明确套用用户点中的那一套，sourceURL 记录 `?skin=key` 便于复现。
    func apply(linked: CustomSkin.LinkedSkin) {
        var s = linked.skin
        // 【v2.11.6】网页 PRESETS 的皮肤定义常不带 decor（动态字靠 HTML 覆盖层，原生读不到）。
        // 若解析出的 skin 没有 decor，按 key 补内置 decor 数据走数据驱动渲染；
        // 网页自带 decor 时不覆盖，保证网页数据优先。
        if s.decorJSON == nil, let decor = BuiltInDecor.json(forKey: linked.key) {
            s.decorJSON = decor
            s.motion = ""   // 避免 SkinDecorLayer 与 GenericDecorLayer 重复渲染
        }
        skin = s
        sourceURL = "链接·\(linked.key)"
        lastError = ""
        UserDefaults.standard.set(sourceURL, forKey: urlKey)
        UserDefaults.standard.set(self.toDict(s), forKey: archiveKey)
        applyDynamicEffects(s)
    }

    /// 【v2.7.0 强化】从链接里识别皮肤套系，直接套用对应的原生内置皮肤。
    /// 支持形式：?skin=set_console / ?preset= / ?s= / #skin=set_console（hash）/ 裸 key / 中文别名"红蓝掌机"。
    /// 命中后强制关闭网页皮肤开关、清掉开窗形状手动覆盖，确保回到"真实地图 + 双盘 + 图标"的原生表盘，
    /// 且开窗形状跟随该套系（红蓝掌机 = arc 咬合开窗），动效即时生效，无需重启。返回是否命中。
    @discardableResult
    func applySkinFromLink(_ urlString: String) -> Bool {
        guard let rawKey = Self.extractSkinKey(from: urlString) else { return false }
        // 解析到标准 key（含 set_ 前缀），并支持中文别名
        guard let resolved = Self.resolvePresetKey(rawKey) else { return false }
        guard let preset = SkinLibrary.preset(forKey: resolved) else { return false }

        let st = AppSettings.shared
        st.windowShapeOverride = nil                     // 清掉旧手动覆盖，让开窗跟随该套系
        apply(preset: preset)                            // 内部 applyDynamicEffects 会设 rhythm/needleFx/开窗形状
        return true
    }

    /// 从任意粘贴文本里提取皮肤 key：URL query、URL fragment、#skin=、裸 key。
    private static func extractSkinKey(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // 1) 中文别名直接命中（用户可能只粘贴名字）
        let aliases: [String: String] = [
            "红蓝掌机": "set_console", "掌机": "set_console", "console": "set_console",
            "joycon": "set_console", "joy-con": "set_console", "switch": "set_console",
            "荧光星海": "set_xusong", "许嵩": "set_xusong", "星海": "set_xusong",
            "断桥残雪": "set_duqiao", "残雪": "set_duqiao", "duqiao": "set_duqiao", "duanqiao": "set_duqiao",
            "有何不可": "set_hebuke", "hebuke": "set_hebuke", "宿敌": "set_sudi", "sudi": "set_sudi"
        ]
        if let a = aliases[trimmed.lowercased()] { return a }

        // 2) URL 解析：query + fragment 都看
        var candidate: String?
        if let url = URL(string: trimmed),
           let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            var items: [URLQueryItem] = comps.queryItems ?? []
            if let frag = comps.fragment, let fragItems = URLComponents(string: "?" + frag)?.queryItems {
                items.append(contentsOf: fragItems)
            }
            for it in items where ["skin", "preset", "s", "set"].contains(it.name.lowercased()) {
                if let v = it.value, !v.isEmpty { candidate = v; break }
            }
        }
        // 3) 兜底：正则直接扫文本（含 #skin=、hash 里的 skin=、独立一行 skin=xxx）
        if candidate == nil {
            let p = "(?:skin|preset|set)\\s*[=:]\\s*([A-Za-z0-9_\\-]+)"
            if let re = try? NSRegularExpression(pattern: p, options: .caseInsensitive) {
                let ns = trimmed as NSString
                if let m = re.firstMatch(in: trimmed, options: [], range: NSRange(location: 0, length: ns.length)),
                   m.numberOfRanges > 1 {
                    candidate = ns.substring(with: m.range(at: 1))
                }
            }
        }
        // 4) 裸 key：整段就是 set_console / console 之类
        if candidate == nil, trimmed.range(of: "^[A-Za-z0-9_\\-]+$", options: .regularExpression) != nil {
            candidate = trimmed
        }
        return candidate
    }

    /// 把任意 key 归一化到皮肤库标准 key（set_ 前缀），处理大小写、连字符、前缀互换。
    private static func resolvePresetKey(_ raw: String) -> String? {
        var k = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // 常见别名（含 set_ 前缀的情况）
        let alias: [String: String] = [
            "set_console": "set_console", "console": "set_console", "set_joycon": "set_console",
            "set_joy-con": "set_console", "joycon": "set_console", "joy-con": "set_console",
            "switch": "set_console", "set_switch": "set_console", "红蓝掌机": "set_console",
            "set_xusong": "set_xusong", "xusong": "set_xusong", "许嵩": "set_xusong",
            // 【v2.13.3】霓虹夜跑·像素都市（console2 掌机第二配色）
            "set_console2": "set_console2", "console2": "set_console2", "霓虹夜跑": "set_console2",
            // 【v2.14.0】许嵩·断桥残雪
            "set_duqiao": "set_duqiao", "duqiao": "set_duqiao", "断桥残雪": "set_duqiao", "残雪": "set_duqiao",
            "set_duanqiao": "set_duqiao", "duanqiao": "set_duqiao",
            "set_hebuke": "set_hebuke", "hebuke": "set_hebuke",
            "set_sudi": "set_sudi", "sudi": "set_sudi"
        ]
        if let a = alias[k] { return a }
        // 通用：去/加 set_ 前缀，连字符转下划线
        k = k.replacingOccurrences(of: "-", with: "_")
        let withPrefix = k.hasPrefix("set_") ? k : "set_" + k
        let withoutPrefix = k.hasPrefix("set_") ? String(k.dropFirst(4)) : k
        if SkinLibrary.preset(forKey: withPrefix) != nil { return withPrefix }
        if SkinLibrary.preset(forKey: withoutPrefix) != nil { return withoutPrefix }
        return withPrefix  // 交回给调用方再判空（保持原行为）
    }

    /// 【v2.2.9】从网址/源码解析出全部套系选项，填充 linkedSkins（不覆盖当前皮肤）。
    /// 用户粘贴链接 → 点"生成选项" → 看到所有套系网格 → 点选套用。
    /// 【v2.5.0】若链接带 ?skin=<key> 且命中内置皮肤，则直接套用（一步到位，不再只生成选项）。
    func generateOptions(from urlString: String, completion: @escaping (Bool, String) -> Void) {
        var trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            finish(false, "请输入皮肤网址或粘贴源码", completion); return
        }
        // 【v2.5.0】网址优先：识别 ?skin=set_console 等，直接套用原生皮肤（保住真实地图与图标）
        var normalized = trimmed
        if !normalized.hasPrefix("http://") && !normalized.hasPrefix("https://") { normalized = "https://" + normalized }
        if applySkinFromLink(normalized) {
            self.linkedSkins = []
            finish(true, "已套用「\(self.skin?.displayName ?? "皮肤")」· 原生表盘（真实地图+图标）", completion)
            return
        }
        // 情形②：直接粘贴源码
        if trimmed.contains("PRESETS") || trimmed.contains("MASK_SKINS") || trimmed.contains("<script") {
            let list = Self.parsePresetList(from: trimmed)
            DispatchQueue.main.async {
                self.linkedSkins = list
                completion(!list.isEmpty, list.isEmpty ? "未找到套系定义" : "已生成 \(list.count) 个皮肤选项，点选即可套用")
            }
            return
        }
        // 情形③：本地文件
        if trimmed.hasPrefix("file://"), let fileURL = URL(string: trimmed) {
            do {
                let data = try Data(contentsOf: fileURL)
                let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
                let list = Self.parsePresetList(from: html)
                DispatchQueue.main.async {
                    self.linkedSkins = list
                    completion(!list.isEmpty, list.isEmpty ? "未找到套系定义" : "已生成 \(list.count) 个皮肤选项")
                }
            } catch {
                finish(false, "读取文件失败：\(error.localizedDescription)", completion)
            }
            return
        }
        // 情形①：网址
        if !trimmed.hasPrefix("http://") && !trimmed.hasPrefix("https://") { trimmed = "https://" + trimmed }
        guard let url = URL(string: trimmed) else { finish(false, "网址格式不正确", completion); return }
        Self.remoteSession.dataTask(with: URLRequest(url: url)) { [weak self] data, _, error in
            guard let self = self else { return }
            guard let data = data, error == nil else {
                self.finish(false, "下载失败：\(error?.localizedDescription ?? "无数据")", completion); return
            }
            guard data.count <= Self.maxRemoteBytes else {
                self.finish(false, "外链内容超过 2MB，已拒绝导入", completion); return
            }
            let html = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .unicode)
                ?? String(data: data, encoding: .isoLatin1) ?? ""

            // 【v2.10.0 B方案热推送】URL 带 ?skin=<key> 且网页 PRESETS 有该 key（即使不在内置库，
            // 如 set_shuimo_paper）→ 直接按该 key 解析套用，decor 数据随链接落地，一键生效。
            if let rawKey = Self.extractSkinKey(from: trimmed) {
                var candidates = [rawKey]
                if !rawKey.hasPrefix("set_") { candidates.append("set_" + rawKey) }
                else { candidates.append(String(rawKey.dropFirst(4))) }
                var hitKey: String? = nil
                for k in candidates where Self.presetObject(forKey: k, in: html) != nil {
                    hitKey = k; break
                }
                if let k = hitKey, var skin = Self.parse(html, presetKey: k) {
                    if let pname = Self.presetObject(forKey: k, in: html)
                        .flatMap({ SkinJSParser.string($0, key: "name") }) {
                        skin.name = pname
                    }
                    DispatchQueue.main.async {
                        self.skin = skin
                        self.sourceURL = "链接·\(k)"
                        self.lastError = ""
                        UserDefaults.standard.set(self.sourceURL, forKey: self.urlKey)
                        UserDefaults.standard.set(self.toDict(skin), forKey: self.archiveKey)
                        self.applyDynamicEffects(skin)
                        self.linkedSkins = []
                        let deco = skin.decorDoc != nil ? " · 装饰已载入" : ""
                        completion(true, "已套用「\(skin.displayName)」\(deco)")
                    }
                    return
                }
            }

            let list = Self.parsePresetList(from: html)
            DispatchQueue.main.async {
                self.linkedSkins = list
                completion(!list.isEmpty,
                           list.isEmpty ? "未找到套系定义（需是换肤台页面）" : "已生成 \(list.count) 个皮肤选项，点选即可套用")
            }
        }.resume()
    }

    /// 【v2.11.1】从外部打开的文件 URL 导入：zip 皮肤包 / 已解压文件夹 / txt / html 源码。
    /// 供 App 入口 .onOpenURL 调用（文件 App 长按 zip → 共享 → 用本 App 打开）。
    func importExternalFile(_ url: URL) {
        let ext = url.pathExtension.lowercased()
        var isDir: ObjCBool = false
        let isFolder = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue

        if ext == "zip" || isFolder {
            importSkinPackage(from: url) { ok, msg in
                DispatchQueue.main.async { self.externalImportNotice = msg }
            }
        } else if ext == "txt" || ext == "html" || ext == "htm" {
            load(from: url.absoluteString) { ok, msg in
                DispatchQueue.main.async { self.externalImportNotice = msg }
            }
        } else {
            externalImportNotice = "不支持的文件类型：\(ext.isEmpty ? "未知" : ext)（请用 zip 皮肤包或 txt/html 源码）"
        }
    }

    /// 【v2.11.0】从 zip 皮肤包注入：解压 → 壁纸落沙盒 → 皮肤落存档 → 即时生效。
    /// 与网址导入互斥（都是设置同一份 skin/skinArchive），但完全离线、不依赖 Bundle。
    func importSkinPackage(from fileURL: URL, completion: @escaping (Bool, String) -> Void) {
        let accessed = fileURL.startAccessingSecurityScopedResource()
        defer { if accessed { fileURL.stopAccessingSecurityScopedResource() } }
        switch SkinPackageImporter.install(from: fileURL) {
        case .failure(let err):
            finish(false, err.localizedDescription, completion)
        case .success(let result):
            let s = result.skin
            DispatchQueue.main.async {
                self.skin = s
                self.sourceURL = "皮肤包·\(result.packName)"
                self.lastError = ""
                UserDefaults.standard.set(self.sourceURL, forKey: self.urlKey)
                UserDefaults.standard.set(self.toDict(s), forKey: self.archiveKey)
                self.applyDynamicEffects(s)
                self.linkedSkins = []
                SkinWallpaper.clearCache()
                // 【v2.11.5】包内自带壁纸时清掉相册壁纸，否则相册图优先级更高会盖住包内壁纸
                if result.hasWallpaper { WallpaperManager.shared.clear() }
                // 【v2.11.8】注册进皮肤库"已导入"分区，之后可随时点选切换
                self.registerImported(skin: s, source: self.sourceURL)
                let deco = s.decorDoc != nil ? " · 装饰已载入" : ""
                let wp = result.hasWallpaper ? " · 壁纸已注入" : ""
                completion(true, "已注入皮肤包「\(s.displayName)」\(wp)\(deco)·已加入皮肤库")
            }
        }
    }

    // MARK: - 【v2.11.4】"皮肤包"文件夹自动识别（把 zip 丢进这个文件夹 → App 回前台自动注入）
    /// 用户在文件 App →「我的 iPhone」→「车速表」→「皮肤包」文件夹，把 zip 放进去；
    /// App 每次回前台 / 点「扫描包」时扫描这个文件夹，找到 zip 或含 skin.json 的文件夹即注入。
    /// 成功后把包移进同目录的「已导入」子文件夹（靠文件消失防重复，同一包改内容再放也能重新导入）。
    /// 兼容：仍扫 Documents 根目录和 Inbox（微信分享落点），方便不想建文件夹的用户。
    private let importedSubfolder = "已导入"

    /// 收件文件夹 URL，不存在则创建（文件名用中文，文件 App 里一眼能认出）。
    static func dropFolderURL() -> URL? {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let dir = docs.appendingPathComponent("皮肤包", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func ensureDropFolder() { _ = dropFolderURL() }

    func scanInboxForSkinPacks() {
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let drop = Self.dropFolderURL() ?? docs
        let inbox = docs.appendingPathComponent("Inbox", isDirectory: true)
        let imported = drop.appendingPathComponent(importedSubfolder, isDirectory: true)

        var candidates: [URL] = []
        // 认准"皮肤包"文件夹优先，兼容 Documents 根目录 + Inbox；不递归、跳过"已导入"子文件夹
        for dir in [drop, docs, inbox] {
            guard let items = try? fm.contentsOfDirectory(at: dir,
                    includingPropertiesForKeys: [.contentModificationDateKey],
                    options: [.skipsHiddenFiles]) else { continue }
            for item in items {
                if item.path == imported.path { continue }  // 跳过已导入归档
                let ext = item.pathExtension.lowercased()
                if ext == "zip" {
                    candidates.append(item)
                } else {
                    var isDir: ObjCBool = false
                    if fm.fileExists(atPath: item.path, isDirectory: &isDir), isDir.boolValue,
                       fm.fileExists(atPath: item.appendingPathComponent("skin.json").path) {
                        candidates.append(item)
                    }
                }
            }
        }
        guard !candidates.isEmpty else { return }

        // 取最新修改的一个包
        let newest = candidates.max { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da < db
        } ?? candidates[0]

        let name = newest.lastPathComponent
        Diagnostics.shared.write("skinpack: found \(name)")
        importSkinPackage(from: newest) { ok, msg in
            DispatchQueue.main.async {
                self.externalImportNotice = msg
                if ok {
                    // 移进"已导入"子文件夹：包从收件夹消失，下次不会重复套用；同名新包再放入仍会导入
                    try? fm.createDirectory(at: imported, withIntermediateDirectories: true)
                    let dest = imported.appendingPathComponent(name)
                    if fm.fileExists(atPath: dest.path) { try? fm.removeItem(at: dest) }
                    try? fm.moveItem(at: newest, to: dest)
                }
            }
        }
    }

    func clear() {
        skin = nil
        sourceURL = ""
        lastError = ""
        UserDefaults.standard.removeObject(forKey: urlKey)
        UserDefaults.standard.removeObject(forKey: archiveKey)
        SkinWallpaper.clearCache()
    }
}
