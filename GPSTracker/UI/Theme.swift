import SwiftUI

enum Theme {
    static let bg       = Color(red: 0.035, green: 0.043, blue: 0.063)
    static let bgDeep   = Color(red: 0.015, green: 0.020, blue: 0.031)
    static let panel    = Color(red: 0.075, green: 0.090, blue: 0.125)
    static let stroke   = Color(white: 1.0).opacity(0.08)

    static let text     = Color(white: 0.98)
    static let textDim  = Color(white: 0.60)
    static let textFaint = Color(white: 0.38)

    /// 原版配色（照原盘抓的色值）
    static let tabActive   = Color(red: 0.17, green: 0.48, blue: 0.96)   // 选中蓝
    static let tabIdle     = Color(white: 0.60)                          // 未选中灰
    static let dialBezel   = Color(white: 0.145)                         // 表盘外圈灰
    static let dialHand    = Color(red: 0.93, green: 0.24, blue: 0.28)   // 红色指针
    static let dialTop     = Color(white: 0.62)                          // 单位 km/h
    static let dialNum     = Color(white: 0.93)
    static let arcYellow   = Color(red: 0.85, green: 0.66, blue: 0.06)
    static let arcGreen    = Color(red: 0.30, green: 0.78, blue: 0.45)
    static let batteryArc  = Color(red: 0.93, green: 0.26, blue: 0.30)
    static let cardBg      = Color(white: 0.10)

    static let cyan     = Color(red: 0.25, green: 0.85, blue: 1.00)
    static let blue     = Color(red: 0.30, green: 0.55, blue: 1.00)
    static let purple   = Color(red: 0.62, green: 0.42, blue: 1.00)
    static let red      = Color(red: 1.00, green: 0.32, blue: 0.33)
    static let orange   = Color(red: 1.00, green: 0.62, blue: 0.22)
    static let green    = Color(red: 0.32, green: 0.92, blue: 0.58)

    /// 速度弧的渐变（低速青 → 高速红）
    static var speedGradient: LinearGradient {
        LinearGradient(
            colors: [cyan, blue, purple, red],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: 1.0
        )
    }
}

/// 通用面板背景
struct PanelBackground: ViewModifier {
    var radius: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
                    // 【v2.17.2 修复】描边 overlay 默认会拦截触摸，吃掉 panel 内
                    // Picker/Toggle/Slider 的点击（segmented 切换不了的根因）。
                    .allowsHitTesting(false)
            )
    }
}

extension View {
    func panel(radius: CGFloat = 18) -> some View {
        modifier(PanelBackground(radius: radius))
    }
}
