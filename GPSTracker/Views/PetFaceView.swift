//
//  PetFaceView.swift
//  GPSTracker
//
//  【v2.18.27】桌面宠物表情叠加层：会动的眼睛/嘴/腮红，情绪随车速与驾驶事件变化。
//  【v2.18.30】QQ 宠物式升级：气泡台词 / 状态条 / 自主动作 / 皮肤主题色覆盖 / 点击互动。
//  纯视觉层——只读 DynamicFxService 与 PetBehaviorService，绝不修改 LocationService 的速度/静止判定。
//

import SwiftUI
import Combine

/// 宠物情绪（由事件源推导，纯视觉，不影响任何数据逻辑）
enum PetMood: Equatable {
    case sleep      // 静止打盹
    case idle       // 低速平静
    case happy      // 起步/巡航开心
    case excited    // 高速兴奋发光
    case surprised  // 超速惊讶
    case startled   // 急刹惊吓
}

/// 宠物表情视图：叠在车速盘内，尺寸由外部给定。
/// - fx: 动态事件源（速度强度 + 起步/急刹/超速脉冲）
/// - behavior: QQ 宠物式行为（气泡/状态/动作/互动）
/// - speed: 当前车速（用于静止/低速判断）
/// - size: 表情整体边长
/// - accent: 主题色（眼睛高光/腮红跟随皮肤）；nil 时按样式取默认（robot 青 / cat 橘）
/// - style: 宠物样式（cat 猫耳 / robot 机器人，默认 robot）
struct PetFaceView: View {
    @ObservedObject var fx: DynamicFxService
    @ObservedObject var behavior: PetBehaviorService
    let speed: Double
    let size: CGFloat
    var accent: Color? = nil
    var style: String = "robot"
    var showStats: Bool = true
    var showBubbles: Bool = true

    @State private var blink: Bool = false
    @State private var mood: PetMood = .idle
    @State private var reactUntil: Date = .distantPast
    @State private var nextBlinkAt: Date = .distantPast
    @State private var lastLaunch = 0
    @State private var lastBrake = 0
    @State private var lastOver = 0

    private let timer = Timer.publish(every: 0.12, on: .main, in: .common).autoconnect()

    /// 最终主题色：皮肤显式色优先，否则样式默认
    private var themeColor: Color {
        if let c = accent { return c }
        return style == "cat"
            ? Color(red: 1.0, green: 0.69, blue: 0.29)
            : Color(red: 0.13, green: 0.78, blue: 0.84)
    }

    var body: some View {
        ZStack(alignment: .top) {
            face
                .frame(width: size, height: size)
                // 自主动作动画（漫步轻晃 / 伸懒腰压扁 / 打哈欠 / 点头 / 跳一下）
                .scaleEffect(actionScale, anchor: .bottom)
                .rotationEffect(.degrees(actionRotation))
                .offset(y: actionOffsetY)
                .animation(.easeInOut(duration: 0.28), value: behavior.action)

            // 气泡台词（宠物上方）
            if showBubbles, behavior.bubbleVisible {
                Text(behavior.bubble)
                    .font(.system(size: max(9, size * 0.135), weight: .semibold))
                    .foregroundColor(Color(red: 0.11, green: 0.17, blue: 0.24))
                    .padding(.horizontal, size * 0.14)
                    .padding(.vertical, size * 0.07)
                    .background(Color(red: 0.95, green: 0.97, blue: 1.0))
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.14))
                    .offset(y: -size * 0.62)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .allowsHitTesting(false)
            }

            // 状态条（心情/饱食/活力，宠物下方）
            if showStats {
                HStack(spacing: size * 0.05) {
                    statBar(value: behavior.mood, color: Color(red: 0.37, green: 0.88, blue: 0.63), icon: "😊")
                    statBar(value: behavior.full, color: Color(red: 1.0, green: 0.77, blue: 0.42), icon: "🍚")
                    statBar(value: behavior.energy, color: Color(red: 0.50, green: 0.69, blue: 1.0), icon: "⚡")
                }
                .offset(y: size * 0.62)
                .allowsHitTesting(false)
            }
        }
        .onChange(of: fx.launchPulse) { v in
            if v != lastLaunch { lastLaunch = v; flash(.happy, 1.6) }
        }
        .onChange(of: fx.brakePulse) { v in
            if v != lastBrake { lastBrake = v; flash(.startled, 1.2) }
        }
        .onChange(of: fx.overspeedPulse) { v in
            if v != lastOver { lastOver = v; flash(.surprised, 2.0) }
        }
        .onReceive(timer) { now in
            let base: PetMood =
                speed < 0.8 ? .sleep :
                fx.speedIntensity > 0.62 ? .excited :
                speed > 4 ? .happy : .idle
            let target = now < reactUntil ? mood : base
            if target != mood { mood = target }
            if now >= nextBlinkAt {
                if mood == .sleep || mood == .idle {
                    blink.toggle()
                    nextBlinkAt = now.addingTimeInterval(blink ? 0.12 : Double.random(in: 2.5...5.0))
                } else if blink {
                    blink = false
                }
            }
        }
        .onTapGesture { behavior.interact() }
        .animation(.easeInOut(duration: 0.2), value: mood)
    }

    // MARK: 动作驱动的变换
    private var actionScale: CGFloat {
        switch behavior.action {
        case .stretch: return 1.12
        case .yawn:    return 1.06
        case .jump:    return 1.05
        default:       return 1.0
        }
    }
    private var actionRotation: Double {
        switch behavior.action {
        case .walk: return sin(Date().timeIntervalSince1970 * 11) * 4
        case .nod:  return 8
        default:    return 0
        }
    }
    private var actionOffsetY: CGFloat {
        switch behavior.action {
        case .jump: return -size * 0.22
        case .walk: return -size * 0.04
        default:    return 0
        }
    }

    private func statBar(value: Double, color: Color, icon: String) -> some View {
        HStack(spacing: size * 0.02) {
            Text(icon).font(.system(size: size * 0.10))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.55))
                Capsule().fill(color)
                    .frame(width: size * 0.20 * max(0, min(1, value / 100)))
            }
            .frame(width: size * 0.20, height: size * 0.045)
        }
    }

    private func flash(_ m: PetMood, _ seconds: TimeInterval) {
        mood = m
        reactUntil = Date().addingTimeInterval(seconds)
    }

    /// 【v2.18.32】卡通化表情主体：圆润渐变脸 + 大眼睛(高光/瞳孔) + 腮红 + 立体阴影，
    /// 不再是简陋线条图标。cat=圆猫耳(带粉色内耳)，robot=天线 + 耳罩。
    private var face: some View {
        let c = themeColor
        let faceD = size * 0.82
        return ZStack {
            // 耳朵 / 天线（在脸后）
            if style == "cat" {
                catEars(c)
            } else {
                robotAntenna(c)
            }

            // 卡通圆脸：柔和渐变 + 立体高光 + 描边 + 投影
            Circle()
                .fill(LinearGradient(gradient: Gradient(colors: [
                    faceBase.opacity(0.98), faceBase.opacity(0.88)
                ]), startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: faceD, height: faceD)
                .overlay(
                    Circle().stroke(Color.white.opacity(0.75), lineWidth: max(1.2, size * 0.022))
                )
                .overlay(
                    // 顶部月牙高光，营造果冻质感
                    Ellipse()
                        .fill(Color.white.opacity(0.45))
                        .frame(width: faceD * 0.62, height: faceD * 0.30)
                        .offset(y: -faceD * 0.28)
                        .blur(radius: size * 0.02)
                )
                .shadow(color: c.opacity(0.45), radius: size * 0.12, y: size * 0.05)

            // 腮红（两侧，情绪兴奋/开心时更明显）
            HStack(spacing: faceD * 0.62) {
                blush(c)
                blush(c)
            }
            .offset(y: size * 0.10)

            // 大眼睛（带白底、瞳孔、高光）
            HStack(spacing: size * 0.15) {
                eye(left: true, c: c)
                eye(left: false, c: c)
            }
            .offset(y: -size * 0.035)

            mouth(c).offset(y: size * 0.16)

            if mood == .sleep {
                Text("z")
                    .font(.system(size: size * 0.17, weight: .heavy, design: .rounded))
                    .foregroundColor(c)
                    .offset(x: size * 0.29, y: -size * 0.30)
                Text("z")
                    .font(.system(size: size * 0.12, weight: .heavy, design: .rounded))
                    .foregroundColor(c.opacity(0.7))
                    .offset(x: size * 0.17, y: -size * 0.16)
            }
        }
    }

    /// 脸底色：cat 奶油白偏暖，robot 冰蓝偏冷；跟随主题色微调
    private var faceBase: Color {
        if style == "cat" {
            return Color(red: 1.0, green: 0.94, blue: 0.84)
        }
        return Color(red: 0.86, green: 0.96, blue: 1.0)
    }

    private func blush(_ c: Color) -> some View {
        Ellipse()
            .fill(Color.pink.opacity(mood == .excited || mood == .happy ? 0.55 : 0.32))
            .frame(width: size * 0.12, height: size * 0.07)
            .blur(radius: size * 0.01)
    }

    /// 圆润猫耳：外耳渐变 + 粉色内耳
    private func catEars(_ c: Color) -> some View {
        HStack(spacing: size * 0.52) {
            catEar(c, left: true)
            catEar(c, left: false)
        }
        .offset(y: -size * 0.42)
    }

    private func catEar(_ c: Color, left: Bool) -> some View {
        ZStack {
            PetEar()
                .fill(LinearGradient(gradient: Gradient(colors: [c, faceBase]),
                                     startPoint: .bottom, endPoint: .top))
                .frame(width: size * 0.26, height: size * 0.24)
            PetEar()
                .fill(Color.pink.opacity(0.75))
                .frame(width: size * 0.13, height: size * 0.12)
                .offset(y: size * 0.035)
        }
        .rotationEffect(.degrees(left ? -12 : 12))
    }

    /// 机器人天线：细杆 + 发光小球 + 两侧耳罩
    private func robotAntenna(_ c: Color) -> some View {
        VStack(spacing: 0) {
            Circle()
                .fill(c)
                .frame(width: size * 0.10, height: size * 0.10)
                .shadow(color: c, radius: size * 0.05)
            Rectangle().fill(c.opacity(0.8)).frame(width: size * 0.022, height: size * 0.12)
        }
        .offset(y: -size * 0.52)
        .overlay(
            HStack(spacing: size * 0.82) {
                RoundedRectangle(cornerRadius: size * 0.04)
                    .fill(c.opacity(0.7))
                    .frame(width: size * 0.10, height: size * 0.18)
                RoundedRectangle(cornerRadius: size * 0.04)
                    .fill(c.opacity(0.7))
                    .frame(width: size * 0.10, height: size * 0.18)
            }
            .offset(y: -size * 0.02)
        )
    }

    @ViewBuilder
    private func eye(left: Bool, c: Color) -> some View {
        let eyeD: CGFloat = mood == .sleep ? size * 0.16 :
                            mood == .surprised || mood == .startled ? size * 0.24 : size * 0.20
        switch mood {
        case .sleep:
            // 眯眯眼：弯弯的弧线（闭眼睡觉）
            Path { p in
                p.addArc(center: CGPoint(x: 0, y: size * 0.03), radius: size * 0.09,
                         startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
            }
            .stroke(c, style: StrokeStyle(lineWidth: max(2, size * 0.028), lineCap: .round))
            .frame(width: eyeD * 1.5, height: eyeD)
        default:
            // 卡通大眼睛：白色眼白 → 彩色虹膜 → 黑色瞳孔 → 双高光点
            ZStack {
                if mood == .excited || mood == .happy {
                    Circle()
                        .fill(c.opacity(0.25))
                        .frame(width: eyeD * 1.45, height: eyeD * 1.45)
                        .blur(radius: size * 0.03)
                }
                if blink {
                    Capsule().fill(c)
                        .frame(width: eyeD * 0.95, height: max(2.5, size * 0.03))
                } else {
                    Circle()
                        .fill(Color.white)
                        .frame(width: eyeD, height: eyeD)
                        .shadow(color: .black.opacity(0.18), radius: size * 0.015)
                    Circle()
                        .fill(LinearGradient(gradient: Gradient(colors: [c, c.opacity(0.55)]),
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: eyeD * 0.66, height: eyeD * 0.66)
                    Circle()
                        .fill(Color(red: 0.10, green: 0.13, blue: 0.20))
                        .frame(width: eyeD * (mood == .surprised ? 0.26 : 0.34),
                               height: eyeD * (mood == .surprised ? 0.26 : 0.34))
                    // 主高光（左上）+ 次高光（右下）
                    Circle().fill(Color.white)
                        .frame(width: eyeD * 0.22, height: eyeD * 0.22)
                        .offset(x: -eyeD * 0.16, y: -eyeD * 0.18)
                    Circle().fill(Color.white.opacity(0.75))
                        .frame(width: eyeD * 0.10, height: eyeD * 0.10)
                        .offset(x: eyeD * 0.18, y: eyeD * 0.16)
                }
            }
        }
    }

    @ViewBuilder
    private func mouth(_ c: Color) -> some View {
        switch mood {
        case .sleep:
            Capsule().fill(c.opacity(0.5)).frame(width: size * 0.07, height: size * 0.02)
        case .surprised, .startled:
            Circle().stroke(c.opacity(0.85), lineWidth: max(1.5, size * 0.022))
                .frame(width: size * 0.09, height: size * 0.11)
        case .excited:
            Path { p in
                p.addArc(center: CGPoint(x: 0, y: 0), radius: size * 0.10,
                         startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            }
            .stroke(c.opacity(0.9), lineWidth: max(1.5, size * 0.022))
            .frame(width: size * 0.22, height: size * 0.14)
        default:
            Path { p in
                p.addArc(center: CGPoint(x: 0, y: -size * 0.05), radius: size * 0.09,
                         startAngle: .degrees(15), endAngle: .degrees(165), clockwise: false)
            }
            .stroke(c.opacity(0.8), lineWidth: max(1.5, size * 0.02))
            .frame(width: size * 0.22, height: size * 0.10)
        }
    }
}

/// 猫耳用的三角（避免与 CompassView 里的 Triangle 重名）
private struct PetEar: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
