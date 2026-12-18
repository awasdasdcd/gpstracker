//
//  PetFaceView.swift
//  GPSTracker
//
//  【v2.18.27】桌面宠物表情叠加层：会动的眼睛/嘴/腮红，情绪随车速与驾驶事件变化。
//  纯视觉层——只读 DynamicFxService 的事件与强度，绝不修改 LocationService 的速度/静止判定。
//  情绪映射：静止打盹 / 起步惊喜 / 加速发光 / 超速惊讶 / 急刹惊吓。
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

/// 宠物表情视图：叠在车速盘中心，尺寸由外部给定。
/// - fx: 动态事件源（速度强度 + 起步/急刹/超速脉冲）
/// - speed: 当前车速（用于静止/低速判断）
/// - size: 表情整体边长
/// - accent: 主题色（眼睛高光/腮红跟随皮肤）
/// - style: 宠物样式（cat 猫耳 / robot 机器人，默认 robot 蓝眼）
struct PetFaceView: View {
    @ObservedObject var fx: DynamicFxService
    let speed: Double
    let size: CGFloat
    var accent: Color = Color(red: 0.13, green: 0.78, blue: 0.84)
    var style: String = "robot"

    @State private var blink: Bool = false
    @State private var mood: PetMood = .idle
    @State private var reactUntil: Date = .distantPast
    @State private var nextBlinkAt: Date = .distantPast
    @State private var lastLaunch = 0
    @State private var lastBrake = 0
    @State private var lastOver = 0

    private let timer = Timer.publish(every: 0.12, on: .main, in: .common).autoconnect()

    var body: some View {
        face
            .frame(width: size, height: size)
            // 事件脉冲驱动瞬时情绪（起步/急刹/超速）
            .onChange(of: fx.launchPulse) { v in
                if v != lastLaunch { lastLaunch = v; flash(.happy, 1.6) }
            }
            .onChange(of: fx.brakePulse) { v in
                if v != lastBrake { lastBrake = v; flash(.startled, 1.2) }
            }
            .onChange(of: fx.overspeedPulse) { v in
                if v != lastOver { lastOver = v; flash(.surprised, 2.0) }
            }
            // 节拍器：刷新基础情绪 + 随机眨眼
            .onReceive(timer) { now in
                let base: PetMood =
                    speed < 0.8 ? .sleep :
                    fx.speedIntensity > 0.62 ? .excited :
                    speed > 4 ? .happy : .idle
                let target = now < reactUntil ? mood : base
                if target != mood { mood = target }
                // 眨眼睛：到点闪一下，随机安排下次（打盹/平静时）
                if now >= nextBlinkAt {
                    if mood == .sleep || mood == .idle {
                        blink.toggle()
                        nextBlinkAt = now.addingTimeInterval(blink ? 0.12 : Double.random(in: 2.5...5.0))
                    } else if blink {
                        blink = false
                    }
                }
            }
            .animation(.easeInOut(duration: 0.2), value: mood)
            .allowsHitTesting(false)
    }

    private func flash(_ m: PetMood, _ seconds: TimeInterval) {
        mood = m
        reactUntil = Date().addingTimeInterval(seconds)
    }

    /// 表情主体：眼睛 + 嘴，style=cat 时加尖耳。
    private var face: some View {
        ZStack {
            if style == "cat" { catEars }
            Circle()
                .fill(Color.black.opacity(0.30))
                .overlay(Circle().stroke(accent.opacity(0.35), lineWidth: 1.2))

            HStack(spacing: size * 0.14) {
                eye(left: true)
                eye(left: false)
            }
            .offset(y: -size * 0.04)

            mouth.offset(y: size * 0.17)

            if mood == .sleep {
                Text("z")
                    .font(.system(size: size * 0.16, weight: .bold, design: .rounded))
                    .foregroundColor(accent.opacity(0.75))
                    .offset(x: size * 0.27, y: -size * 0.30)
            }
        }
    }

    private var catEars: some View {
        HStack(spacing: size * 0.5) {
            PetEar().fill(accent.opacity(0.5)).frame(width: size * 0.22, height: size * 0.20)
            PetEar().fill(accent.opacity(0.5)).frame(width: size * 0.22, height: size * 0.20)
        }
        .offset(y: -size * 0.46)
    }

    @ViewBuilder
    private func eye(left: Bool) -> some View {
        let eyeW = size * 0.17
        let eyeH: CGFloat = mood == .sleep ? size * 0.035 :
                            mood == .startled ? size * 0.06 :
                            mood == .surprised ? size * 0.28 : size * 0.22
        switch mood {
        case .sleep:
            Capsule()
                .fill(accent.opacity(0.85))
                .frame(width: eyeW, height: max(2, eyeH))
        case .startled:
            Circle()
                .fill(Color.white.opacity(0.9))
                .frame(width: eyeH, height: eyeH)
        default:
            ZStack {
                if mood == .excited || mood == .happy {
                    Ellipse()
                        .fill(accent.opacity(0.28))
                        .frame(width: eyeW * 1.5, height: eyeH * 1.5)
                        .blur(radius: size * 0.03)
                }
                Ellipse()
                    .fill(LinearGradient(gradient: Gradient(colors: [accent, accent.opacity(0.55)]),
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: eyeW, height: eyeH)
                    .overlay(Ellipse().stroke(Color.white.opacity(0.25), lineWidth: 0.8))
                if !blink {
                    Circle().fill(Color.white)
                        .frame(width: eyeW * 0.34, height: eyeW * 0.34)
                        .offset(x: -eyeW * 0.16, y: -eyeH * 0.18)
                    Circle().fill(Color.white.opacity(0.6))
                        .frame(width: eyeW * 0.16, height: eyeW * 0.16)
                        .offset(x: eyeW * 0.20, y: eyeH * 0.18)
                }
                Circle()
                    .fill(Color.black.opacity(mood == .excited ? 0.35 : 0.62))
                    .frame(width: eyeW * (mood == .surprised ? 0.20 : 0.32),
                           height: eyeW * (mood == .surprised ? 0.20 : 0.32))
                    .offset(y: eyeH * 0.06)
            }
        }
    }

    @ViewBuilder
    private var mouth: some View {
        switch mood {
        case .sleep:
            Capsule().fill(accent.opacity(0.5)).frame(width: size * 0.07, height: size * 0.02)
        case .surprised, .startled:
            Circle().stroke(accent.opacity(0.85), lineWidth: max(1.5, size * 0.022))
                .frame(width: size * 0.09, height: size * 0.11)
        case .excited:
            Path { p in
                p.addArc(center: CGPoint(x: 0, y: 0), radius: size * 0.10,
                         startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            }
            .stroke(accent.opacity(0.9), lineWidth: max(1.5, size * 0.022))
            .frame(width: size * 0.22, height: size * 0.14)
        default:
            Path { p in
                p.addArc(center: CGPoint(x: 0, y: -size * 0.05), radius: size * 0.09,
                         startAngle: .degrees(15), endAngle: .degrees(165), clockwise: false)
            }
            .stroke(accent.opacity(0.8), lineWidth: max(1.5, size * 0.02))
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
