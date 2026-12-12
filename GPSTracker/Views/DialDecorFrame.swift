import SwiftUI

/// 【v2.1.4 / v2.17.2】表盘外装饰框：参考图里两个表盘外围那圈彩色圆角矩形描边 + 四角/边中点小圆点。
/// 纯装饰、不吃点击事件（allowsHitTesting(false)），贴在表盘视图外层。
/// 【v2.17.2】数据驱动：皮肤包带 dial_frame 图片则直接铺图；否则读 dial_frame.json 参数绘制；
///           都没有则用内置默认（主题色渐变 + 8 个多彩控制点）。
struct DialDecorFrame: View {
    var side: CGFloat                 // 边框正方形边长（约等于表盘直径）
    var accent: Color                 // 主题色（JSON 未指定颜色时的兜底）
    var enabled: Bool = true          // 开关
    var cornerRatio: CGFloat = 0.24   // 圆角比例（JSON 可覆盖）

    /// 自定义装饰框：图片优先，其次 JSON 参数，nil = 内置默认。
    private var customImage: UIImage? { DialFrameImage.image() }
    private var customSpec: DialFrameImage.FrameSpec? { DialFrameImage.spec() }

    private var corner: CGFloat { side * (customSpec?.corner ?? cornerRatio) }

    var body: some View {
        Group {
            if enabled {
                ZStack {
                    if let img = customImage {
                        // ① 皮肤自带装饰框图片：透明底方图，铺满边框区域
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(width: side, height: side)
                    } else if let spec = customSpec {
                        // ② 皮肤自带 JSON 参数：按参数矢量绘制
                        specFrame(spec)
                    } else {
                        // ③ 内置默认：主题色渐变描边 + 8 个多彩控制点
                        defaultFrame
                    }
                }
                .frame(width: side, height: side)
                .allowsHitTesting(false)
            }
        }
    }

    /// 内置默认框（原 v2.1.4 样式）
    private var defaultFrame: some View {
        ZStack {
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
                .background(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .stroke(accent.opacity(0.18), lineWidth: 6)
                )
            ForEach(0..<8, id: \.self) { i in
                let pt = point(at: i, side: side, corner: corner)
                Circle()
                    .fill(dotColor(i))
                    .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 0.8))
                    .frame(width: 6.5, height: 6.5)
                    .position(x: pt.x, y: pt.y)
            }
        }
    }

    /// 按 JSON 参数绘制的框
    @ViewBuilder
    private func specFrame(_ spec: DialFrameImage.FrameSpec) -> some View {
        let lineColor = spec.colorHex.flatMap { SafeColor.make($0, fallback: accent) } ?? accent
        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .stroke(lineColor, lineWidth: spec.width)
                .background(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .stroke(lineColor.opacity(spec.glow), lineWidth: spec.width * 3)
                )
            if spec.dots {
                ForEach(0..<8, id: \.self) { i in
                    let pt = point(at: i, side: side, corner: corner)
                    Circle()
                        .fill(specDotColor(spec, i))
                        .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 0.8))
                        .frame(width: 6.5, height: 6.5)
                        .position(x: pt.x, y: pt.y)
                }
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

    /// 默认控制点颜色：青 / 粉 / 黄 / 紫循环
    private func dotColor(_ i: Int) -> Color {
        let colors: [Color] = [
            Color(red: 0.20, green: 0.85, blue: 1.0),   // 青
            Color(red: 1.0, green: 0.42, blue: 0.62),   // 粉
            Color(red: 1.0, green: 0.84, blue: 0.30),   // 黄
            Color(red: 0.62, green: 0.45, blue: 1.0)    // 紫
        ]
        return colors[i % colors.count]
    }

    /// JSON 指定控制点颜色（缺省用默认多彩）
    private func specDotColor(_ spec: DialFrameImage.FrameSpec, _ i: Int) -> Color {
        if let hexes = spec.dotColors, !hexes.isEmpty {
            let h = hexes[i % hexes.count]
            return SafeColor.make(h, fallback: dotColor(i))
        }
        return dotColor(i)
    }
}
