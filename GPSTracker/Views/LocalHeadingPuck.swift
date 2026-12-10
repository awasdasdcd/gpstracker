import SwiftUI

/// 【v2.1.1】本机 GPS 驱动的地图车标箭头。
/// 完全由 CLLocationManager 的 heading 控制旋转，不依赖高德内部车标，
/// 保证"箭头一定跟随方向转动"。参考图：蓝色三角箭头 + 白色描边 + 蓝色光晕底盘。
struct LocalHeadingPuck: View {
    var heading: Double
    var size: CGFloat = 34

    /// 环形归一化，处理跨零
    private var angle: Double {
        guard heading.isFinite else { return 0 }
        var h = heading.truncatingRemainder(dividingBy: 360)
        if h < 0 { h += 360 }
        return h
    }

    var body: some View {
        ZStack {
            // 蓝色柔光底盘
            Circle()
                .fill(Color(red: 0.12, green: 0.52, blue: 0.95).opacity(0.28))
                .frame(width: size * 1.5, height: size * 1.5)
            Circle()
                .fill(Color.black.opacity(0.35))
                .frame(width: size, height: size)

            // 箭头（尖端朝上），随本机 heading 旋转
            ArrowShape()
                .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.70, blue: 1.0),
                                              Color(red: 0.10, green: 0.42, blue: 0.92)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(
                    ArrowShape()
                        .stroke(Color.white, lineWidth: 1.6)
                )
                .frame(width: size * 0.72, height: size * 0.82)
                // 【v2.11.7】移除视图层 0.12s 动画：航向已在 LocationService 以 30Hz
                // 环形平滑（自适应系数）处理，视图再叠动画会二次滞后、转手机发飘。
                // 这里直接跟随融合航向，保证箭头跟手、停稳不抖。
                .rotationEffect(.degrees(angle))
        }
        .shadow(color: .black.opacity(0.6), radius: 5, y: 2)
        .accessibilityLabel("本机车标方向 \(Int(angle)) 度")
    }
}

/// 经典导航箭头：尖端朝上，尾部内凹
private struct ArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to: CGPoint(x: w * 0.5, y: 0))              // 尖端
        p.addLine(to: CGPoint(x: w, y: h))                  // 右后角
        p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.72))     // 尾部内凹中点
        p.addLine(to: CGPoint(x: 0, y: h))                  // 左后角
        p.closeSubpath()
        return p
    }
}
