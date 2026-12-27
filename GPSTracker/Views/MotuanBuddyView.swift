//
//  MotuanBuddyView.swift
//  GPSTracker
//
//  【v2.18.54】虚拟 Motuan 车载伙伴（软件版，受立创开源 Motuan 车载机器人启发）。
//  - 随真实驾驶行为歪头/俯仰/瞪眼/惊呼，随音乐播放节拍弹跳律动。
//  - 配色跟随当前可爱皮肤主题（橘猫奶油 / 水豚青草 / 兔子蜜桃）+ 经典 Motuan 蓝白。
//  - 透明底、尺寸小巧、默认关闭，固定在速度卡下方一角，绝不遮挡地图开窗与导航。
//  - 点击摸头互动；纯视觉层，只读 MotuanBuddyService，不改任何测速逻辑。
//

import SwiftUI

struct MotuanBuddyView: View {
    @ObservedObject private var buddy = MotuanBuddyService.shared
    @EnvironmentObject var settings: AppSettings
    var size: CGFloat = 78
    var showBubble: Bool = true

    @State private var blink = false
    @State private var pokeScale: CGFloat = 1.0
    private let grooveTimer = Timer.publish(every: 0.16, on: .main, in: .common).autoconnect()
    private let blinkTimer = Timer.publish(every: 3.6, on: .main, in: .common).autoconnect()

    /// 主题色：跟随当前可爱皮肤；未开启可爱皮肤时用经典 Motuan 蓝
    private var accent: Color {
        guard settings.cuteSkinEnabled else {
            return Color(red: 0.20, green: 0.72, blue: 0.92)
        }
        switch settings.cuteSkinStyle {
        case .catCream:   return Color(red: 1.00, green: 0.62, blue: 0.26)
        case .capyGrass:  return Color(red: 0.52, green: 0.76, blue: 0.32)
        case .bunnyPeach: return Color(red: 0.99, green: 0.52, blue: 0.66)
        }
    }
    /// 脸底色
    private var faceBase: Color {
        guard settings.cuteSkinEnabled else {
            return Color(red: 0.88, green: 0.96, blue: 1.0)
        }
        switch settings.cuteSkinStyle {
        case .catCream:   return Color(red: 1.00, green: 0.94, blue: 0.84)
        case .capyGrass:  return Color(red: 0.95, green: 0.98, blue: 0.86)
        case .bunnyPeach: return Color(red: 1.00, green: 0.93, blue: 0.95)
        }
    }
    /// 耳朵样式：跟随可爱主题（猫耳/水豚圆耳/兔长耳），经典为机器人天线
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

    var body: some View {
        ZStack(alignment: .top) {
            robot
                .frame(width: size, height: size)
                // 左右转歪头 + 加减速俯仰
                .rotationEffect(.degrees(buddy.state.headTilt), anchor: .bottom)
                .rotation3DEffect(.degrees(buddy.state.bodyPitch), axis: (x: 1, y: 0, z: 0))
                // 音乐律动弹跳 + 点击弹一下
                .scaleEffect(pokeScale * (1 + buddy.musicPulse * 0.07))
                .offset(y: -buddy.musicPulse * size * 0.10)
                .animation(.easeInOut(duration: 0.22), value: buddy.state)
                .animation(.easeOut(duration: 0.12), value: buddy.musicPulse)

            // 律动模式音符
            if buddy.musicGroove {
                Text("♪")
                    .font(.system(size: size * 0.22, weight: .bold))
                    .foregroundColor(accent)
                    .offset(x: size * 0.38, y: -size * 0.34 - buddy.musicPulse * 5)
                    .opacity(0.55 + buddy.musicPulse * 0.45)
            }

            // 气泡台词（仅 3 秒内显示，自动淡出）
            if showBubble, Date().timeIntervalSince(buddy.bubbleStamp) < 3.0 {
                Text(buddy.bubble)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(Color(red: 0.15, green: 0.20, blue: 0.26))
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.94))
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                    .offset(y: -size * 0.62)
                    .allowsHitTesting(false)
            }
        }
        .onReceive(grooveTimer) { _ in buddy.grooveTick() }
        .onReceive(blinkTimer) { _ in
            blink = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) { blink = false }
        }
        .onTapGesture {
            buddy.poke()
            pokeScale = 1.14
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { pokeScale = 1.0 }
        }
    }

    private var robot: some View {
        let c = accent
        let faceD = size * 0.80
        return ZStack {
            // 耳朵 / 天线
            ears(c)

            // 圆脸
            Circle()
                .fill(LinearGradient(gradient: Gradient(colors: [faceBase, faceBase.opacity(0.90)]),
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: faceD, height: faceD)
                .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: max(1.2, size * 0.022)))
                .overlay(
                    Ellipse().fill(Color.white.opacity(0.45))
                        .frame(width: faceD * 0.58, height: faceD * 0.26)
                        .offset(y: -faceD * 0.27)
                        .blur(radius: size * 0.02)
                )
                .shadow(color: c.opacity(alarmed ? 0.75 : 0.42), radius: size * 0.13, y: size * 0.05)

            // 腮红
            HStack(spacing: faceD * 0.60) {
                Ellipse().fill(Color.pink.opacity(0.42))
                    .frame(width: size * 0.11, height: size * 0.065).blur(radius: size * 0.01)
                Ellipse().fill(Color.pink.opacity(0.42))
                    .frame(width: size * 0.11, height: size * 0.065).blur(radius: size * 0.01)
            }
            .offset(y: size * 0.09)

            // 眼睛（急刹/急转瞪大）
            HStack(spacing: size * 0.145) {
                eye(c)
                eye(c)
            }
            .offset(y: -size * 0.03)

            // 嘴巴
            mouth(c).offset(y: size * 0.15)
        }
    }

    @ViewBuilder
    private func ears(_ c: Color) -> some View {
        switch earKind {
        case "cat":
            HStack(spacing: size * 0.48) {
                earTri(c).rotationEffect(.degrees(-14))
                earTri(c).rotationEffect(.degrees(14))
            }
            .offset(y: -size * 0.40)
        case "bunny":
            HStack(spacing: size * 0.34) {
                Capsule().fill(faceBase)
                    .overlay(Capsule().stroke(Color.white.opacity(0.8), lineWidth: 1))
                    .frame(width: size * 0.13, height: size * 0.34)
                    .overlay(Capsule().fill(Color.pink.opacity(0.55))
                        .frame(width: size * 0.06, height: size * 0.22))
                    .rotationEffect(.degrees(-8))
                Capsule().fill(faceBase)
                    .overlay(Capsule().stroke(Color.white.opacity(0.8), lineWidth: 1))
                    .frame(width: size * 0.13, height: size * 0.34)
                    .overlay(Capsule().fill(Color.pink.opacity(0.55))
                        .frame(width: size * 0.06, height: size * 0.22))
                    .rotationEffect(.degrees(8))
            }
            .offset(y: -size * 0.46)
        case "bear":
            HStack(spacing: size * 0.54) {
                Circle().fill(c).frame(width: size * 0.22, height: size * 0.22)
                Circle().fill(c).frame(width: size * 0.22, height: size * 0.22)
            }
            .offset(y: -size * 0.35)
        default:
            VStack(spacing: 0) {
                Circle().fill(c).frame(width: size * 0.10, height: size * 0.10)
                    .shadow(color: c, radius: size * 0.05)
                Rectangle().fill(c.opacity(0.8)).frame(width: size * 0.022, height: size * 0.11)
            }
            .offset(y: -size * 0.50)
            .overlay(
                HStack(spacing: size * 0.78) {
                    RoundedRectangle(cornerRadius: size * 0.04).fill(c.opacity(0.7))
                        .frame(width: size * 0.09, height: size * 0.17)
                    RoundedRectangle(cornerRadius: size * 0.04).fill(c.opacity(0.7))
                        .frame(width: size * 0.09, height: size * 0.17)
                }.offset(y: -size * 0.02)
            )
        }
    }

    private func earTri(_ c: Color) -> some View {
        ZStack {
            MotuanEarShape()
                .fill(LinearGradient(gradient: Gradient(colors: [c, faceBase]),
                                     startPoint: .bottom, endPoint: .top))
                .frame(width: size * 0.25, height: size * 0.23)
            MotuanEarShape()
                .fill(Color.pink.opacity(0.72))
                .frame(width: size * 0.12, height: size * 0.11)
                .offset(y: size * 0.035)
        }
    }

    private func eye(_ c: Color) -> some View {
        let eyeD: CGFloat = alarmed ? size * 0.225 : size * 0.19
        return ZStack {
            if blink {
                Capsule().fill(c).frame(width: eyeD * 0.95, height: max(2, size * 0.028))
            } else {
                Circle().fill(Color.white).frame(width: eyeD, height: eyeD)
                Circle().fill(c).frame(width: eyeD * 0.66, height: eyeD * 0.66)
                Circle().fill(Color(red: 0.10, green: 0.13, blue: 0.20))
                    .frame(width: eyeD * (alarmed ? 0.22 : 0.34), height: eyeD * (alarmed ? 0.22 : 0.34))
                Circle().fill(Color.white)
                    .frame(width: eyeD * 0.22, height: eyeD * 0.22)
                    .offset(x: -eyeD * 0.16, y: -eyeD * 0.18)
            }
        }
    }

    @ViewBuilder
    private func mouth(_ c: Color) -> some View {
        if alarmed {
            Circle().stroke(c.opacity(0.9), lineWidth: max(1.5, size * 0.022))
                .frame(width: size * 0.09, height: size * 0.11)
        } else {
            Path { p in
                p.addArc(center: CGPoint(x: 0, y: -size * 0.05), radius: size * 0.085,
                         startAngle: .degrees(15), endAngle: .degrees(165), clockwise: false)
            }
            .stroke(c.opacity(0.85), lineWidth: max(1.5, size * 0.02))
            .frame(width: size * 0.20, height: size * 0.09)
        }
    }
}

private struct MotuanEarShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
