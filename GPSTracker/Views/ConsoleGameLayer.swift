import SwiftUI

/// 【v2.8.1】红蓝掌机·Joy-Con 专属「游戏氛围层」。
/// 复刻换肤台 app_17kned0tj1h?skin=set_console 预览图的第①层氛围 + 游戏 HUD：
///   - 铺满整屏的深蓝黑 wash（半透明，真实高德地图从底下透出）
///   - 细网格 + 左蓝(#00b8e6)右红(#ff3c28)光斑 + 暗角
///   - 顶部像素游戏 HUD：旋转金币 + 分数 + LV.3 徽章
///   - 底部左右手柄能量条（流光）+ 漂浮翻转金币 + 跑动小人（马里奥风）
///
/// v2.8.1 两处关键升级：
///  1) 「白天调亮」：night=false 时 wash/网格/光斑/暗角整体减弱到约 48%，
///     浅色高德地图透出更多 → 白天明亮；夜间 night=true 保持完整深色游戏氛围。
///  2) 「动态效果」：spriteMode=2 时用 TimelineView 驱动金币翻转、小人来回跑动
///     + 上下跳、能量条流光；spriteMode=1 静态；spriteMode=0 隐藏角色层。
/// 全部 SwiftUI 绘制，无图片依赖；整体 allowsHitTesting(false) 不挡地图/双盘交互。
struct ConsoleGameLayer: View {
    var size: CGSize
    /// 深色氛围强度 0...1（1=完全按参考深色，0=几乎全透露出真实地图）
    var intensity: CGFloat = 1.0
    /// 是否夜间：夜间=完整深色 wash；白天=减弱 wash，让浅色地图透出调亮画面
    var night: Bool = true
    /// 角色/金币动效档位：0=隐藏 1=静态 2=动态
    var spriteMode: Int = 2

    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }
    /// 白天把氛围底整体调亮的系数（wash/网格/光斑/暗角同乘，HUD 与角色不受影响）
    private var ambient: CGFloat { night ? 1.0 : 0.46 }

    var body: some View {
        ZStack {
            // ===== 静态氛围底（随昼夜调亮，不逐帧重绘）=====
            // 1) 深蓝黑 wash，半透明盖在真实地图上（地图透出变暗）
            LinearGradient(colors: [C("#11141d"), C("#07080d")],
                           startPoint: .topLeading, endPoint: .bottomLeading)
                .opacity(0.72 * intensity * ambient)

            // 2) 细网格（console deco:grid）
            gridLayer.opacity(0.55 * intensity * ambient)

            // 3) 左蓝右红光斑
            spot(x: 0.14, color: C("#00b8e6"), op: 0.22 * intensity * ambient)
            spot(x: 0.86, color: C("#ff3c28"), op: 0.20 * intensity * ambient)

            // 4) 四边暗角 【v2.11.8】减弱，让贴盘开窗四角拉伸区透出更多地图、更协调
            vignette.opacity(0.46 * intensity * ambient)

            // ===== 动态 HUD + 角色层（金币翻转 / 小人跑动 / 能量条流光）=====
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                ZStack {
                    // 5) 顶部像素游戏 HUD（金币 + 分数 + LV.3）
                    hudLayer(t: t)
                    // 6) 底部能量条 + 漂浮金币 + 跑动小人（按档位显示/动画）
                    if spriteMode > 0 {
                        groundLayer(t: t)
                    }
                }
            }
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
    private func hudLayer(t: Double) -> some View {
        let scale = min(w, h) / 393.0
        return HStack(spacing: 6 * scale) {
            // v2.8.1：顶部金币绕 Y 轴翻转（动态档位时）
            coinView(r: 8.6 * scale, phase: t, spin: spriteMode == 2)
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
        .opacity(intensity)
    }

    // MARK: - 金币（像素金币，可绕 Y 轴翻转）
    private func coinView(r: CGFloat, phase: Double = 0, spin: Bool = false,
                          float: CGFloat = 0) -> some View {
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
        // 3D 翻转模拟换肤台 SMIL 金币旋转；静态档位不转
        .rotation3DEffect(.degrees(spin ? phase * 150 : 0),
                          axis: (x: 0.0, y: 1.0, z: 0.0))
        .offset(y: float)
    }

    // MARK: - 底部地面能量条 + 金币 + 跑动小人
    private func groundLayer(t: Double) -> some View {
        let scale = min(w, h) / 393.0
        let gy = h - 62 * scale          // 地面条 y（画布 320/393）
        let animated = spriteMode == 2
        return ZStack {
            // 左青蓝能量条 / 右红色能量条（动态档位带流光）
            energyBar(x: 6 * scale, y: gy, width: 140 * scale,
                      color: C("#19c3e8"), deep: C("#0a2230"), t: t, animated: animated, phase: 0)
            energyBar(x: w - 146 * scale, y: gy, width: 140 * scale,
                      color: C("#ff3c28"), deep: C("#2c0d0a"), t: t, animated: animated, phase: 1.4)

            // 漂浮金币（左下2 + 右下2）：翻转 + 上下浮动。
            // 浮动直接并入 position 的 y（offset 若在 position 之后会被锚定吞掉），确保动画可见。
            coinView(r: 7 * scale, phase: t, spin: animated)
                .position(x: 36 * scale,
                          y: gy - 14 * scale + (animated ? CGFloat(sin(t * 2.2)) * 3 * scale : 0))
            coinView(r: 7.5 * scale, phase: t + 0.8, spin: animated)
                .position(x: 110 * scale,
                          y: gy - 20 * scale + (animated ? CGFloat(sin(t * 2.2 + 0.8)) * 3 * scale : 0))
            coinView(r: 7.5 * scale, phase: t + 1.6, spin: animated)
                .position(x: w - 110 * scale,
                          y: gy - 20 * scale + (animated ? CGFloat(sin(t * 2.2 + 1.6)) * 3 * scale : 0))
            coinView(r: 7 * scale, phase: t + 2.4, spin: animated)
                .position(x: w - 36 * scale,
                          y: gy - 14 * scale + (animated ? CGFloat(sin(t * 2.2 + 2.4)) * 3 * scale : 0))

            // 跑动小人：左右青/红主将 + 黄小兵（来回跑 + 上下跳 + 双腿交替）
            runner(x: 78 * scale, y: gy, color: C("#19c3e8"), deep: C("#0a5a72"),
                   s: 0.9 * scale, t: t, animated: animated, phase: 0)
            runner(x: w - 78 * scale, y: gy, color: C("#ff3c28"), deep: C("#8a1a10"),
                   s: 0.9 * scale, t: t, animated: animated, phase: 1.1)
            runner(x: 26 * scale, y: gy, color: C("#ffd23a"), deep: C("#a8780a"),
                   s: 0.64 * scale, t: t, animated: animated, phase: 2.2)
            runner(x: w - 26 * scale, y: gy, color: C("#ffd23a"), deep: C("#a8780a"),
                   s: 0.64 * scale, t: t, animated: animated, phase: 3.3)
        }
        .opacity(intensity)
    }

    /// 能量条：底槽 + 82% 填充 + 格纹刻度 + 动态档位下的流光高亮块
    private func energyBar(x: CGFloat, y: CGFloat, width: CGFloat,
                           color: Color, deep: Color, t: Double,
                           animated: Bool, phase: Double) -> some View {
        let hgt: CGFloat = 5
        // 流光位置：沿条来回移动（sin），相位错开左右条
        let flowX = width / 2 + (animated ? CGFloat(sin(t * 1.6 + phase)) * width * 0.40 : -width)
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: hgt / 2).fill(deep.opacity(0.7))
            RoundedRectangle(cornerRadius: hgt / 2).fill(color.opacity(0.9))
                .frame(width: width * 0.82)
            // 格纹刻度
            Canvas { ctx, s in
                var p = Path()
                var bx: CGFloat = 0
                while bx < s.width {
                    p.move(to: CGPoint(x: bx, y: 0))
                    p.addLine(to: CGPoint(x: bx, y: s.height))
                    bx += 9
                }
                ctx.stroke(p, with: .color(.white.opacity(0.28)), lineWidth: 1)
            }
            // v2.8.1 流光高亮块
            if animated {
                Capsule().fill(Color.white.opacity(0.55))
                    .frame(width: 12, height: hgt)
                    .position(x: flowX, y: hgt / 2)
            }
        }
        .frame(width: width, height: hgt)
        .position(x: x + width / 2, y: y)
    }

    /// 像素小人（头 + 身体 + 帽 + 双腿）。
    /// v2.8.1：动态档位下沿地面来回跑（sin 位移）+ 上下小跳 + 双腿交替摆动。
    private func runner(x: CGFloat, y: CGFloat, color: Color, deep: Color, s: CGFloat,
                        t: Double, animated: Bool, phase: Double) -> some View {
        let run  = animated ? CGFloat(sin(t * 1.7 + phase)) * 13 * s : 0
        let hop  = animated ? abs(CGFloat(sin(t * 8 + phase))) * 2.6 * s : 0
        let legA = animated ? CGFloat(sin(t * 8 + phase)) * 1.8 * s : 0
        let legB = animated ? -legA : 0
        return ZStack {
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
            // 双腿（交替摆动模拟跑动）
            HStack(spacing: 2 * s) {
                RoundedRectangle(cornerRadius: 1).fill(deep)
                    .frame(width: 3 * s, height: 5 * s).offset(y: legA)
                RoundedRectangle(cornerRadius: 1).fill(deep)
                    .frame(width: 3 * s, height: 5 * s).offset(y: legB)
            }.offset(y: 7 * s)
        }
        // 直接把动画位移算进 position，避免 offset/position 叠加顺序歧义
        .position(x: x + run, y: y - 6 * s - hop)
    }

    private func C(_ hex: String) -> Color { SafeColor.make(hex, fallback: .clear) }
}
