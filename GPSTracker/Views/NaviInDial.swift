import SwiftUI

/// 【v2.1.7】表盘内嵌导航引导（参考高德车机大屏/参考图）
/// 在车速盘上半区叠加：转向箭头 + 距下个转向距离 + 当前道路名。
/// 纯 SwiftUI 绘制，不依赖高德原生面板，跟随皮肤主题色。
struct NaviInDial: View {
    var turnType: Int
    var turnDistance: Int
    var roadName: String
    var remainText: String
    var accent: Color
    var radius: CGFloat

    /// 高德 AMapNaviTurnType 常见值 → SF Symbol
    private var turnIcon: String {
        switch turnType {
        case 0:  return "arrow.up"                    // 直行/无
        case 1:  return "arrow.turn.right.up"          // 右转
        case 2:  return "arrow.turn.left.up"           // 左转
        case 3:  return "arrow.uturn.right"            // 掉头
        case 4:  return "arrow.uturn.left"
        case 5, 6: return "arrow.turn.right.down"      // 右后/左后
        case 7:  return "arrow.turn.left.down"
        case 10: return "arrow.up.right"               // 靠右
        case 11: return "arrow.up.left"                // 靠左
        case 16: return "flag.fill"                    // 到达
        default: return "arrow.up"
        }
    }

    private var distanceText: String {
        if turnDistance >= 1000 {
            return String(format: "%.1f", Double(turnDistance) / 1000.0)
        }
        return "\(max(0, turnDistance))"
    }
    private var distanceUnit: String { turnDistance >= 1000 ? "km" : "m" }

    var body: some View {
        VStack(spacing: radius * 0.02) {
            // 转向箭头
            Image(systemName: turnIcon)
                .font(.system(size: radius * 0.30, weight: .heavy))
                .foregroundColor(accent)
                .shadow(color: accent.opacity(0.7), radius: radius * 0.09)
            // 距离 + 单位
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(distanceText)
                    .font(.system(size: radius * 0.24, weight: .bold))
                    .monospacedDigit()
                Text(distanceUnit)
                    .font(.system(size: radius * 0.11, weight: .semibold))
            }
            .foregroundColor(.white)
            // 当前道路名 + 全程剩余（贴合车机大屏）
            if !roadName.isEmpty || !remainText.isEmpty {
                HStack(spacing: radius * 0.02) {
                    if !roadName.isEmpty {
                        Text(roadName).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    if !remainText.isEmpty {
                        Text(remainText).foregroundColor(accent.opacity(0.85))
                    }
                }
                .font(.system(size: radius * 0.09, weight: .medium))
                .foregroundColor(.white.opacity(0.75))
            }
        }
        .frame(width: radius * 1.05)
        .padding(.vertical, radius * 0.05)
        .background(
            RoundedRectangle(cornerRadius: radius * 0.12)
                .fill(Color.black.opacity(0.42))
                .overlay(RoundedRectangle(cornerRadius: radius * 0.12)
                    .stroke(accent.opacity(0.35), lineWidth: 0.8))
        )
        .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
        .allowsHitTesting(false)
    }
}
