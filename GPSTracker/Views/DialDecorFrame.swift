import SwiftUI

/// 【v2.1.4】表盘外装饰框：参考图里两个表盘外围那圈彩色圆角矩形描边 + 四角/边中点小圆点。
/// 纯装饰、不吃点击事件（allowsHitTesting(false)），贴在表盘视图外层。
/// 颜色跟随皮肤主题色（参考图是粉紫渐变），支持开关。
struct DialDecorFrame: View {
    var side: CGFloat                 // 边框正方形边长（约等于表盘直径）
    var accent: Color                 // 主题色
    var enabled: Bool = true          // 开关
    var cornerRatio: CGFloat = 0.24   // 圆角比例

    private var corner: CGFloat { side * cornerRatio }

    var body: some View {
        Group {
            if enabled {
                ZStack {
                    // 渐变描边：主题色亮 → 粉 → 紫 → 主题色，营造参考图的彩色边框
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [accent,
                                         Color(red: 1.0, green: 0.36, blue: 0.55),
                                         Color(red: 0.62, green: 0.42, blue: 1.0),
                                         accent],
                                startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1.8
                        )
                        // 极淡外辉光，让描边在深色地图上更清楚
                        .background(
                            RoundedRectangle(cornerRadius: corner, style: .continuous)
                                .stroke(accent.opacity(0.18), lineWidth: 6)
                        )

                    // 四角 + 四边中点共 8 个"控制点"小圆点（参考图选中框样式）
                    ForEach(0..<8, id: \.self) { i in
                        let pt = point(at: i, side: side, corner: corner)
                        Circle()
                            .fill(dotColor(i))
                            .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 0.8))
                            .frame(width: 6.5, height: 6.5)
                            .position(x: pt.x, y: pt.y)
                    }
                }
                .frame(width: side, height: side)
                .allowsHitTesting(false)
            }
        }
    }

    /// 8 个控制点位置：四角 + 四边中点
    private func point(at i: Int, side: CGFloat, corner: CGFloat) -> CGPoint {
        let m: CGFloat = 3          // 离外边缘的余量
        let c = corner * 0.62       // 圆角上的点沿对角线内收
        switch i {
        case 0: return CGPoint(x: m + c, y: m + c)              // 左上
        case 1: return CGPoint(x: side / 2, y: m)               // 上中
        case 2: return CGPoint(x: side - m - c, y: m + c)       // 右上
        case 3: return CGPoint(x: side - m, y: side / 2)        // 右中
        case 4: return CGPoint(x: side - m - c, y: side - m - c)// 右下
        case 5: return CGPoint(x: side / 2, y: side - m)        // 下中
        case 6: return CGPoint(x: m + c, y: side - m - c)       // 左下
        default: return CGPoint(x: m, y: side / 2)              // 左中
        }
    }

    /// 控制点颜色：青 / 粉 / 黄 / 紫循环（参考图多彩点）
    private func dotColor(_ i: Int) -> Color {
        let colors: [Color] = [
            Color(red: 0.20, green: 0.85, blue: 1.0),   // 青
            Color(red: 1.0, green: 0.42, blue: 0.62),   // 粉
            Color(red: 1.0, green: 0.84, blue: 0.30),   // 黄
            Color(red: 0.62, green: 0.45, blue: 1.0)    // 紫
        ]
        return colors[i % colors.count]
    }
}
