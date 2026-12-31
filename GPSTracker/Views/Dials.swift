import SwiftUI
import UIKit

/// 表盘几何：全部数值由原版截图反算，并经在线调试器（tuner）定稿。
/// 所有比例都以 **盘面半径 R** 为单位。
enum DialG {
    static let tickStart: Double = 45.5       // 0 刻度角
    static let tickSweep: Double = 269.0      // 量程扫角（0→180）
    static let tickCount = 10
    static let tickR: CGFloat = 0.990         // 刻度点半径
    static let tickDotW: CGFloat = 0.018      // 刻度点直径

    static let numR: CGFloat = 0.888
    static let numSize: CGFloat = 0.107

    static let bigDy: CGFloat = -0.050
    static let bigSize: CGFloat = 0.585
    static let unitDy: CGFloat = 0.330
    static let unitSize: CGFloat = 0.100
    static let altDy: CGFloat = 0.520
    static let altSize: CGFloat = 0.095

    static let needleIn: CGFloat = 0.300     // 指针起点更靠近圆心，成为一根完整的针（原先 0.540 是悬空短线）
    static let needleOut: CGFloat = 1.065
    static let needleW: CGFloat = 0.012

    static let bezelR: CGFloat = 1.094
    static let bezelW: CGFloat = 0.085
    static let rimR: CGFloat = 1.012
    static let rimW: CGFloat = 0.009
    static let rimOpacity: Double = 0.18

    static let batArcR: CGFloat = 1.094
    static let batArcW: CGFloat = 0.085
    static let batStart: Double = 137.0       // 电量弧起点（从正下方逆时针）

    static let batIconDx: CGFloat = -0.723
    static let batIconDy: CGFloat = -0.044
    static let batRingR: CGFloat = 0.080
    static let batPctSize: CGFloat = 0.115

    static let dotR: CGFloat = 0.982
    static let dotN = 12
    static let dotW: CGFloat = 0.020
    static let dotStart: Double = 15.0

    static let cardW: CGFloat = 0.647
    static let cardH: CGFloat = 0.735
    static let cardCorner: CGFloat = 0.076
}

private let D2R = Double.pi / 180.0

private func polar(_ center: CGPoint, _ radius: CGFloat, _ deg: Double) -> CGPoint {
    CGPoint(x: center.x + radius * CGFloat(cos(deg * D2R)),
            y: center.y + radius * CGFloat(sin(deg * D2R)))
}

/// 任意圆弧（SwiftUI 是翻转坐标系：clockwise 参数语义与屏幕上看到的相反）
struct RingArc: Shape {
    var startDeg: Double
    var endDeg: Double
    var radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard abs(endDeg - startDeg) > 0.01 else { return p }
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY),
                 radius: radius,
                 startAngle: .degrees(startDeg),
                 endAngle: .degrees(endDeg),
                 clockwise: endDeg < startDeg)
        return p
    }
}

/// 刻度点
private struct TickDots: View {
    var radius: CGFloat
    var count: Int
    var color: Color = Color.white.opacity(0.80)

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { i in
                let deg = DialG.tickStart + DialG.tickSweep * Double(i) / Double(max(1, count - 1))
                Circle()
                    .fill(color)
                    .frame(width: max(1.4, radius * DialG.tickDotW * 2),
                           height: max(1.4, radius * DialG.tickDotW * 2))
                    .offset(x: radius * DialG.tickR * CGFloat(cos(deg * D2R)),
                            y: radius * DialG.tickR * CGFloat(sin(deg * D2R)))
            }
        }
    }
}

/// 表盘底座：盘面 + 亮边 + 外圈（外圈带一圈投影，边缘融进地图）
struct DialBackdrop: View {
    var size: CGFloat          // 盘面直径
    var palette: SkinPalette = DialSkin.classic.palette
    var face: Color = .black
    /// 【v2.9.0】浅底皮肤（白地青花）覆盖盘面底色为浅色，避免深字画在黑盘上看不清；nil=用 face
    var faceOverride: Color? = nil
    /// AI 绘制的盘面纹理资源名；非空且资源存在时替代纯色盘面
    var faceImage: String? = nil
    /// 【v2.16.2】玩家自定义盘面图槽位（dial_speed / dial_music），优先于 faceImage。
    /// nil=不走自定义（罗盘等辅助盘）；传入则从沙盒/Bundle 读取玩家放进 ZIP 的盘面图。
    var faceSlot: DialFaceImage.Slot? = nil
    /// 盘面外形：nil=自动跟随当前皮肤（v2.0.5 形状加载）。显式传入可覆盖。
    var shape: SkinShape? = nil
    /// v2.1.2：边框辉光增强（来自换肤台 BEZEL_STYLES.glow/glass）
    var glowBoost: Bool = false
    /// 【v2.11.10】盘面透明档位：原样/半透/全透/磨砂透
    var transparency: DialTransparency = .solid

    private var r: CGFloat { size / 2 }
    /// 浅底皮肤时用覆盖色，否则用传入的 face
    private var effectiveFace: Color { faceOverride ?? face }
    private var bezelGlowRadius: CGFloat { glowBoost ? r * 0.40 : r * 0.18 }
    private var bezelGlowOpacity: Double { glowBoost ? 1.0 : 0.9 }
    /// 当前生效形状：优先显式指定，否则读当前皮肤（内置/网址）
    private var effectiveShape: SkinShape { shape ?? AppSettings.shared.currentShape }
    /// squircle 圆角矩形的圆角（iOS 15 用旧初始化器，无 .continuous）
    private var corner: CGFloat { r * 0.46 }

    var body: some View {
        ZStack {
            faceLayer
                .shadow(color: palette.bezelGlow.opacity(0.95), radius: r * 0.24)

            if effectiveShape == .squircle {
                RoundedRectangle(cornerRadius: corner * DialG.rimR)
                    .stroke(palette.rim, lineWidth: max(0.6, r * DialG.rimW))
                    .frame(width: size * DialG.rimR, height: size * DialG.rimR)

                RoundedRectangle(cornerRadius: corner * DialG.bezelR)
                    .stroke(palette.bezel, lineWidth: r * DialG.bezelW)
                    .frame(width: size * DialG.bezelR, height: size * DialG.bezelR)
                    .shadow(color: palette.bezelGlow.opacity(bezelGlowOpacity), radius: bezelGlowRadius)
            } else {
                Circle()
                    .stroke(palette.rim, lineWidth: max(0.6, r * DialG.rimW))
                    .frame(width: size * DialG.rimR, height: size * DialG.rimR)

                Circle()
                    .stroke(palette.bezel, lineWidth: r * DialG.bezelW)
                    .frame(width: size * DialG.bezelR, height: size * DialG.bezelR)
                    .shadow(color: palette.bezelGlow.opacity(bezelGlowOpacity), radius: bezelGlowRadius)
            }
        }
    }

    /// 盘面内容：按形状拆成两个完整分支，避开 iOS16 的 AnyShape
    @ViewBuilder
    private var faceLayer: some View {
        if effectiveShape == .squircle {
            squareFace
        } else {
            roundFace
        }
    }

    /// 【v2.16.2】自定义盘面图：玩家放进 ZIP 的 dial_speed/dial_music 优先于内置 faceImage。
    private var customFace: UIImage? {
        guard let slot = faceSlot else { return nil }
        return DialFaceImage.image(for: slot)
    }

    @ViewBuilder
    private var roundFace: some View {
        if let ui = customFace {
            Image(uiImage: ui).resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
                .overlay(Circle().fill(Color.black.opacity(0.30)))
                .overlay(RadialGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.10)],
                                        center: .center, startRadius: 0, endRadius: size * 0.40)
                    .clipShape(Circle()))
                // 【v2.11.10】纹理盘面透明：半/全透降整体不透明度，磨砂档叠毛玻璃
                .opacity(transparency == .clear ? 0 : (transparency == .semi ? 0.5 : 1))
                .overlay { frostedOverlay(Circle()) }
        } else if let name = faceImage, UIImage(named: name) != nil {
            Image(name).resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(Circle())
                .overlay(Circle().fill(Color.black.opacity(0.30)))
                .overlay(RadialGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.10)],
                                        center: .center, startRadius: 0, endRadius: size * 0.40)
                    .clipShape(Circle()))
                .opacity(transparency == .clear ? 0 : (transparency == .semi ? 0.5 : 1))
                .overlay { frostedOverlay(Circle()) }
        } else {
            // 【v2.11.10】盘面底色按档位渲染：原样/半透/全透/磨砂
            faceFill(Circle())
        }
    }

    @ViewBuilder
    private var squareFace: some View {
        let sq = RoundedRectangle(cornerRadius: corner)
        if let ui = customFace {
            Image(uiImage: ui).resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(sq)
                .overlay(sq.fill(Color.black.opacity(0.30)))
                .overlay(RadialGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.10)],
                                        center: .center, startRadius: 0, endRadius: size * 0.40)
                    .clipShape(sq))
                .opacity(transparency == .clear ? 0 : (transparency == .semi ? 0.5 : 1))
                .overlay { frostedOverlay(sq) }
        } else if let name = faceImage, UIImage(named: name) != nil {
            Image(name).resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(sq)
                .overlay(sq.fill(Color.black.opacity(0.30)))
                .overlay(RadialGradient(colors: [Color.black.opacity(0.55), Color.black.opacity(0.10)],
                                        center: .center, startRadius: 0, endRadius: size * 0.40)
                    .clipShape(sq))
                .opacity(transparency == .clear ? 0 : (transparency == .semi ? 0.5 : 1))
                .overlay { frostedOverlay(sq) }
        } else {
            faceFill(sq)
        }
    }

    /// 【v2.11.10】盘面底色按透明档位填充。
    /// 全透只留极淡描边底（0），半透 0.5，磨砂保留 0.12 底色再叠毛玻璃。
    @ViewBuilder
    private func faceFill<S: Shape>(_ shape: S) -> some View {
        switch transparency {
        case .frosted:
            ZStack {
                shape.fill(effectiveFace.opacity(0.12))
                shape.fill(.ultraThinMaterial)
                shape.fill(effectiveFace.opacity(0.12))
            }
            .frame(width: size, height: size)
        case .clear:
            shape.fill(Color.clear).frame(width: size, height: size)
        case .semi:
            shape.fill(effectiveFace.opacity(0.5)).frame(width: size, height: size)
        case .solid:
            shape.fill(effectiveFace).frame(width: size, height: size)
        }
    }

    /// 磨砂覆盖层：仅 frosted 档显示，叠在纹理盘面上产生毛玻璃效果
    @ViewBuilder
    private func frostedOverlay<S: Shape>(_ shape: S) -> some View {
        if transparency == .frosted {
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(effectiveFace.opacity(0.10)))
                .frame(width: size, height: size)
        }
    }
}

// MARK: - 左盘：车速

struct SpeedDialView: View {

    var speed: Double            // 显示单位下的读数
    var maxScale: Double
    var unit: String
    var altitude: Double
    var hasFix: Bool
    var size: CGFloat            // 盘面直径
    var palette: SkinPalette
    /// 【v2.9.0】浅底皮肤（白地青花）时把盘面转浅底深字
    var lightFace: Bool = false
    var skin: DialSkin = .classic
    var style: DialStyle = .classic
    /// v2.1.2：指针样式 / 特效 / 边框辉光（来自换肤台 NEEDLE_STYLES / NEEDLE_FX / BEZEL_STYLES）
    var needleStyle: NeedleStyle = .standard
    var needleFx: NeedleFx = .off
    var bezelGlowBoost: Bool = false
    /// v2.1.5：律动感（off/soft/beat），来自换肤台 RHYTHM_STYLES
    var rhythm: String = "off"
    /// 【v2.2.6】盘外缘环绕光环特效（xusong/dunhuang），来自换肤台 fx/motion
    var haloStyle: String = ""
    /// 当前道路名，供"仪表内车道级"显示
    var roadName: String = ""
    // 【v2.1.7】表盘内嵌导航引导 + 随方向旋转
    var naviEnabled: Bool = false
    var naviTurnType: Int = 0
    var naviTurnDistance: Int = 0
    var naviRemainText: String = ""
    /// 表盘随手机方向旋转的角度（度）；0 表示不旋转
    var headingRotation: Double = 0
    /// 【v2.11.10】盘面透明档位
    var transparency: DialTransparency = .solid
    /// 【v2.18.63】生效限速（已换算为当前显示单位）；nil=当前无有效限速
    var speedLimit: Double? = nil
    /// 【v2.18.63】是否超速（复用 CruiseService 的 +5 容差判定）
    var overSpeed: Bool = false
    /// 【v2.18.63】信息优先驾驶模式：放大中心数字，压缩装饰占比
    var bigNumberBoost: Bool = false
    /// 【v2.18.63】盘外缘光环是否渲染（导航融合 / 驾驶聚焦时关闭）
    var haloEnabled: Bool = true

    private var r: CGFloat { size / 2 }

    private var labels: [Double] {
        let count = DialG.tickCount
        return (0..<count).map { maxScale * Double($0) / Double(count - 1) }
    }

    /// 归零死区：极低速（含 GPS 微抖）直接当 0，保证指针精确停在 0 刻度、不漂移。
    /// 刻度布局与量程不变，只收紧指针的静止判定。
    private var displaySpeed: Double { speed < 2.0 ? 0 : speed }

    private var fraction: Double {
        max(0, min(1, displaySpeed / max(1, maxScale)))
    }

    var body: some View {
        Group {
            switch style {
            case .classic:
                classicDial
            case .radar:
                RadarDial(speed: displaySpeed, maxScale: maxScale, unit: unit,
                          roadName: roadName, size: size, palette: palette, skin: skin)
            case .hud:
                HUDDial(speed: displaySpeed, maxScale: maxScale, unit: unit,
                        roadName: roadName, size: size, palette: palette, skin: skin)
            case .ring:
                RingDial(speed: displaySpeed, maxScale: maxScale, unit: unit,
                         roadName: roadName, size: size, palette: palette, skin: skin)
            case .arc:
                ArcDial(speed: displaySpeed, maxScale: maxScale, unit: unit,
                        roadName: roadName, size: size, palette: palette, skin: skin)
            case .wave:
                WaveDial(speed: displaySpeed, maxScale: maxScale, unit: unit,
                         roadName: roadName, size: size, palette: palette, skin: skin)
            case .polar:
                PolarDial(speed: displaySpeed, maxScale: maxScale, unit: unit,
                          roadName: roadName, size: size, palette: palette, skin: skin)
            case .seg:
                SegDial(speed: displaySpeed, maxScale: maxScale, unit: unit,
                        roadName: roadName, size: size, palette: palette, skin: skin)
            case .dual:
                DualDial(speed: displaySpeed, maxScale: maxScale, unit: unit,
                         roadName: roadName, size: size, palette: palette, skin: skin)
            }
        }
        .frame(width: size, height: size)
        // 【v2.1.7】表盘随手机方向旋转（整体旋转，含数字，符合"跟随方向"预期）
        .rotationEffect(.degrees(headingRotation))
        // v2.1.5：律动感动画
        .modifier(RhythmEffect(rhythm: rhythm))
        // 【v2.1.7】表盘内嵌导航引导（叠加在旋转层之上，始终正向可读）
        .overlay(alignment: .top) {
            if naviEnabled {
                NaviInDial(turnType: naviTurnType,
                           turnDistance: naviTurnDistance,
                           roadName: roadName,
                           remainText: naviRemainText,
                           accent: palette.accent,
                           radius: size / 2)
                    .padding(.top, -size * 0.06)
            }
        }
        // 【v2.2.6】盘外缘环绕光环：通用，所有皮肤都有基础环绕；fx 皮肤用专属配色/密度。
        // 不按皮肤名硬编码 —— 新皮肤只要带 fx/motion 就自动套专属特效。
        .overlay {
            if haloEnabled {
                DialHaloRing(radius: size / 2,
                             accent: palette.bezelGlow,
                             style: haloStyle,
                             animating: true)
            }
        }
        // 【v2.18.63】限速环 + 超速描红：高德车机巡航「车速结合限速绿红配色」思路
        .overlay { limitRingOverlay }
    }

    /// 【v2.18.63】盘外缘细限速弧 + 端点标记 + 限速角标；超速时整盘描红。
    /// 借用仪表既有角度体系，不侵入 9 种盘面样式内部。
    @ViewBuilder
    private var limitRingOverlay: some View {
        if let limit = speedLimit, limit > 0, limit <= maxScale * 1.05 {
            let frac = max(0, min(1, limit / max(1, maxScale)))
            let limitDeg = DialG.tickStart + DialG.tickSweep * frac
            let markColor = overSpeed ? Theme.red : Color(red: 0.22, green: 0.86, blue: 0.62)
            ZStack {
                RingArc(startDeg: DialG.tickStart,
                        endDeg: limitDeg,
                        radius: r * 0.968)
                    .stroke(markColor.opacity(overSpeed ? 0.95 : 0.72),
                            style: StrokeStyle(lineWidth: max(2, r * 0.022), lineCap: .round))
                Circle()
                    .fill(markColor)
                    .frame(width: max(4, r * 0.048), height: max(4, r * 0.048))
                    .position(polar(CGPoint(x: r, y: r), r * 0.968, limitDeg))
                if overSpeed {
                    Circle()
                        .stroke(Theme.red.opacity(0.85), lineWidth: max(2, r * 0.026))
                        .frame(width: size * 1.03, height: size * 1.03)
                }
                Text("限 \(Int(limit.rounded()))")
                    .font(.system(size: max(8, r * 0.115), weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .padding(.horizontal, max(5, r * 0.075))
                    .padding(.vertical, max(2, r * 0.025))
                    .background(Capsule().fill(markColor.opacity(0.92)))
                    .position(x: r, y: r * 0.075)
            }
            .allowsHitTesting(false)
        }
    }

    private var classicDial: some View {
        ZStack {
            DialBackdrop(size: size, palette: palette, face: skin.faceColor,
                         faceOverride: lightFace ? palette.bezel : nil,
                         faceImage: skin.faceImage, faceSlot: .speed, glowBoost: bezelGlowBoost,
                         transparency: transparency)

            // 皮肤主题弧：随速度填充，让每套皮肤在速度盘上一眼可辨
            if fraction > 0.001 {
                RingArc(startDeg: DialG.tickStart,
                        endDeg: DialG.tickStart + DialG.tickSweep * fraction,
                        radius: r * 0.925)
                    .stroke((overSpeed ? Theme.red : palette.accent).opacity(0.85),
                            style: StrokeStyle(lineWidth: max(2, r * 0.028), lineCap: .round))
                    .shadow(color: (overSpeed ? Theme.red : palette.accent).opacity(0.6), radius: r * 0.05)
            }

            TickDots(radius: r, count: DialG.tickCount, color: palette.tick)

            // 刻度数字（原版不随盘旋转）
            ForEach(0..<DialG.tickCount, id: \.self) { i in
                let deg = DialG.tickStart + DialG.tickSweep * Double(i) / Double(DialG.tickCount - 1)
                Text(String(format: "%.0f", labels[i]))
                    .font(.system(size: max(8, r * DialG.numSize), weight: .medium))
                    .foregroundColor(palette.tick)
                    .position(polar(CGPoint(x: r, y: r), r * DialG.numR, deg))
            }

            // 中心大数字（信息优先驾驶模式放大；超速转红）
            Text(String(format: "%.0f", displaySpeed))
                .font(.system(size: max(18, r * (bigNumberBoost ? 0.66 : DialG.bigSize)), weight: .bold))
                .monospacedDigit()
                .foregroundColor(overSpeed ? Theme.red : palette.bigNum)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .position(x: r, y: r + r * (bigNumberBoost ? -0.075 : DialG.bigDy))

            Text(unit)
                .font(.system(size: max(7, r * DialG.unitSize)))
                .foregroundColor(palette.unit)
                .position(x: r, y: r + r * 0.285)

            // 仪表内车道级：车道参考 + 道路名
            laneGuide
                .position(x: r, y: r + r * 0.445)

            HStack(spacing: r * 0.02) {
                Image(systemName: "triangle.fill")
                    .font(.system(size: max(6, r * DialG.altSize * 0.72)))
                Text(String(format: "%.1fm", altitude))
                    .font(.system(size: max(7, r * DialG.altSize)))
            }
            .foregroundColor(palette.unit.opacity(0.72))
            .position(x: r, y: r + r * 0.625)

            // 细指针（不落在圆心，从 0.54R 伸到 1.065R）
            // 指针角度必须与刻度共用同一套角度定义（0 在 tickStart=45.5°，满量程在 314.5°）。
            // 之前多写了 +90，导致静止时指向左下 60 附近，而不是右下的 0。
            Needle(center: CGPoint(x: r, y: r),
                   radius: r,
                   deg: DialG.tickStart + DialG.tickSweep * fraction,
                   color: palette.needle,
                   style: needleStyle,
                   fx: needleFx,
                   accent: palette.accent)
        }
        .frame(width: size, height: size)
    }

    /// 仪表内车道级：三车道参考（中间为主车道）+ 当前道路名
    private var laneGuide: some View {
        VStack(spacing: r * 0.020) {
            HStack(spacing: r * 0.048) {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: i == 1 ? "arrow.up" : "arrow.up")
                        .font(.system(size: max(7, r * 0.088), weight: .bold))
                        .foregroundColor(i == 1 ? palette.accent : palette.unit.opacity(0.30))
                }
            }
            Text(roadName.isEmpty ? "定位中…" : roadName)
                .font(.system(size: max(7, r * 0.082), weight: .semibold))
                .foregroundColor(palette.unit.opacity(roadName.isEmpty ? 0.45 : 0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(maxWidth: r * 0.72)
        }
        .frame(width: r * 0.82)
    }
}

/// 指针（v2.1.2：6 种造型 + 脉冲/激光光效，来自换肤台 NEEDLE_STYLES / NEEDLE_FX）
private struct Needle: View {
    var center: CGPoint
    var radius: CGFloat
    var deg: Double
    var color: Color
    var style: NeedleStyle = .standard
    var fx: NeedleFx = .off
    var accent: Color = .cyan

    /// 脉冲：慢速呼吸辉光；激光：指尖射出的一束细光
    private var pulseOn: Bool { fx == .pulse || fx == .both }
    private var laserOn: Bool { fx == .laser || fx == .both }

    var body: some View {
        ZStack {
            if style != .none {
                // 光效层：脉冲辉光 + 激光束（用具体 Path 类型才能 .stroke）
                if pulseOn {
                    needlePath()
                        .stroke(color.opacity(0.55), lineWidth: max(3, radius * DialG.needleW * 3))
                        .shadow(color: color.opacity(0.9), radius: radius * 0.14)
                }
                if laserOn {
                    laserBeam
                        .stroke(accent.opacity(0.75),
                                style: StrokeStyle(lineWidth: max(1, radius * 0.010),
                                                   dash: [radius * 0.05, radius * 0.03]))
                }
                // 指针主体
                needlePath()
                    .stroke(color, lineWidth: lineWidth)
            }
        }
    }

    /// 指针线宽按造型微调
    private var lineWidth: CGFloat {
        switch style {
        case .blade, .diamond: return max(2.4, radius * DialG.needleW * 2.2)
        case .slim, .glow: return max(1.3, radius * DialG.needleW * 0.75)
        default: return max(1.6, radius * DialG.needleW)
        }
    }

    /// 各造型的纯路径（统一由外部 stroke，避免 fill/stroke 混合导致类型不符）
    private func needlePath() -> Path {
        switch style {
        case .standard, .glow, .none:
            var p = Path()
            p.move(to: polar(center, radius * DialG.needleIn, deg))
            p.addLine(to: polar(center, radius * DialG.needleOut, deg))
            return p
        case .slim:
            var p = Path()
            let a = polar(center, radius * DialG.needleIn, deg)
            let b = polar(center, radius * DialG.needleOut, deg)
            let perp = deg + 90
            let mid = polar(center, radius * 0.72, deg)
            let w = radius * 0.020
            p.move(to: a)
            p.addLine(to: CGPoint(x: mid.x + w * CGFloat(cos(perp * D2R)),
                                  y: mid.y + w * CGFloat(sin(perp * D2R))))
            p.addLine(to: b)
            p.addLine(to: CGPoint(x: mid.x - w * CGFloat(cos(perp * D2R)),
                                  y: mid.y - w * CGFloat(sin(perp * D2R))))
            p.closeSubpath()
            return p
        case .blade:
            var p = Path()
            let tip = polar(center, radius * DialG.needleOut, deg)
            let baseA = polar(center, radius * DialG.needleIn, deg - 2.2)
            let baseB = polar(center, radius * DialG.needleIn, deg + 2.2)
            p.move(to: baseA); p.addLine(to: tip); p.addLine(to: baseB); p.closeSubpath()
            return p
        case .diamond:
            var p = Path()
            let tip = polar(center, radius * DialG.needleOut, deg)
            let tail = polar(center, radius * DialG.needleIn, deg)
            let mid = polar(center, radius * 0.70, deg)
            let perp = deg + 90
            let w = radius * 0.030
            p.move(to: tip)
            p.addLine(to: CGPoint(x: mid.x + w * CGFloat(cos(perp * D2R)),
                                  y: mid.y + w * CGFloat(sin(perp * D2R))))
            p.addLine(to: tail)
            p.addLine(to: CGPoint(x: mid.x - w * CGFloat(cos(perp * D2R)),
                                  y: mid.y - w * CGFloat(sin(perp * D2R))))
            p.closeSubpath()
            return p
        }
    }

    /// 激光束：从指针尖端向外延伸到刻度
    private var laserBeam: Path {
        Path { p in
            p.move(to: polar(center, radius * DialG.needleOut * 0.98, deg))
            p.addLine(to: polar(center, radius * 1.09, deg))
        }
    }
}

// MARK: - 右盘：电量 + 音乐

struct MusicDialView: View {

    var size: CGFloat
    var batteryLevel: Int
    var charging: Bool
    var palette: SkinPalette
    /// 【v2.9.0】浅底皮肤（白地青花）时盘面转浅底
    var lightFace: Bool = false
    var skin: DialSkin = .classic
    var lyricsEnabled: Bool = true
    var face: MusicFace = .cover
    // 【v2.1.3】歌词字号/彩色/跑马灯（由设置传入，默认保持原样）
    var lyricSizeStep: Int = 0
    var lyricRainbow: Bool = false
    var lyricMarquee: Bool = false
    /// 【v2.2.9】歌词延迟档位 0/1/2（0=准时，档位越高越晚切换）
    var lyricDelayStep: Int = 0
    /// 【v2.2.6】盘外缘环绕光环特效（xusong/dunhuang）
    var haloStyle: String = ""
    /// 【v2.11.10】盘面透明档位
    var transparency: DialTransparency = .solid

    @ObservedObject private var music = NowPlayingService.shared

    private var r: CGFloat { size / 2 }
    private var level: Int { batteryLevel < 0 ? 100 : max(0, min(100, batteryLevel)) }

    var body: some View {
        ZStack {
            DialBackdrop(size: size, palette: palette, face: skin.faceColor,
                         faceOverride: lightFace ? palette.bezel : nil, faceImage: skin.faceImage,
                         faceSlot: .music,
                         transparency: transparency)

            // 外圈小点
            ForEach(0..<DialG.dotN, id: \.self) { i in
                let deg = DialG.dotStart + Double(i) * 360.0 / Double(DialG.dotN)
                Circle()
                    .fill(palette.tick.opacity(0.85))
                    .frame(width: max(1.4, r * DialG.dotW), height: max(1.4, r * DialG.dotW))
                    .offset(x: r * DialG.dotR * CGFloat(cos(deg * D2R)),
                            y: r * DialG.dotR * CGFloat(sin(deg * D2R)))
            }

            // 音乐卡 + 曲目信息（居中，贴合圆盘）
            musicColumn

            // 电量弧 + 电量图标放到最上层，确保永远不被音乐卡遮挡
            if batteryLevel >= 0 {
                RingArc(startDeg: DialG.batStart,
                        endDeg: DialG.batStart - 360.0 * Double(level) / 100.0,
                        radius: r * DialG.batArcR)
                    .stroke(palette.battery,
                            style: StrokeStyle(lineWidth: max(2, r * DialG.batArcW), lineCap: .round))
                    .frame(width: size * 1.30, height: size * 1.30)
            }

            batteryBadge
        }
        .frame(width: size, height: size)
        // 【v2.2.6】通用环绕光环：所有皮肤都有，fx 皮肤专属配色（无硬编码）
        .overlay {
            DialHaloRing(radius: size / 2,
                         accent: palette.bezelGlow,
                         style: haloStyle,
                         animating: true)
        }
        // 【v2.13.4 歌词单一来源】不再监听 title/artist 去联网搜歌词。
        // 网络搜索会把"歌手--歌名"里的歌名拿去搜整首，在有声歌词模式下 title 是逐句歌词，
        // 导致搜错歌（许嵩《万古》被搜成张宇《雨一直下》）+ "加载中↔暂无歌词"反复闪。
        // 现在唯一歌词来源 = 播放器实时上报的 title（逐句推进、准确、完整、零网络）。
    }

    private var batteryBadge: some View {
        VStack(spacing: r * 0.012) {
            ZStack {
                Circle()
                    .stroke(palette.battery.opacity(0.55), lineWidth: max(1.2, r * 0.018))
                    .frame(width: r * DialG.batRingR * 2, height: r * DialG.batRingR * 2)
                Image(systemName: charging ? "bolt.fill" : "bolt")
                    .font(.system(size: max(7, r * 0.090), weight: .bold))
                    .foregroundColor(palette.battery.opacity(0.85))
            }
            Text("\(level)%")
                .font(.system(size: max(8, r * DialG.batPctSize), weight: .bold))
                .foregroundColor(palette.bigNum)
                .monospacedDigit()
                .shadow(color: .black.opacity(0.7), radius: 2)
        }
        .offset(x: r * DialG.batIconDx,
                y: r * DialG.batIconDy - r * 0.02)
    }

    // MARK: 音乐卡（封面铺满 + 歌词 + 控制 + 进度，居中贴合圆盘）

    /// 圆形音乐卡：直径 r*1.74，比上一版再放大一圈，仍留在外圈小点(0.982r)以内
    private var cardD: CGFloat { r * 1.74 }
    /// 圆内接安全宽度（约 0.707×直径），文字与按钮都收在里面
    private var cardInner: CGFloat { cardD * 0.86 }
    private var cardPad: CGFloat { r * 0.095 }

    private var musicColumn: some View {
        cover
    }

    /// 【v2.11.10】音乐封面图不透明度（按盘面透明档位）
    private var coverArtOpacity: Double {
        switch transparency {
        case .solid: return 1.0
        case .semi: return 0.62
        case .clear: return 0.12
        case .frosted: return 0.38
        }
    }
    /// 压暗渐变强度系数：透明档位下减弱，避免底部一片黑挡住透出的地图
    private var coverShadeFactor: Double {
        switch transparency {
        case .solid: return 1.0
        case .semi: return 0.7
        case .clear: return 0.18
        case .frosted: return 0.5
        }
    }

    private var cover: some View {
        ZStack {
            // 【v2.11.10】底色按透明档位：原样/半透/全透；磨砂档叠毛玻璃
            if transparency == .frosted {
                Circle().fill(palette.cardBg.opacity(0.12))
                Circle().fill(.ultraThinMaterial)
            } else {
                Circle().fill(palette.cardBg.opacity(transparency == .clear ? 0 : (transparency == .semi ? 0.5 : 1)))
            }

            if let art = music.artwork {
                Image(uiImage: art)
                    .resizable()
                    .scaledToFill()
                    .frame(width: cardD, height: cardD)
                    .clipped()
                    .opacity(coverArtOpacity)
            } else {
                // 无真实封面时，按音乐盘风格渲染装饰（移植自换肤预览台第③层）
                coverDecoration
                    .opacity(coverArtOpacity)
            }

            // 压暗渐变：上轻下重，保证圆内文字与歌词可读（透明档位同步减弱）
            LinearGradient(stops: [.init(color: .black.opacity(0.08), location: 0),
                                   .init(color: .black.opacity(0.18), location: 0.38),
                                   .init(color: .black.opacity(0.55), location: 0.68),
                                   .init(color: .black.opacity(0.88), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .opacity(coverShadeFactor)

            if music.available {
                infoOverlay
            } else {
                VStack(spacing: r * 0.05) {
                    Image(systemName: "music.note")
                        .font(.system(size: r * 0.20, weight: .light))
                        .foregroundColor(.white.opacity(0.55))
                    Text("暂无播放")
                        .font(.system(size: max(11, r * 0.112), weight: .semibold))
                        .foregroundColor(.white.opacity(0.75))
                }
            }
        }
        .frame(width: cardD, height: cardD)
        .clipShape(Circle())
        .overlay(Circle().stroke(palette.rim.opacity(0.65), lineWidth: 1))
        .shadow(color: .black.opacity(0.55), radius: r * 0.10, y: r * 0.03)
    }

    /// 无封面时的装饰：原生音符 / 黑胶唱片纹 / 全息声波柱
    @ViewBuilder
    private var coverDecoration: some View {
        switch face {
        case .cover:
            Circle()
                .fill(LinearGradient(colors: [palette.cardBg, palette.bezel.opacity(0.9)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Image(systemName: "music.note")
                .font(.system(size: max(20, r * 0.30), weight: .medium))
                .foregroundColor(Color.white.opacity(0.85))
        case .vinyl:
            // 黑胶：底色 + 同心纹 + 中心标签 + 高光
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [palette.cardBg, Color.black.opacity(0.95)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                ForEach(0..<9, id: \.self) { i in
                    Circle()
                        .stroke(Color.white.opacity(0.06), lineWidth: max(0.6, r * 0.008))
                        .frame(width: cardD * (0.28 + 0.075 * CGFloat(i)),
                               height: cardD * (0.28 + 0.075 * CGFloat(i)))
                }
                Circle()
                    .fill(palette.accent.opacity(0.5))
                    .frame(width: cardD * 0.22, height: cardD * 0.22)
                Circle()
                    .fill(Color.black.opacity(0.9))
                    .frame(width: cardD * 0.045, height: cardD * 0.045)
                // 唱片高光
                Rectangle()
                    .fill(LinearGradient(colors: [.clear, Color.white.opacity(0.07), .clear],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: cardD, height: cardD * 0.5)
                    .rotationEffect(.degrees(-35))
            }
        case .wave:
            // 全息声波：底部升起的柱阵 + 网格底纹
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [palette.cardBg, Color.black.opacity(0.9)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                HStack(alignment: .center, spacing: max(2, r * 0.022)) {
                    ForEach(0..<18, id: \.self) { i in
                        let h = r * (0.24 + 0.42 * abs(sin(Double(i) * 0.9)))
                        RoundedRectangle(cornerRadius: max(1, r * 0.008))
                            .fill(LinearGradient(colors: [palette.accent, palette.accent.opacity(0.25)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: max(2, r * 0.022), height: h)
                    }
                }
                .frame(width: cardD * 0.82)
                .offset(y: -r * 0.08)
                .opacity(0.85)
            }
        }
    }

    private var infoOverlay: some View {
        VStack(alignment: .center, spacing: 0) {
            // 曲名 + 歌手（居中，收在圆的安全宽度内）
            // 【v2.13.4】title 现在是逐句歌词，不再是歌名；真实歌名从 artist 拆出（"许嵩--万古"→万古）。
            VStack(spacing: r * 0.010) {
                Text(displayTrackName)
                    .font(.system(size: max(12, r * 0.122), weight: .heavy))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .shadow(color: .black.opacity(0.8), radius: 3, y: 1)

                if !displayArtist.isEmpty {
                    Text(displayArtist)
                        .font(.system(size: max(8, r * 0.088), weight: .medium))
                        .foregroundColor(Color.white.opacity(0.78))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }

            // 【v2.2.1】曲目信息后留白，把歌词下移到表盘中段，不再紧贴顶部
            Spacer(minLength: r * 0.045)

            // 歌词区（跟随播放进度）：只保留当前行 + 下一行
            if lyricsEnabled {
                lyricBlock
            }

            Spacer(minLength: r * 0.045)

            HStack(spacing: r * 0.075) {
                iconButton("backward.fill", icon: r * 0.14) { music.previous() }
                iconButton(music.playing ? "pause.fill" : "play.fill", icon: r * 0.185, big: true) { music.playPause() }
                iconButton("forward.fill", icon: r * 0.14) { music.next() }
            }

            progressLine
                .padding(.top, r * 0.030)
        }
        .frame(width: cardInner)
        .padding(.vertical, cardD * 0.105)
    }

    /// 【v2.13.4 歌词单一来源】中间大字歌词 = 播放器实时上报的 title。
    /// 该播放器（网易云"有声歌词"）把逐句歌词写进 title、把"歌手--歌名"写进 artist。
    /// 不再联网搜整首（会搜错歌 + 加载中/暂无歌词反复闪），上报一句就显示一句，
    /// 天然准确、完整、跟播放进度同步。彩色/白色由 lyricRainbow 开关决定。
    private var liveLyric: String {
        let t = music.title.trimmingCharacters(in: .whitespacesAndNewlines)
        // title 若与歌手/专辑信息相同，说明它其实是歌名而非歌词行，不当歌词显示
        if LyricsService.isSameLine(t, music.artist) { return "" }
        return t
    }

    /// 【v2.13.4】上方曲名：从 artist 里拆出真实歌名。
    /// "许嵩--万古" → 显示"万古"；普通歌手名 → 直接显示 artist。
    private var displayTrackName: String {
        let a = music.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        // 常见分隔："--" / " - " / "—"
        for sep in ["--", " - ", "—", "-"] {
            if let i = a.range(of: sep) {
                let tail = String(a[i.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !tail.isEmpty { return tail }
            }
        }
        return a.isEmpty ? "正在播放" : a
    }

    /// 【v2.13.4】上方歌手：artist 拆分的头部（"许嵩--万古" → "许嵩"）
    private var displayArtist: String {
        let a = music.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        for sep in ["--", " - ", "—", "-"] {
            if let i = a.range(of: sep) {
                let head = String(a[a.startIndex..<i.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !head.isEmpty { return head }
            }
        }
        return ""
    }

    private var lyricBlock: some View {
        let text = liveLyric
        // 字号档位：0 标准 / 1 大 / 2 特大
        let bump: CGFloat = lyricSizeStep == 2 ? 1.20 : (lyricSizeStep == 1 ? 1.10 : 1.0)
        let curSize = max(12, r * 0.148) * bump
        return VStack(spacing: r * 0.026) {
            if !text.isEmpty {
                // 彩色/白色静态直显：彩色用彩虹渐变，长句缩小到两行内，不滚动、不复制
                lyricText(text, size: curSize, colorful: lyricRainbow)
                    .multilineTextAlignment(.center)
                    .lineSpacing(r * 0.008)
                    .fixedSize(horizontal: false, vertical: true)
                    // 双层阴影：黑底打底保证亮封面上也清晰 + 主题色辉光
                    .shadow(color: .black.opacity(0.95), radius: 3, y: 1)
                    .shadow(color: palette.accent.opacity(0.55), radius: 7, y: 0)
                    .animation(.easeInOut(duration: 0.32), value: text)
            } else {
                Text("♪")
                    .font(.system(size: max(10, r * 0.10), weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    /// 单行歌词：彩色时用彩虹渐变填充，否则纯白
    @ViewBuilder
    private func lyricText(_ text: String, size: CGFloat, colorful: Bool) -> some View {
        if colorful {
            Text(text)
                .font(.system(size: size, weight: .bold))
                .foregroundColor(.clear)
                .overlay(
                    LinearGradient(colors: [Color(red: 1.0, green: 0.42, blue: 0.52),
                                            Color(red: 1.0, green: 0.78, blue: 0.32),
                                            Color(red: 0.42, green: 0.94, blue: 0.66),
                                            Color(red: 0.36, green: 0.72, blue: 1.0),
                                            Color(red: 0.78, green: 0.52, blue: 1.0)],
                                   startPoint: .leading, endPoint: .trailing)
                        .mask(Text(text).font(.system(size: size, weight: .bold)))
                )
                .lineLimit(2)
                .minimumScaleFactor(0.72)
        } else {
            Text(text)
                .font(.system(size: size, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
        }
    }

    private var progressLine: some View {
        VStack(spacing: r * 0.016) {
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.26))
                    .frame(height: max(2, r * 0.020))
                Capsule().fill(palette.accent)
                    .frame(width: max(0, cardInner - cardPad * 2) * CGFloat(progressFraction),
                           height: max(2, r * 0.020))
            }
            HStack {
                Text(timeText(music.elapsed))
                Spacer(minLength: 0)
                Text(timeText(music.duration))
            }
            .font(.system(size: max(8, r * 0.086), weight: .semibold))
            .foregroundColor(Color.white.opacity(0.66))
            .monospacedDigit()
        }
    }

    private func iconButton(_ name: String, icon: CGFloat, big: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                // 三个键都给柔底，保证任意封面颜色上都清晰可点
                Circle().fill(Color.black.opacity(big ? 0.30 : 0.22))
                    .frame(width: icon * (big ? 1.95 : 1.70),
                           height: icon * (big ? 1.95 : 1.70))
                if big {
                    Circle().stroke(Color.white.opacity(0.55), lineWidth: max(1, r * 0.012))
                        .frame(width: icon * 1.95, height: icon * 1.95)
                }
                Image(systemName: name)
                    .font(.system(size: icon, weight: .semibold))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
            }
            .frame(width: max(34, icon * 2.1), height: max(34, icon * 2.1))  // 保证触摸热区
        }
        .buttonStyle(.plain)
    }

    private var progressFraction: Double {
        guard music.duration > 0 else { return 0 }
        return max(0, min(1, music.elapsed / music.duration))
    }

    private func timeText(_ t: TimeInterval) -> String {
        let total = Int(max(0, t))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// 【v2.1.3】歌词跑马灯：长句在固定宽度内左右往返滚动。
/// 用 TimelineView(.animation) 驱动（iOS 15+ 可用），纯 SwiftUI，不依赖定时器/显示链接。
/// 【v2.1.5】律动感：表盘轻微呼吸缩放（soft）或节拍脉冲（beat）
struct RhythmEffect: ViewModifier {
    let rhythm: String

    func body(content: Content) -> some View {
        switch rhythm {
        case "soft":
            // 轻柔律动：缓慢呼吸，缩放 1.0→1.025→1.0，3 秒一周期
            content
                .scaleEffect(breath ? 1.025 : 1.0)
                .animation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true), value: breath)
                .onAppear { breath.toggle() }
        case "beat":
            // 动感节拍：快速脉冲，缩放 1.0→1.04→1.0，0.7 秒一周期
            content
                .scaleEffect(beat ? 1.04 : 1.0)
                .animation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true), value: beat)
                .onAppear { beat.toggle() }
        default:
            content
        }
    }

    @State private var breath = false
    @State private var beat = false
}
