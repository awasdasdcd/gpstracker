import SwiftUI

/// 【v2.1.1】本机 GPS 驱动的地图车标。
/// 【v2.15.0】默认显示内置火箭图标 / 玩家上传图片（PuckIconManager），
/// 图标随 heading 旋转（可在设置里关闭，自定义头像默认不转）；无图时回退原蓝色三角箭头。
struct LocalHeadingPuck: View {
    var heading: Double
    var size: CGFloat = 34
    @ObservedObject private var puck = PuckIconManager.shared

    /// 环形归一化，处理跨零
    private var angle: Double {
        guard heading.isFinite else { return 0 }
        var h = heading.truncatingRemainder(dividingBy: 360)
        if h < 0 { h += 360 }
        return h
    }

    var body: some View {
        ZStack {
            if let img = puck.currentImage {
                // 柔光底盘：让图标在深浅地图上都清晰
                Circle()
                    .fill(Color(red: 0.12, green: 0.52, blue: 0.95).opacity(0.22))
                    .frame(width: size * 1.5, height: size * 1.5)
                // 火箭 / 玩家贴图：等比铺满圆形图标区域
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 1.24, height: size * 1.24)
                    // 航向已在 LocationService 以 30Hz 环形平滑，视图不再叠动画，直接跟随避免二次滞后
                    .rotationEffect(.degrees(puck.rotateWithHeading ? angle : 0))
            } else {
                // 兜底：无内置图、无自定义图时显示原三角箭头
                Circle()
                    .fill(Color(red: 0.12, green: 0.52, blue: 0.95).opacity(0.28))
                    .frame(width: size * 1.5, height: size * 1.5)
                Circle()
                    .fill(Color.black.opacity(0.35))
                    .frame(width: size, height: size)
                ArrowShape()
                    .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.70, blue: 1.0),
                                                  Color(red: 0.10, green: 0.42, blue: 0.92)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(ArrowShape().stroke(Color.white, lineWidth: 1.6))
                    .frame(width: size * 0.72, height: size * 0.82)
                    .rotationEffect(.degrees(angle))
            }
        }
        .shadow(color: .black.opacity(0.6), radius: 5, y: 2)
        .accessibilityLabel("本机车标方向 \(Int(angle)) 度")
    }
}

/// 经典导航箭头：尖端朝上，尾部内凹（兜底用）
private struct ArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to: CGPoint(x: w * 0.5, y: 0))
        p.addLine(to: CGPoint(x: w, y: h))
        p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.72))
        p.addLine(to: CGPoint(x: 0, y: h))
        p.closeSubpath()
        return p
    }
}
