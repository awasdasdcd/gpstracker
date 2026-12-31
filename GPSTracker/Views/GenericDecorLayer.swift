//
//  GenericDecorLayer.swift
//  数据驱动通用装饰层（B 方案核心）
//
//  作用：把网页皮肤里的“装饰/动效”从写死的 Swift 分支，变成一份声明式 JSON 数据，
//       由本文件的通用渲染器解释执行。新皮肤只要在网页 MASK_SKINS 里带 decor 数据，
//       经 SkinJSParser 解析进 CustomSkin 后，链接导入即可渲染，无需再发版。
//
//  设计画布与网页根 SVG 一致：viewBox = "0 0 852 393"。
//  渲染：SwiftUI Canvas（iOS 15+）+ TimelineView 驱动数据驱动动画。
//
//  接入：
//   1) 本文件加入工程（Target 勾选）。
//   2) CustomSkin 增加 decorJSON: String? 字段（见实现指南）。
//   3) SkinJSParser 从 MASK_SKINS[key] 提取 decor:[...] 原始文本存入 decorJSON。
//   4) 在 AtmosphereLayer / SpeedometerView 的背景遮罩容器内挂载：
//        if let doc = skin.decorDoc { GenericDecorLayer(doc: doc) }
//      外层沿用现有左右遮罩 clip（对应网页 clip-path:url(#maskWin)）。
//
//  说明：本文件自包含（不依赖工程内 SafeColor / 其他类型），颜色用自带 Color(hex:)。
//       若工程已有 SafeColor.make，可把 Color(hex:) 内部替换为 SafeColor.make。
//

import SwiftUI
import UIKit

// MARK: - 数据模型（与网页 decor 数组一一对应，纯 Codable，解析器可直接 JSON 解码）

struct DecorDoc: Codable {
    let canvas: DecorCanvas?
    let elements: [DecorElement]
}

struct DecorCanvas: Codable {
    let w: Double?
    let h: Double?
}

struct DecorElement: Codable, Identifiable {
    var id: String {
        "\(t)_\(x ?? 0)_\(y ?? 0)_\(cx ?? 0)_\(cy ?? 0)_\(d?.hashValue ?? 0)_\(text?.hashValue ?? 0)"
    }
    let t: String                 // circle | ellipse | rect | line | path | text | image | group

    // 位置 / 尺寸
    let cx: Double?; let cy: Double?
    let rx: Double?; let ry: Double?
    let x: Double?; let y: Double?; let w: Double?; let h: Double?
    let x1: Double?; let y1: Double?; let x2: Double?; let y2: Double?
    let r: Double?

    // 形状 / 文本
    let d: String?                // SVG path 数据（M/L/H/V/C/Q/T/Z，支持相对命令）
    let text: String?
    let vertical: Bool?            // true = 竖排（逐字下行 spacing）
    let size: Double?
    let spacing: Double?            // 竖排字距（网页 16.5）
    let weight: Int?               // 400/500/600/700
    let anchor: String?            // middle（默认）| start
    let color: String?             // 文字颜色
    let font: String?              // 【v2.18.2】单个文字元素的字体名（覆盖皮肤全局 decorFont）
    let fill: String?
    let stroke: String?
    let sw: Double?               // 描边宽度
    let op: Double?               // 元素整体不透明度 0~1
    let cap: String?              // round | butt
    let join: String?             // round | miter

    // 印章（竖排诗末尾的朱砂印）
    let seal: DecorSeal?

    // 位图（可选；国风纯矢量用不到。src 为 Bundle 内图片名；远程 URL 需另接下载缓存）
    let src: String?
    let slice: Bool?

    // 动画
    let anim: DecorAnim?

    // group 子元素
    let children: [DecorElement]?
}

struct DecorSeal: Codable {
    let text: String
    let x: Double
    let y: Double
    let size: Double?
}

struct DecorAnim: Codable {
    // drift/translate：水平往返；float：垂直往返；swing：绕锚点旋转；
    // orbit：绕锚点椭圆运动；pulse/ripple：呼吸（透明度+缩放）；opacity：透明度呼吸
    let type: String
    let dur: Double?               // 周期秒（网页 SMIL dur，如 68）
    let amp: Double?               // 幅度（位移点 / 旋转度 / 轨道半径）
    let phase: Double?             // 相位（弧度）
    let values: [Double]?          // pulse/opacity 的 [min,max]
}

// MARK: - 颜色（支持 #RGB / #RRGGBB / #RRGGBBAA）

extension Color {
    init(hex: String, alpha fallbackAlpha: Double = 1) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var r: Double = 0, g: Double = 0, b: Double = 0, a: Double = fallbackAlpha
        if let v = UInt64(s, radix: 16) {
            switch s.count {
            case 3:
                r = Double((v >> 8) & 0xF) / 15.0
                g = Double((v >> 4) & 0xF) / 15.0
                b = Double(v & 0xF) / 15.0
            case 6:
                r = Double((v >> 16) & 0xFF) / 255.0
                g = Double((v >> 8) & 0xFF) / 255.0
                b = Double(v & 0xFF) / 255.0
            case 8:
                a = Double((v >> 24) & 0xFF) / 255.0
                r = Double((v >> 16) & 0xFF) / 255.0
                g = Double((v >> 8) & 0xFF) / 255.0
                b = Double(v & 0xFF) / 255.0
            default: break
            }
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

// MARK: - 轻量 SVG path 解析器（覆盖国风装饰用到的命令）

enum SVGPathParser {
    static func parse(_ d: String) -> Path {
        var path = Path()
        let chars = Array(d)
        var i = 0
        var cur = CGPoint.zero
        var start = CGPoint.zero
        var lastControl: CGPoint? = nil
        var lastCmd: Character? = nil

        func skipSep() {
            while i < chars.count, chars[i].isWhitespace || chars[i] == "," { i += 1 }
        }
        func readNum() -> Double? {
            skipSep()
            let startIdx = i
            while i < chars.count {
                let c = chars[i]
                if c.isNumber || c == "." || c == "-" || c == "+" || c == "e" || c == "E" {
                    i += 1
                } else { break }
            }
            if i == startIdx { return nil }
            return Double(String(chars[startIdx..<i]))
        }

        while i < chars.count {
            skipSep()
            if i >= chars.count { break }
            let c = chars[i]
            if c.isLetter {
                let cmd = c
                i += 1
                switch cmd {
                case "M", "m":
                    guard let x = readNum(), let y = readNum() else { break }
                    let p = cmd == "M" ? CGPoint(x: x, y: y) : CGPoint(x: cur.x + x, y: cur.y + y)
                    path.move(to: p); cur = p; start = p; lastControl = nil
                    while let x2 = readNum(), let y2 = readNum() {
                        let p2 = cmd == "M" ? CGPoint(x: x2, y: y2) : CGPoint(x: cur.x + x2, y: cur.y + y2)
                        path.addLine(to: p2); cur = p2
                    }
                case "L", "l":
                    while let x = readNum(), let y = readNum() {
                        let p = cmd == "L" ? CGPoint(x: x, y: y) : CGPoint(x: cur.x + x, y: cur.y + y)
                        path.addLine(to: p); cur = p; lastControl = nil
                    }
                case "H", "h":
                    while let x = readNum() {
                        let p = cmd == "H" ? CGPoint(x: x, y: cur.y) : CGPoint(x: cur.x + x, y: cur.y)
                        path.addLine(to: p); cur = p; lastControl = nil
                    }
                case "V", "v":
                    while let y = readNum() {
                        let p = cmd == "V" ? CGPoint(x: cur.x, y: y) : CGPoint(x: cur.x, y: cur.y + y)
                        path.addLine(to: p); cur = p; lastControl = nil
                    }
                case "C", "c":
                    while let x1 = readNum(), let y1 = readNum(),
                          let x2 = readNum(), let y2 = readNum(),
                          let x = readNum(), let y = readNum() {
                        let p1 = cmd == "C" ? CGPoint(x: x1, y: y1) : CGPoint(x: cur.x + x1, y: cur.y + y1)
                        let p2 = cmd == "C" ? CGPoint(x: x2, y: y2) : CGPoint(x: cur.x + x2, y: cur.y + y2)
                        let p  = cmd == "C" ? CGPoint(x: x, y: y)   : CGPoint(x: cur.x + x, y: cur.y + y)
                        path.addCurve(to: p, control1: p1, control2: p2)
                        cur = p; lastControl = p2
                    }
                case "Q", "q":
                    while let x1 = readNum(), let y1 = readNum(),
                          let x = readNum(), let y = readNum() {
                        let p1 = cmd == "Q" ? CGPoint(x: x1, y: y1) : CGPoint(x: cur.x + x1, y: cur.y + y1)
                        let p  = cmd == "Q" ? CGPoint(x: x, y: y)   : CGPoint(x: cur.x + x, y: cur.y + y)
                        path.addQuadCurve(to: p, control: p1)
                        cur = p; lastControl = p1
                    }
                case "T", "t":
                    while let x = readNum(), let y = readNum() {
                        let p = cmd == "T" ? CGPoint(x: x, y: y) : CGPoint(x: cur.x + x, y: cur.y + y)
                        let ctrl: CGPoint
                        if let lc = lastControl,
                           lastCmd == "Q" || lastCmd == "q" || lastCmd == "T" || lastCmd == "t" {
                            ctrl = CGPoint(x: 2 * cur.x - lc.x, y: 2 * cur.y - lc.y)
                        } else {
                            ctrl = cur
                        }
                        path.addQuadCurve(to: p, control: ctrl)
                        cur = p; lastControl = ctrl
                    }
                case "Z", "z":
                    path.closeSubpath(); cur = start; lastControl = nil
                default:
                    // 未知命令：跳过其参数直到下一个字母
                    while i < chars.count, !chars[i].isLetter { i += 1 }
                }
                lastCmd = cmd
            } else {
                i += 1 // 隐式重复命令时跳过杂散字符
            }
        }
        return path
    }
}

// MARK: - 动画计算（时间 t 秒 → 位移/旋转/缩放/透明度）

private struct AnimState {
    var translate: CGSize = .zero
    var rotation: Double = 0
    var scale: Double = 1
    var opacity: Double = 1
}

private func animState(_ a: DecorAnim?, t: Double) -> AnimState {
    guard let a = a, let dur = a.dur, dur > 0 else { return AnimState() }
    let phase = a.phase ?? 0
    let k = 2 * Double.pi * (t / dur) + phase
    let amp = a.amp ?? 1
    var s = AnimState()
    // 【v2.14.1】动效优化：给飘动类加入轻微二次谐波，避免机械的正弦往返，
    // 雪花/歌词/薄雾的运动更接近自然的忽快忽慢。
    let wobble = 1.0 + 0.12 * sin(2 * k + 0.7)
    switch a.type {
    case "drift", "translate":
        s.translate.width = sin(k) * amp * wobble
    case "float":
        s.translate.height = sin(k) * amp * wobble
    case "swing":
        s.rotation = sin(k) * amp * wobble
    case "orbit":
        s.translate.width = cos(k) * amp
        s.translate.height = sin(k) * amp * (0.4 + 0.06 * sin(2 * k))
    case "pulse", "ripple":
        let v = (sin(k) + 1) / 2
        let lo = a.values?.first ?? 0.4
        let hi = a.values?.last ?? 1.0
        s.opacity = lo + v * (hi - lo)
        s.scale = 1 + v * 0.06
    case "opacity":
        s.opacity = 0.5 + 0.5 * sin(k)
    default:
        break
    }
    return s
}

// MARK: - 通用装饰层视图

struct GenericDecorLayer: View {
    let doc: DecorDoc
    var designSize: CGSize = CGSize(width: 852, height: 393)
    var fontName: String = "Noto Serif SC"   // 若未打包该字体，自动回退系统宋体
    /// 【v2.13.2】导航水印态：导航开始后装饰层（书法大字/悬浮歌词）整体淡成水印，
    /// 让箭头、方位尺、车速、乐盘保持清晰；导航结束自动恢复。只作用于本装饰层，
    /// 不影响任何导航 HUD / 双盘元素。
    var dimmed: Bool = false

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / designSize.width,
                            geo.size.height / designSize.height)
            TimelineView(.animation(minimumInterval: AppSettings.effectFrameInterval, paused: false)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    // 等比缩放并居中（对应网页 preserveAspectRatio="xMidYMid meet"）
                    ctx.translateBy(x: (size.width - designSize.width * scale) / 2,
                                     y: (size.height - designSize.height * scale) / 2)
                    ctx.scaleBy(x: scale, y: scale)
                    // 【v2.13.2】导航水印态：整层降到水印透明度（0.16），
                    // 书法大字与歌词退为氛围底纹，不遮挡导航箭头/车位/车道/车速。
                    // 用 parentOpacity 传入（drawElement 内部会重设 ctx.opacity，
                    // 且 group 递归会继续传递 parentOpacity），确保整层统一淡化。
                    let layerOpacity: Double = dimmed ? 0.16 : 1.0
                    // 【v2.14.1】地图不出现中央大字：所有皮肤(内置+导入)统一在渲染层过滤掉
                    // 压在地图中央的书法大字/焦点图及其底晕、配套印章；两侧竖排诗、悬浮歌词、
                    // 远山雪景等一律保留。几何规则见 isCenterTitle。
                    for el in doc.elements where !Self.isCenterTitle(el) {
                        drawElement(el, ctx: &ctx, t: t, parentOpacity: layerOpacity)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.35), value: dimmed)
    }

    // MARK: 位图加载（[v2.13.2] 多路径回退，兼容 bundle 根目录 / SkinWallpapers 子目录 / 沙盒注入）
    /// 图片可能带扩展名（ip_hulve_title.png）或不带；依次尝试：
    /// Asset Catalog / bundle 根 / SkinWallpapers 子目录 / 沙盒皮肤包目录。
    private static let imageCache = NSCache<NSString, UIImage>()
    private static func loadImage(_ src: String) -> UIImage? {
        let key = src as NSString
        if let cached = imageCache.object(forKey: key) { return cached }
        let base = (src as NSString).deletingPathExtension
        let ext = (src as NSString).pathExtension
        var img: UIImage? = UIImage(named: src) ?? UIImage(named: base)
        if img == nil {
            let sub = "SkinWallpapers/" + base
            let names = [base, base, base, sub, sub, sub]
            let exts: [String?] = [ext.isEmpty ? nil : ext, "png", "jpg",
                                   ext.isEmpty ? nil : ext, "png", "jpg"]
            for i in 0..<names.count {
                if let url = Bundle.main.url(forResource: names[i], withExtension: exts[i]),
                   let got = UIImage(contentsOfFile: url.path) { img = got; break }
            }
        }
        if let got = img { imageCache.setObject(got, forKey: key) }
        return img
    }

    // MARK: - 【v2.14.1】中央大字过滤（地图不出现文字，所有皮肤通用）
    /// 判定是否为"压在地图中央的焦点大字/标题图及其配套底晕、印章"，是则整元素跳过绘制。
    /// 只命中中央上部(x≈中心±110, y≈40~180)的大字号 text / 大尺寸 image / 大底晕 ellipse /
    /// 中央印章；两侧竖排诗(x≈40/812)、悬浮歌词(y≈254~376)、远山雪景一律不命中。
    /// 放在渲染层而非数据层：内置皮肤和以后导入的皮肤(含 decorJSON)都自动生效。
    private static let designCX: Double = 426.0
    private static func isCenterTitle(_ el: DecorElement) -> Bool {
        let x = el.x ?? el.cx ?? -999
        let y = el.y ?? el.cy ?? -999
        switch el.t {
        case "text":
            // 中央大字号（如 size>=34 的书法大字）；普通歌词/竖排诗 size 多在 11~19
            return abs(x - designCX) <= 110 && y >= 40 && y <= 180 && (el.size ?? 0) >= 34
        case "image":
            // 中央焦点书法图（如 hulve 的 ip_hulve_title，w≈300）
            let ix = el.cx ?? x
            return abs(ix - designCX) <= 110 && (el.cy ?? y) >= 40 && (el.cy ?? y) <= 180 && (el.w ?? 0) >= 200
        case "ellipse":
            // 大字底晕：中央上部的大椭圆（rx>=130 且 ry>=35）
            return abs((el.cx ?? -999) - designCX) <= 110 && (el.cy ?? -999) >= 40
                   && (el.cy ?? -999) <= 180 && (el.rx ?? 0) >= 130 && (el.ry ?? 0) >= 35
        case "seal":
            // 中央印章（x≈500~650, y≈100~175）；竖排诗自带的嵌套 seal 在 text 子元素里，不进本顶层循环
            let sx = el.seal?.x ?? x
            let sy = el.seal?.y ?? y
            return sx >= 500 && sx <= 650 && sy >= 100 && sy <= 175
        default:
            return false
        }
    }

    // MARK: 单元素绘制（含动画变换）

    // 坐标预变换：本机 Xcode 的 GraphicsContext 无 saveState/restoreState/withSaveScope，
    // 故把动画变换烘焙进 CGAffineTransform，用 Path.applying / CGPoint.applying 变换坐标；
    // opacity 手动设置、绘制后恢复 1。完全不依赖图形状态栈，兼容所有 iOS 15+。
    private func drawElement(_ el: DecorElement, ctx: inout GraphicsContext, t: Double,
                             parentTF: CGAffineTransform = .identity,
                             parentOpacity: Double = 1) {
        let anchor = CGPoint(x: el.cx ?? el.x ?? 0, y: el.cy ?? el.y ?? 0)
        let st = animState(el.anim, t: t)

        // 绕锚点旋转/缩放 + 位移，烘焙成变换矩阵；叠加父级（group）变换
        var tf = CGAffineTransform.identity
        tf = tf.translatedBy(x: anchor.x + st.translate.width,
                             y: anchor.y + st.translate.height)
        if st.rotation != 0 { tf = tf.rotated(by: st.rotation * .pi / 180.0) }
        if st.scale != 1 { tf = tf.scaledBy(x: st.scale, y: st.scale) }
        tf = tf.translatedBy(x: -anchor.x, y: -anchor.y)
        let finalTF = parentTF.concatenating(tf)

        let opacity = parentOpacity * (el.op ?? 1) * st.opacity
        ctx.opacity = opacity
        defer { ctx.opacity = 1 }

        switch el.t {
        case "circle":
            let r = el.r ?? 0
            let rect = CGRect(x: (el.cx ?? 0) - r, y: (el.cy ?? 0) - r, width: 2 * r, height: 2 * r)
            paintShape(Path(ellipseIn: rect).applying(finalTF), el: el, ctx: &ctx)

        case "ellipse":
            let rx = el.rx ?? 0, ry = el.ry ?? 0
            let rect = CGRect(x: (el.cx ?? 0) - rx, y: (el.cy ?? 0) - ry, width: 2 * rx, height: 2 * ry)
            paintShape(Path(ellipseIn: rect).applying(finalTF), el: el, ctx: &ctx)

        case "rect":
            let rect = CGRect(x: el.x ?? 0, y: el.y ?? 0, width: el.w ?? 0, height: el.h ?? 0)
            paintShape(Path(roundedRect: rect, cornerRadius: el.r ?? 0).applying(finalTF), el: el, ctx: &ctx)

        case "line":
            var p = Path()
            p.move(to: CGPoint(x: el.x1 ?? 0, y: el.y1 ?? 0))
            p.addLine(to: CGPoint(x: el.x2 ?? 0, y: el.y2 ?? 0))
            if let stroke = el.stroke {
                ctx.stroke(p.applying(finalTF), with: .color(Color(hex: stroke)), lineWidth: el.sw ?? 1)
            }

        case "path":
            if let d = el.d {
                paintShape(SVGPathParser.parse(d).applying(finalTF), el: el, ctx: &ctx)
            }

        case "text":
            drawText(el, ctx: &ctx, tf: finalTF)

        case "seal":
            // 【v2.11.6】独立朱砂印章元素（竖排诗末尾），也可单独出现在 decor 里
            if let seal = el.seal {
                drawSeal(seal, ctx: &ctx, tf: finalTF)
            } else if let text = el.text {
                drawSeal(DecorSeal(text: text, x: el.x ?? 0, y: el.y ?? 0, size: el.size),
                         ctx: &ctx, tf: finalTF)
            }

        case "image":
            if let src = el.src, let img = Self.loadImage(src) {
                let iw = el.w ?? designSize.width
                let ih = el.h ?? designSize.height
                // 【v2.13.2】居中锚点：给了 cx/cy 就以它为中心定位（书法主字用）；
                // 否则沿用 x/y 左上角。图片按比例缩放时以 w/h 为准（调用方按原图宽高比传入）。
                let ox: Double = el.cx != nil ? (el.cx ?? 0) - iw / 2 : (el.x ?? 0)
                let oy: Double = el.cy != nil ? (el.cy ?? 0) - ih / 2 : (el.y ?? 0)
                let rect = CGRect(x: ox, y: oy, width: iw, height: ih)
                ctx.draw(Image(uiImage: img), in: rect.applying(finalTF))
            }

        case "group":
            if let children = el.children {
                for child in children {
                    drawElement(child, ctx: &ctx, t: t, parentTF: finalTF, parentOpacity: opacity)
                }
            }

        default:
            break
        }
    }

    // 统一处理 fill + stroke
    private func paintShape(_ p: Path, el: DecorElement, ctx: inout GraphicsContext) {
        if let fill = el.fill, fill != "none" {
            ctx.fill(p, with: .color(Color(hex: fill)))
        }
        if let stroke = el.stroke, stroke != "none" {
            // GraphicsContext.stroke 只支持 lineWidth，不支持 lineCap/lineJoin。
            ctx.stroke(p, with: .color(Color(hex: stroke)), lineWidth: el.sw ?? 1)
        }
    }

    // 文字（支持竖排逐字 + 描边 + 印章）
    private func drawText(_ el: DecorElement, ctx: inout GraphicsContext, tf: CGAffineTransform) {
        guard let str = el.text else { return }
        let size = el.size ?? 13.5
        let weight = fontWeight(el.weight)
        let col = Color(hex: el.color ?? "#ffffff")
        // 【v2.18.2】元素可用 "font" 覆盖皮肤全局字体；名不可用时仍回退全局字体名
        let requested = el.font ?? fontName
        let effective = SkinFontManager.isFontAvailable(requested) ? requested : fontName
        let font = Font.custom(effective, size: size).weight(weight)
        let strokeW = el.sw ?? 0
        let strokeCol = el.stroke

        if el.vertical == true {
            let chars = Array(str)
            let sp = el.spacing ?? 16.5
            let cx = el.x ?? 0
            let y0 = el.y ?? 0
            for (i, ch) in chars.enumerated() {
                let p = CGPoint(x: cx, y: y0 + Double(i) * sp).applying(tf)
                drawGlyph(String(ch), at: p, font: font, fill: col,
                          stroke: strokeCol, strokeW: strokeW, anchor: .center, ctx: &ctx)
            }
            if let seal = el.seal { drawSeal(seal, ctx: &ctx, tf: tf) }
        } else {
            let anchor: UnitPoint = (el.anchor == "start") ? .leading : .center
            let p = CGPoint(x: el.x ?? 0, y: el.y ?? 0).applying(tf)
            drawGlyph(str, at: p, font: font, fill: col,
                      stroke: strokeCol, strokeW: strokeW, anchor: anchor, ctx: &ctx)
        }
    }

    // 模拟 SVG paint-order:stroke：先沿 8 方向画描边色副本，再画主色文字
    private func drawGlyph(_ s: String, at p: CGPoint, font: Font, fill: Color,
                           stroke: String?, strokeW: Double, anchor: UnitPoint,
                           ctx: inout GraphicsContext) {
        if let stroke = stroke, strokeW > 0 {
            let sc = Color(hex: stroke)
            let off = strokeW * 0.45
            let dirs: [(Double, Double)] = [
                (1, 0), (-1, 0), (0, 1), (0, -1),
                (0.707, 0.707), (-0.707, 0.707), (0.707, -0.707), (-0.707, -0.707)
            ]
            for (dx, dy) in dirs {
                ctx.draw(Text(s).font(font).foregroundColor(sc),
                         at: CGPoint(x: p.x + dx * off, y: p.y + dy * off), anchor: anchor)
            }
        }
        ctx.draw(Text(s).font(font).foregroundColor(fill), at: p, anchor: anchor)
    }

    private func drawSeal(_ s: DecorSeal, ctx: inout GraphicsContext, tf: CGAffineTransform) {
        let rect = CGRect(x: s.x - 6.5, y: s.y, width: 13, height: 13).applying(tf)
        let p = Path(roundedRect: rect, cornerRadius: 2)
        ctx.fill(p, with: .color(Color(hex: "#b23a2e")))
        ctx.stroke(p, with: .color(Color(hex: "#e8c874")), lineWidth: 0.7)
        let f = Font.custom(fontName, size: s.size ?? 9.5).weight(.bold)
        ctx.draw(Text(s.text).font(f).foregroundColor(Color(hex: "#f6e6d8")),
                 at: CGPoint(x: s.x, y: s.y + 6.5).applying(tf), anchor: .center)
    }

    private func fontWeight(_ w: Int?) -> Font.Weight {
        switch w ?? 400 {
        case 700...: return .bold
        case 600..<700: return .semibold
        case 500..<600: return .medium
        default: return .regular
        }
    }
}

// MARK: - 便捷解码（CustomSkin.decorJSON 字符串 → DecorDoc）

extension DecorDoc {
    static func decode(from json: String?) -> DecorDoc? {
        guard let json = json, let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(DecorDoc.self, from: data)
    }
}
