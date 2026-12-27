//
//  MotuanBuddyView.swift
//  GPSTracker
//
//  【v2.18.55】虚拟 Motuan 车载伙伴（软件版，受立创开源 Motuan 车载机器人启发）。
//  - 立体精致造型：圆润机壳 + 内嵌发光表情屏 + 天线/主题耳朵 + 双臂 + 胸腔核心灯 + 底座光晕。
//  - 随真实驾驶行为歪头/俯仰/瞪眼/惊呼、挥臂，随音乐播放节拍弹跳律动、手臂打拍子。
//  - 支持拖动到任意位置并记忆（UserDefaults），点击摸头互动；双击/设置页可复位。
//  - 配色跟随当前可爱皮肤主题（橘猫奶油 / 水豚青草 / 兔子蜜桃）+ 经典 Motuan 蓝白。
//  - 纯视觉层，只读 MotuanBuddyService，绝不修改任何测速与里程逻辑。
//

import SwiftUI

struct MotuanBuddyView: View {
    @ObservedObject private var buddy = MotuanBuddyService.shared
    @EnvironmentObject var settings: AppSettings

    /// 机器人主体视觉尺寸（实际含天线/底座/手臂会略大）
    var size: CGFloat = 104
    /// 容器尺寸（用于拖动换算归一化坐标）
    var screen: CGSize
    /// 默认归一化位置（未拖动过时用）
    var defaultPos: CGPoint
    var showBubble: Bool = true

    @State private var blink = false
    @State private var pokeScale: CGFloat = 1.0
    @State private var dragBase: CGPoint? = nil
    @State private var isDragging = false

    private let grooveTimer = Timer.publish(every: 0.16, on: .main, in: .common).autoconnect()
    private let blinkTimer = Timer.publish(every: 3.6, on: .main, in: .common).autoconnect()

    // MARK: 主题配色
    private var accent: Color {
        guard settings.cuteSkinEnabled else { return Color(red: 0.20, green: 0.72, blue: 0.92) }
        switch settings.cuteSkinStyle {
        case .catCream:   return Color(red: 1.00, green: 0.58, blue: 0.22)
        case .capyGrass:  return Color(red: 0.48, green: 0.74, blue: 0.28)
        case .bunnyPeach: return Color(red: 0.99, green: 0.48, blue: 0.64)
        }
    }
    private var shellTop: Color {
        guard settings.cuteSkinEnabled else { return Color(red: 0.98, green: 0.99, blue: 1.0) }
        switch settings.cuteSkinStyle {
        case .catCream:   return Color(red: 1.00, green: 0.97, blue: 0.90)
        case .capyGrass:  return Color(red: 0.97, green: 0.99, blue: 0.90)
        case .bunnyPeach: return Color(red: 1.00, green: 0.96, blue: 0.97)
        }
    }
    private var shellBottom: Color {
        guard settings.cuteSkinEnabled else { return Color(red: 0.78, green: 0.88, blue: 0.96) }
        switch settings.cuteSkinStyle {
        case .catCream:   return Color(red: 0.96, green: 0.83, blue: 0.66)
        case .capyGrass:  return Color(red: 0.81, green: 0.90, blue: 0.68)
        case .bunnyPeach: return Color(red: 0.97, green: 0.82, blue: 0.87)
        }
    }
    private var earKind: String {
        guard settings.cuteSkinEnabled else { return "robot" }
        switch settings.cuteSkinStyle {
        case .catCream:   return "cat"
        case .capyGrass:  return "bear"
        case .bunnyPeach: return "bunny"
        }
    }

    private var alarmed: Bool {
        buddy.state == .hardBrake || buddy.state == .sharpLeft || buddy.state == .sharpRight
    }
    private var coarseTurning: Bool {
        buddy.state == .leftTurn || buddy.state == .rightTurn ||
        buddy.state == .sharpLeft || buddy.state == .sharpRight
    }
    private var cx: CGFloat { screen.width * CGFloat(buddy.displayPosX ?? Double(defaultPos.x)) }
    private var cy: CGFloat { screen.height * CGFloat(buddy.displayPosY ?? Double(defaultPos.y)) }

    var body: some View {
        ZStack(alignment: .top) {
            // 本体（含地面光晕、机身、双臂、表情屏、天线/耳朵）
            bot
                .frame(width: size * 1.18, height: size * 1.30)
                // 驾驶姿态：歪头 + 俯仰
                .rotationEffect(.degrees(buddy.state.headTilt), anchor: .bottom)
                .rotation3DEffect(.degrees(buddy.state.bodyPitch), axis: (x: 1, y: 0, z: 0))
                // 音乐律动弹跳 + 摸头弹一下
                .scaleEffect(pokeScale * (1 + buddy.musicPulse * 0.06))
                .offset(y: -buddy.musicPulse * size * 0.11 - (isDragging ? 6 : 0))
                .animation(.easeInOut(duration: 0.22), value: buddy.state)
                .animation(.easeOut(duration: 0.12), value: buddy.musicPulse)

            // 律动音符
            if buddy.musicGroove {
                Text("♪")
                    .font(.system(size: size * 0.20, weight: .heavy, design: .rounded))
                    .foregroundColor(accent)
                    .shadow(color: accent.opacity(0.6), radius: 4)
                    .offset(x: size * 0.42, y: -size * 0.24 - buddy.musicPulse * 8)
                    .opacity(0.55 + buddy.musicPulse * 0.45)
            }

            // 气泡台词（3 秒淡出，拖动时不显示避免跟手抖动）
            if showBubble, !isDragging, Date().timeIntervalSince(buddy.bubbleStamp) < 3.0 {
                Text(buddy.bubble)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(Color(red: 0.14, green: 0.19, blue: 0.26))
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.96))
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.20), radius: 5, y: 2)
                    .offset(y: -size * 0.72)
                    .allowsHitTesting(false)
            }
        }
        // 自定位：拖动位置优先，否则默认角落
        .position(x: cx, y: cy)
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 4)
                .onChanged { g in
                    isDragging = true
                    let base = dragBase ?? CGPoint(x: buddy.displayPosX ?? Double(defaultPos.x),
                                                   y: buddy.displayPosY ?? Double(defaultPos.y))
                    dragBase = base
                    buddy.moveTo(
                        nx: base.x + Double(g.translation.width / max(1, screen.width)),
                        ny: base.y + Double(g.translation.height / max(1, screen.height)),
                        screen: screen
                    )
                }
                .onEnded { _ in
                    isDragging = false
                    dragBase = nil
                }
        )
        .onTapGesture {
            buddy.poke()
            pokeScale = 1.12
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { pokeScale = 1.0 }
        }
        .onReceive(grooveTimer) { _ in buddy.grooveTick() }
        .onReceive(blinkTimer) { _ in
            blink = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) { blink = false }
        }
    }

    // MARK: - 精美立体机身

    private var bot: some View {
        let s = size
        let c = accent
        return ZStack {
            // 底部地面光晕/投影
            Ellipse()
                .fill(c.opacity(alarmed ? 0.42 : 0.26))
                .frame(width: s * 0.78, height: s * 0.14)
                .blur(radius: s * 0.06)
                .offset(y: s * 0.58)

            // 天线 / 主题耳朵（头部后方）
            headTop(c)

            // 双臂（在身体后方，随律动/转向摆动）
            arm(left: true, c: c)
            arm(left: false, c: c)

            // 身体（圆润胶囊 + 渐变 + 描边）
            bodyShell(c)

            // 头部外壳（圆角方屏机身 + 金属描边 + 顶部高光）
            headShell(c)

            // 内嵌深色表情屏
            faceScreen(c)
        }
    }

    /// 头部外壳：圆角矩形 + 陶瓷渐变 + 顶部高光 + 立体投影
    private func headShell(_ c: Color) -> some View {
        let s = size
        let w = s * 0.92
        let h = s * 0.72
        return RoundedRectangle(cornerRadius: s * 0.24, style: .continuous)
            .fill(LinearGradient(gradient: Gradient(colors: [shellTop, shellBottom]),
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: w, height: h)
            .offset(y: -s * 0.14)
            .overlay(
                RoundedRectangle(cornerRadius: s * 0.24, style: .continuous)
                    .stroke(Color.white.opacity(0.9), lineWidth: max(1.4, s * 0.022))
                    .offset(y: -s * 0.14)
            )
            .overlay(
                // 顶部弧形高光，营造陶瓷/果冻质感
                Ellipse()
                    .fill(Color.white.opacity(0.55))
                    .frame(width: w * 0.62, height: h * 0.22)
                    .offset(y: -s * 0.14 - h * 0.36)
                    .blur(radius: s * 0.018)
            )
            .shadow(color: c.opacity(alarmed ? 0.65 : 0.38), radius: s * 0.14, y: s * 0.06)
    }

    /// 内嵌表情屏：深色玻璃底 + 主题色发光边 + 眼睛/嘴/腮红
    private func faceScreen(_ c: Color) -> some View {
        let s = size
        let w = s * 0.74
        let h = s * 0.52
        return ZStack {
            // 屏幕玻璃
            RoundedRectangle(cornerRadius: s * 0.16, style: .continuous)
                .fill(LinearGradient(gradient: Gradient(colors: [
                    Color(red: 0.10, green: 0.14, blue: 0.22),
                    Color(red: 0.05, green: 0.08, blue: 0.14)
                ]), startPoint: .top, endPoint: .bottom))
                .frame(width: w, height: h)
                .overlay(
                    RoundedRectangle(cornerRadius: s * 0.16, style: .continuous)
                        .stroke(c.opacity(0.55), lineWidth: max(1, s * 0.014))
                )
                .overlay(
                    // 屏幕斜向反光
                    LinearGradient(gradient: Gradient(colors: [
                        Color.white.opacity(0.16), Color.white.opacity(0)
                    ]), startPoint: .topLeading, endPoint: .center)
                        .clipShape(RoundedRectangle(cornerRadius: s * 0.16, style: .continuous))
                )

            // 屏幕内表情
            VStack(spacing: s * 0.03) {
                HStack(spacing: s * 0.14) {
                    ledEye(c, left: true)
                    ledEye(c, left: false)
                }
                ledMouth(c)
            }
        }
        .offset(y: -s * 0.14)
    }

    /// LED 发光大眼睛
    private func ledEye(_ c: Color, left: Bool) -> some View {
        let s = size
        let d: CGFloat = alarmed ? s * 0.20 : (buddy.state == .parked ? s * 0.15 : s * 0.175)
        return ZStack {
            if buddy.state == .parked && !alarmed {
                // 待命：弯弯的眯眯眼
                Path { p in
                    p.addArc(center: CGPoint(x: 0, y: s * 0.02), radius: d * 0.52,
                             startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
                }
                .stroke(c, style: StrokeStyle(lineWidth: max(2, s * 0.024), lineCap: .round))
                .frame(width: d * 1.3, height: d)
                .shadow(color: c, radius: s * 0.03)
            } else if blink {
                Capsule().fill(c)
                    .frame(width: d * 0.9, height: max(2, s * 0.024))
                    .shadow(color: c, radius: s * 0.03)
            } else {
                // 发光眼白 + 虹膜 + 瞳孔 + 双高光
                Circle().fill(c.opacity(0.30))
                    .frame(width: d * 1.4, height: d * 1.4)
                    .blur(radius: s * 0.03)
                Circle().fill(Color.white.opacity(0.94))
                    .frame(width: d, height: d)
                Circle().fill(LinearGradient(gradient: Gradient(colors: [c, c.opacity(0.55)]),
                                             startPoint: .top, endPoint: .bottom))
                    .frame(width: d * 0.70, height: d * 0.70)
                Circle().fill(Color(red: 0.06, green: 0.09, blue: 0.15))
                    .frame(width: d * (alarmed ? 0.24 : 0.36), height: d * (alarmed ? 0.24 : 0.36))
                    .offset(x: coarseTurning ? (left ? -d * 0.10 : d * 0.10) : 0)
                Circle().fill(Color.white)
                    .frame(width: d * 0.22, height: d * 0.22)
                    .offset(x: -d * 0.16, y: -d * 0.17)
                Circle().fill(Color.white.opacity(0.8))
                    .frame(width: d * 0.10, height: d * 0.10)
                    .offset(x: d * 0.18, y: d * 0.16)
            }
        }
    }

    /// LED 表情嘴
    @ViewBuilder
    private func ledMouth(_ c: Color) -> some View {
        let s = size
        if alarmed {
            Capsule().fill(c)
                .frame(width: s * 0.075, height: s * 0.095)
                .shadow(color: c, radius: s * 0.03)
        } else if buddy.musicGroove {
            // 律动时张合的小嘴
            Path { p in
                p.addArc(center: CGPoint(x: 0, y: 0), radius: s * 0.075,
                         startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            }
            .stroke(c, style: StrokeStyle(lineWidth: max(1.6, s * 0.018), lineCap: .round))
            .frame(width: s * 0.16, height: s * 0.09)
            .shadow(color: c, radius: s * 0.03)
        } else {
            Path { p in
                p.addArc(center: CGPoint(x: 0, y: -s * 0.035), radius: s * 0.07,
                         startAngle: .degrees(15), endAngle: .degrees(165), clockwise: false)
            }
            .stroke(c, style: StrokeStyle(lineWidth: max(1.6, s * 0.018), lineCap: .round))
            .frame(width: s * 0.16, height: s * 0.08)
            .shadow(color: c, radius: s * 0.025)
        }
    }

    /// 身体：圆润机身 + 胸前发光核心灯（随驾驶状态变色）
    private func bodyShell(_ c: Color) -> some View {
        let s = size
        let core: Color = alarmed ? Color(red: 1.0, green: 0.32, blue: 0.34)
                        : (buddy.state == .accel ? Color(red: 1.0, green: 0.72, blue: 0.28) : c)
        return ZStack {
            RoundedRectangle(cornerRadius: s * 0.20, style: .continuous)
                .fill(LinearGradient(gradient: Gradient(colors: [shellTop, shellBottom]),
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: s * 0.62, height: s * 0.36)
                .offset(y: s * 0.22)
                .overlay(
                    RoundedRectangle(cornerRadius: s * 0.20, style: .continuous)
                        .stroke(Color.white.opacity(0.75), lineWidth: max(1, s * 0.014))
                        .offset(y: s * 0.22)
                )
                .shadow(color: .black.opacity(0.22), radius: s * 0.08, y: s * 0.05)

            // 胸前核心指示灯（带外发光环）
            Circle().fill(core.opacity(0.35))
                .frame(width: s * 0.19, height: s * 0.19)
                .blur(radius: s * 0.025)
                .offset(y: s * 0.22)
            Circle().fill(Color.white.opacity(0.9))
                .frame(width: s * 0.11, height: s * 0.11)
                .offset(y: s * 0.22)
            Circle().fill(core)
                .frame(width: s * 0.075, height: s * 0.075)
                .offset(y: s * 0.22)
        }
    }

    /// 手臂：圆润胶囊小手，急刹举起、左右转单侧挥动、律动打拍子
    private func arm(left: Bool, c: Color) -> some View {
        let s = size
        let dir: CGFloat = left ? -1 : 1
        let raise: CGFloat = alarmed ? -s * 0.16
                            : (buddy.musicGroove ? -buddy.musicPulse * s * 0.10 : 0)
        let leftWave  = (buddy.state == .leftTurn || buddy.state == .sharpLeft) ? -s * 0.12 : 0
        let rightWave = (buddy.state == .rightTurn || buddy.state == .sharpRight) ? -s * 0.12 : 0
        let extra = left ? leftWave : rightWave
        let angle: Double = coarseTurning || alarmed ? (left ? -28 : 28) : (buddy.musicGroove ? (left ? -12 : 12) : 0)
        return Capsule()
            .fill(LinearGradient(gradient: Gradient(colors: [shellTop, shellBottom]),
                                 startPoint: .top, endPoint: .bottom))
            .frame(width: s * 0.13, height: s * 0.26)
            .overlay(Capsule().stroke(Color.white.opacity(0.7), lineWidth: 1))
            .offset(x: dir * s * 0.37, y: s * 0.18 + raise + extra)
            .rotationEffect(.degrees(angle), anchor: .top)
            .shadow(color: .black.opacity(0.18), radius: s * 0.04, y: s * 0.03)
    }

    /// 天线 / 主题耳朵
    @ViewBuilder
    private func headTop(_ c: Color) -> some View {
        switch earKind {
        case "cat":
            HStack(spacing: size * 0.46) {
                catEar(c).rotationEffect(.degrees(-14))
                catEar(c).rotationEffect(.degrees(14))
            }
            .offset(y: -size * 0.44)
        case "bunny":
            HStack(spacing: size * 0.32) {
                bunnyEar.rotationEffect(.degrees(-9))
                bunnyEar.rotationEffect(.degrees(9))
            }
            .offset(y: -size * 0.52)
        case "bear":
            HStack(spacing: size * 0.52) {
                Circle().fill(shellTop)
                    .overlay(Circle().stroke(Color.white.opacity(0.8), lineWidth: 1))
                    .frame(width: size * 0.22, height: size * 0.22)
                    .overlay(Circle().fill(c.opacity(0.55)).frame(width: size * 0.11, height: size * 0.11))
                Circle().fill(shellTop)
                    .overlay(Circle().stroke(Color.white.opacity(0.8), lineWidth: 1))
                    .frame(width: size * 0.22, height: size * 0.22)
                    .overlay(Circle().fill(c.opacity(0.55)).frame(width: size * 0.11, height: size * 0.11))
            }
            .offset(y: -size * 0.38)
        default:
            // 经典机器人天线：细杆 + 脉冲发光球
            VStack(spacing: 0) {
                Circle().fill(c)
                    .frame(width: size * 0.11, height: size * 0.11)
                    .shadow(color: c, radius: size * (0.05 + buddy.musicPulse * 0.05))
                RoundedRectangle(cornerRadius: 2)
                    .fill(c.opacity(0.85))
                    .frame(width: size * 0.025, height: size * 0.12)
            }
            .offset(y: -size * 0.55)
        }
    }

    private func catEar(_ c: Color) -> some View {
        ZStack {
            BuddyEarShape()
                .fill(LinearGradient(gradient: Gradient(colors: [c, shellTop]),
                                     startPoint: .bottom, endPoint: .top))
                .frame(width: size * 0.24, height: size * 0.24)
            BuddyEarShape()
                .fill(Color.pink.opacity(0.75))
                .frame(width: size * 0.12, height: size * 0.12)
                .offset(y: size * 0.04)
        }
    }

    private var bunnyEar: some View {
        Capsule().fill(shellTop)
            .overlay(Capsule().stroke(Color.white.opacity(0.85), lineWidth: 1))
            .frame(width: size * 0.13, height: size * 0.36)
            .overlay(Capsule().fill(Color.pink.opacity(0.58))
                .frame(width: size * 0.06, height: size * 0.24))
    }
}

private struct BuddyEarShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
