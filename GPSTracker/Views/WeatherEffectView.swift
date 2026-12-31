import SwiftUI

/// 地图区天气滤镜：只铺在地图之上、表盘之下，不拦截点击。
/// 用 TimelineView + Canvas 画粒子，避免编译器对巨型 View 表达式超时。
struct WeatherEffectView: View {

    var kind: WeatherKind
    var enabled: Bool = true
    /// 【v2.18.70】四季特效层已在画同类雨雪时抑制天气层的雨雪粒子，
    /// 避免两套 Canvas 重复渲染同一场雨/雪；雾与沙尘仍由天气层负责。
    var suppressPrecipitation: Bool = false

    var body: some View {
        Group {
            if enabled {
                if suppressPrecipitation && (kind == .rain || kind == .snow) {
                    EmptyView()
                } else {
                    switch kind {
                    case .clear:
                        EmptyView()
                    case .rain:
                        RainLayer()
                    case .snow:
                        SnowLayer()
                    case .fog:
                        FogLayer()
                    case .sand:
                        SandLayer()
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 雨

private struct RainLayer: View {
    // 【v2.1.7 优化】密度 70→52、雨丝更细更透明，避免糊住开窗内地图
    private let drops = (0..<52).map { _ in
        (x: Double.random(in: 0...1), y: Double.random(in: 0...1),
         len: Double.random(in: 10...26), speed: Double.random(in: 0.75...1.3),
         alpha: Double.random(in: 0.12...0.34))
    }

    var body: some View {
        RainCanvas(drops: drops)
    }

    private struct RainCanvas: View {
        let drops: [(x: Double, y: Double, len: Double, speed: Double, alpha: Double)]

        var body: some View {
            TimelineView(.animation(minimumInterval: AppSettings.effectFrameInterval)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    for d in drops {
                        let travel = (d.y + t * d.speed * 0.9).truncatingRemainder(dividingBy: 1.0)
                        let x = CGFloat(d.x) * size.width + CGFloat(travel) * 18
                        let y = CGFloat(travel) * (size.height + 40) - 20
                        var p = Path()
                        p.move(to: CGPoint(x: x, y: y))
                        p.addLine(to: CGPoint(x: x - 5, y: y + CGFloat(d.len)))
                        ctx.stroke(p, with: .color(Color(red: 0.78, green: 0.88, blue: 1.0)
                                        .opacity(d.alpha)),
                                   style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
                    }
                }
            }
        }
    }
}

// MARK: - 雪

private struct SnowLayer: View {
    // 【v2.1.7 优化】雪花更小更柔和，避免大片白斑盖住地图
    private let flakes = (0..<46).map { _ in
        (x: Double.random(in: 0...1), y: Double.random(in: 0...1),
         r: Double.random(in: 1.0...2.8), speed: Double.random(in: 0.18...0.42),
         sway: Double.random(in: 0...6.28))
    }

    var body: some View {
        SnowCanvas(flakes: flakes)
    }

    private struct SnowCanvas: View {
        let flakes: [(x: Double, y: Double, r: Double, speed: Double, sway: Double)]

        var body: some View {
            TimelineView(.animation(minimumInterval: AppSettings.effectFrameInterval)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    for f in flakes {
                        let fall = (f.y + t * f.speed).truncatingRemainder(dividingBy: 1.0)
                        let x = CGFloat(f.x) * size.width + CGFloat(sin(t * 1.2 + f.sway) * 12)
                        let y = CGFloat(fall) * (size.height + 20) - 10
                        let rect = CGRect(x: x - CGFloat(f.r), y: y - CGFloat(f.r),
                                          width: CGFloat(f.r * 2), height: CGFloat(f.r * 2))
                        ctx.fill(Path(ellipseIn: rect),
                                 with: .color(.white.opacity(0.62)))
                    }
                }
            }
        }
    }
}

// MARK: - 雾

private struct FogLayer: View {
    var body: some View {
        ZStack {
            // 【v2.1.7 优化】雾层更轻，保留地图可读性
            LinearGradient(stops: [
                .init(color: Color.white.opacity(0.0), location: 0),
                .init(color: Color.white.opacity(0.10), location: 0.45),
                .init(color: Color.white.opacity(0.18), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            TimelineView(.animation(minimumInterval: AppSettings.effectFrameInterval)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    for i in 0..<4 {
                        let cy = size.height * CGFloat(i) / 4
                            + CGFloat(sin(t * 0.3 + Double(i)) * 14)
                        let rect = CGRect(x: -40, y: cy, width: size.width + 80, height: 46)
                        ctx.fill(Path(ellipseIn: rect),
                                 with: .color(.white.opacity(0.07)))
                    }
                }
            }
        }
    }
}

// MARK: - 沙尘

private struct SandLayer: View {
    // 【v2.1.7 优化】沙尘底色减淡，避免整体发黄盖住地图
    private let grains = (0..<64).map { _ in
        (x: Double.random(in: 0...1), y: Double.random(in: 0...1),
         r: Double.random(in: 0.6...1.8), speed: Double.random(in: 0.3...0.8))
    }

    var body: some View {
        ZStack {
            Color(red: 0.72, green: 0.55, blue: 0.28).opacity(0.09)
            SandCanvas(grains: grains)
        }
    }

    private struct SandCanvas: View {
        let grains: [(x: Double, y: Double, r: Double, speed: Double)]

        var body: some View {
            TimelineView(.animation(minimumInterval: AppSettings.effectFrameInterval)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    for g in grains {
                        let drift = (g.x + t * g.speed * 0.25).truncatingRemainder(dividingBy: 1.0)
                        let x = CGFloat(drift) * size.width
                        let y = CGFloat(g.y) * size.height + CGFloat(sin(t + g.y * 9) * 8)
                        let rect = CGRect(x: x - CGFloat(g.r), y: y - CGFloat(g.r),
                                          width: CGFloat(g.r * 2), height: CGFloat(g.r * 2))
                        ctx.fill(Path(ellipseIn: rect),
                                 with: .color(Color(red: 0.86, green: 0.72, blue: 0.42).opacity(0.55)))
                    }
                }
            }
        }
    }
}
