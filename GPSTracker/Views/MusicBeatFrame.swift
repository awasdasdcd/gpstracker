import SwiftUI

/// 【v2.2.9】音律跳动音乐边框：围绕音乐盘的一圈"声波柱"，随节拍脉动。
/// 纯装饰、不吃点击。作为 musicFrameStyle=2 的可选样式，与经典描边框二选一。
/// - 声波柱：沿圆周均匀分布，高度按 播放中的节拍(beat) + 逐级错相 起伏；
/// - 主题色渐变 + 呼吸辉光；暂停时收敛为低幅静态环。
struct MusicBeatFrame: View {
    var side: CGFloat                 // 边框正方形边长（约等于表盘直径）
    var accent: Color                 // 主题色
    var playing: Bool = true          // 是否播放中
    var barCount: Int = 48             // 声波柱数量

    var body: some View {
        ZStack {
            // 底环：主题色柔光细环，给声波一个"座位"
            Circle()
                .stroke(accent.opacity(0.30), lineWidth: max(1.2, side * 0.004))
                .frame(width: side * 0.965, height: side * 0.965)

            // 声波柱：沿圆周排布，半径方向伸缩（Timeline 驱动公转 + 呼吸）
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = playing ? timeline.date.timeIntervalSinceReferenceDate : 0
                Canvas { ctx, sz in
                    let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
                    let baseR = sz.width * 0.468
                    let barW = max(1.6, sz.width * 0.008)
                    let n = barCount
                    for i in 0..<n {
                        let ang = (Double(i) / Double(n) * 2 * .pi) - .pi / 2
                        // 多频叠加：慢波 + 快波 + 位置错相，营造跳动而非整齐缩放
                        let wave = 0.5
                            + 0.28 * sin(t * 2.6 + Double(i) * 0.55)
                            + 0.22 * sin(t * 5.1 - Double(i) * 0.31)
                        let amp = playing ? max(0.08, wave) : 0.12
                        let len = sz.width * 0.055 * CGFloat(amp)
                        // 径向线段：从 r0-len/2 到 r0+len/2
                        let rIn = baseR - len / 2, rOut = baseR + len / 2
                        var bar = Path()
                        bar.move(to: CGPoint(x: c.x + rIn * CGFloat(cos(ang)),
                                             y: c.y + rIn * CGFloat(sin(ang))))
                        bar.addLine(to: CGPoint(x: c.x + rOut * CGFloat(cos(ang)),
                                                y: c.y + rOut * CGFloat(sin(ang))))
                        // 按角度混色：主题色 → 粉 → 紫 → 主题色
                        let frac = Double(i) / Double(n)
                        let col = Self.color(at: frac, accent: accent)
                        ctx.stroke(bar, with: .color(col.opacity(playing ? 0.95 : 0.5)),
                                   lineWidth: barW)
                    }
                }
            }
        }
        .frame(width: side, height: side)
        .allowsHitTesting(false)
    }

    /// 沿圆周的主题色渐变：accent → 粉 → 紫 → accent
    private static func color(at f: CGFloat, accent: Color) -> Color {
        let stops: [Color] = [accent,
                              Color(red: 1.0, green: 0.42, blue: 0.62),
                              Color(red: 0.66, green: 0.45, blue: 1.0),
                              accent]
        let p = max(0, min(0.999, f)) * CGFloat(stops.count - 1)
        let i = Int(p)
        return stops[i]
    }
}
