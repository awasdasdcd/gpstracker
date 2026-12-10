import SwiftUI

/// 【v2.8.0】红蓝掌机·Joy-Con 专属「深色游戏氛围层」。
/// 复刻换肤台 app_17kned0tj1h?skin=set_console 预览图的第①层氛围 + 游戏 HUD：
///   - 铺满整屏的深蓝黑 wash（半透明，真实高德地图从底下透出但被压暗）
///   - 细网格 + 左蓝(#00b8e6)右红(#ff3c28)光斑 + 暗角
///   - 顶部像素游戏 HUD：旋转金币 + 分数 + LV.3 徽章
///   - 底部左右手柄能量条 + 漂浮金币 + 跑动小人（马里奥风）
/// 全部 SwiftUI Canvas 绘制，无图片依赖；整体 allowsHitTesting(false) 不挡地图/双盘交互。
struct ConsoleGameLayer: View {
    var size: CGSize
    /// 深色氛围强度 0...1（1=完全按参考深色，0=几乎全透露出真实地图）
    var intensity: CGFloat = 1.0

    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }

    var body: some View {
        ZStack {
            // 1) 深色氛围底：对角渐变深蓝黑，半透明盖在真实地图上（地图透出变暗）
            LinearGradient(colors: [C("#11141d"), C("#07080d")],
                           startPoint: .topLeading, endPoint: .bottomLeading)
                .opacity(0.72 * intensity)

            // 2) 细网格（console deco:grid）
            gridLayer.opacity(0.55 * intensity)

            // 3) 左蓝右红光斑
            spot(x: 0.14, color: C("#00b8e6"), op: 0.22 * intensity)
            spot(x: 0.86, color: C("#ff3c28"), op: 0.20 * intensity)

            // 4) 四边暗角
            vignette.opacity(0.65 * intensity)

            // 5) 顶部像素游戏 HUD（金币 + 分数 + LV.3）
            hudLayer.opacity(intensity)

            // 6) 底部能量条 + 金币 + 跑动小人
            groundLayer.opacity(intensity)
        }
        .frame(width: w, height: h)
        .allowsHitTesting(false)
    }

    // MARK: - 网格
    private var gridLayer: some View {
        Canvas { ctx, s in
            let step = max(30, s.width / 22)
            var path = Path()
            var x: CGFloat = step / 2
            while x < s.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: s.height))
                x += step
            }
            var y: CGFloat = step / 2
            while y < s.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: s.width, y: y))
                y += step
            }
            ctx.stroke(path, with: .color(C("#7fa8c8").opacity(0.10)), lineWidth: 1)
        }
    }

    // MARK: - 光斑
    private func spot(x: CGFloat, color: Color, op: Double) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(op), color.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: w * 0.30))
            .frame(width: w * 0.60, height: w * 0.60)
            .position(x: w * x, y: h * 0.48)
    }

    // MARK: - 暗角
    private var vignette: some View {
        RadialGradient(colors: [Color.clear, Color.black.opacity(0.55)],
                       center: .center, startRadius: min(w, h) * 0.25,
                       endRadius: max(w, h) * 0.72)
    }

    // MARK: - 顶部 HUD（左上角：金币 + 分数 0128 + LV.3 徽章）
    private var hudLayer: some View {
        let scale = min(w, h) / 393.0
        return HStack(spacing: 6 * scale) {
            coinView(r: 8.6 * scale)
            Text("0128")
                .font(.system(size: 13.5 * scale, weight: .heavy, design: .monospaced))
                .foregroundColor(C("#ffd23a"))
                .shadow(color: .black.opacity(0.6), radius: 1, x: 0, y: 1)
            Text("LV.3")
                .font(.system(size: 9.5 * scale, weight: .heavy, design: .monospaced))
                .foregroundColor(C("#8fe9ff"))
                .padding(.horizontal, 7 * scale)
                .padding(.vertical, 3 * scale)
                .background(C("#19c3e8").opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 8 * scale)
                    .stroke(C("#19c3e8"), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8 * scale))
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .padding(EdgeInsets(top: 16 * scale, leading: 22 * scale, bottom: 0, trailing: 0))
    }

    // MARK: - 金币（旋转的像素金币）
    private func coinView(r: CGFloat) -> some View {
        ZStack {
            Circle().stroke(C("#ffe98a").opacity(0.45), lineWidth: 1)
                .frame(width: r * 2, height: r * 2)
            Circle().fill(C("#ffd23a"))
                .overlay(Circle().stroke(C("#a8780a"), lineWidth: 1.2))
                .frame(width: r * 1.68, height: r * 1.68)
            Circle().fill(C("#f5b820")).frame(width: r * 1.14, height: r * 1.14)
            RoundedRectangle(cornerRadius: 1).fill(C("#fff3b0"))
                .frame(width: r * 0.3, height: r * 0.3)
            Circle().fill(Color.white.opacity(0.75))
                .frame(width: r * 0.3, height: r * 0.3)
                .offset(x: -r * 0.5, y: -r * 0.55)
        }
    }

    // MARK: - 底部地面能量条 + 金币 + 跑动小人
    private var groundLayer: some View {
        let scale = min(w, h) / 393.0
        let gy = h - 62 * scale          // 地面条 y（画布 320/393）
        return ZStack {
            // 左青蓝能量条
            energyBar(x: 6 * scale, y: gy, width: 140 * scale,
                      color: C("#19c3e8"), deep: C("#0a2230"))
            // 右红色能量条
            energyBar(x: w - 146 * scale, y: gy, width: 140 * scale,
                      color: C("#ff3c28"), deep: C("#2c0d0a"))
            // 漂浮金币（左下2 + 右下2）
            coinView(r: 7 * scale).position(x: 36 * scale, y: gy - 14 * scale)
            coinView(r: 7.5 * scale).position(x: 110 * scale, y: gy - 20 * scale)
            coinView(r: 7.5 * scale).position(x: w - 110 * scale, y: gy - 20 * scale)
            coinView(r: 7 * scale).position(x: w - 36 * scale, y: gy - 14 * scale)
            // 跑动小人（左右青/红主将 + 黄小兵）
            runner(x: 78 * scale, y: gy, color: C("#19c3e8"), deep: C("#0a5a72"), s: 0.9 * scale)
            runner(x: w - 78 * scale, y: gy, color: C("#ff3c28"), deep: C("#8a1a10"), s: 0.9 * scale)
            runner(x: 26 * scale, y: gy, color: C("#ffd23a"), deep: C("#a8780a"), s: 0.64 * scale)
            runner(x: w - 26 * scale, y: gy, color: C("#ffd23a"), deep: C("#a8780a"), s: 0.64 * scale)
        }
    }

    private func energyBar(x: CGFloat, y: CGFloat, width: CGFloat,
                           color: Color, deep: Color) -> some View {
        let hgt: CGFloat = 5
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: hgt / 2).fill(deep.opacity(0.7))
            RoundedRectangle(cornerRadius: hgt / 2).fill(color.opacity(0.9))
                .frame(width: width * 0.82)
            // 格纹刻度
            Canvas { ctx, s in
                var p = Path()
                var x: CGFloat = 0
                while x < s.width {
                    p.move(to: CGPoint(x: x, y: 0))
                    p.addLine(to: CGPoint(x: x, y: s.height))
                    x += 9
                }
                ctx.stroke(p, with: .color(.white.opacity(0.28)), lineWidth: 1)
            }
        }
        .frame(width: width, height: hgt)
        .position(x: x + width / 2, y: y)
    }

    /// 像素小人（头 + 身体 + 帽），静态绘制（省电；换肤台用 SMIL 走动）
    private func runner(x: CGFloat, y: CGFloat, color: Color, deep: Color, s: CGFloat) -> some View {
        ZStack {
            // 帽子
            RoundedRectangle(cornerRadius: 2).fill(deep)
                .frame(width: 12 * s, height: 4 * s).offset(y: -13 * s)
            RoundedRectangle(cornerRadius: 1).fill(color)
                .frame(width: 8 * s, height: 2 * s).offset(y: -13 * s)
            // 头
            Circle().fill(C("#f4c9a0")).frame(width: 7 * s, height: 7 * s).offset(y: -8 * s)
            // 身体
            RoundedRectangle(cornerRadius: 2).fill(color)
                .frame(width: 10 * s, height: 9 * s).offset(y: 0)
            // 腿
            HStack(spacing: 2 * s) {
                RoundedRectangle(cornerRadius: 1).fill(deep).frame(width: 3 * s, height: 5 * s)
                RoundedRectangle(cornerRadius: 1).fill(deep).frame(width: 3 * s, height: 5 * s)
            }.offset(y: 7 * s)
        }
        .position(x: x, y: y - 6 * s)
    }

    private func C(_ hex: String) -> Color { SafeColor.make(hex, fallback: .clear) }
}
