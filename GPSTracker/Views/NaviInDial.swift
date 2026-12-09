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
        VStack(spacing: radius * 0.01) {
            // 【v2.1.8】转向箭头放大：去掉深色圆角边框（原来黑底+描边会遮挡、显小），
            // 仅用双层阴影保证在花哨表盘上依然清晰——一层黑影压底、一层主题色辉光。
            Image(systemName: turnIcon)
                .font(.system(size: radius * 0.44, weight: .heavy))
                .foregroundColor(accent)
                .shadow(color: .black.opacity(0.95), radius: 3, x: 0, y: 1)
                .shadow(color: accent.opacity(0.85), radius: radius * 0.14)
            // 距离 + 单位（同步放大，数字更醒目）
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(distanceText)
                    .font(.system(size: radius * 0.30, weight: .heavy))
                    .monospacedDigit()
                Text(distanceUnit)
                    .font(.system(size: radius * 0.13, weight: .semibold))
            }
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.95), radius: 3, y: 1)
            // 当前道路名 + 全程剩余（贴合车机大屏）
            if !roadName.isEmpty || !remainText.isEmpty {
                HStack(spacing: radius * 0.02) {
                    if !roadName.isEmpty {
                        Text(roadName).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    if !remainText.isEmpty {
                        Text(remainText).foregroundColor(accent.opacity(0.9))
                    }
                }
                .font(.system(size: radius * 0.10, weight: .medium))
                .foregroundColor(.white.opacity(0.85))
                .shadow(color: .black.opacity(0.9), radius: 2, y: 1)
            }
        }
        .frame(width: radius * 1.15)
        .allowsHitTesting(false)
    }
}
