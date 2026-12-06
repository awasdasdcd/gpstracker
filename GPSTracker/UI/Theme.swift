import SwiftUI

enum Theme {
    static let bg       = Color(red: 0.035, green: 0.043, blue: 0.063)
    static let bgDeep   = Color(red: 0.015, green: 0.020, blue: 0.031)
    static let panel    = Color(red: 0.075, green: 0.090, blue: 0.125)
    static let stroke   = Color(white: 1.0).opacity(0.08)

    static let text     = Color(white: 0.98)
    static let textDim  = Color(white: 0.60)
    static let textFaint = Color(white: 0.38)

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
            )
    }
}

extension View {
    func panel(radius: CGFloat = 18) -> some View {
        modifier(PanelBackground(radius: radius))
    }
}
