import SwiftUI

/// 【v2.2.6】盘外缘环绕光环（移植自换肤台 drawXusongEdge / drawDunhuangEdge）。
/// 沿盘圆周：宽柔光晕 → 主题色主环 → 均匀分布的发光光点（呼吸+缓公转）。
/// 让圆盘辉光与开窗腰线自然融合（消除黑缝、盘像"长"在窗边上）。
struct DialHaloRing: View {
    var radius: CGFloat                 // 盘面半径 r
    var accent: Color                   // 主题色（bezelGlow）
    var style: String = ""              // "xusong" / "dunhuang" / 其他=""
    var animating: Bool = true

    private var ringR: CGFloat { radius * 1.10 }   // 光环半径：贴合盘 bezel 外缘
    private var diameter: CGFloat { ringR * 2 }

    private var dotColors: [Color] {
        if style == "xusong" {
            return [.white, Color(red: 0.85, green: 0.72, blue: 1.0),
                    Color(red: 0.70, green: 0.42, blue: 1.0), Color(red: 1.0, green: 0.54, blue: 0.85)]
        }
        if style == "dunhuang" {
            return [Color(red: 1.0, green: 0.94, blue: 0.78), Color(red: 0.89, green: 0.75, blue: 0.45),
                    Color(red: 0.48, green: 0.80, blue: 0.68), Color(red: 0.88, green: 0.54, blue: 0.23)]
        }
        return [.white, accent, accent.opacity(0.7), accent]
    }

    private var dotCount: Int { style.isEmpty ? 8 : 12 }

    var body: some View {
        // 【v2.4.2】从 .animation（跟满 60/120fps）降到 24fps：
        // 光点公转/呼吸这种慢动作肉眼几乎无差别，但能省一半以上持续绘制开销，
        // 避免音乐盘 + 左右双盘同时动画时挤占主线程造成「一卡一卡」。
        TimelineView(.periodic(from: .now, by: AppSettings.effectFrameInterval)) { timeline in
            let t = animating ? timeline.date.timeIntervalSinceReferenceDate : 0
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let rr = min(size.width, size.height) / 2
                let rect = CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)

                // 1) 宽柔光晕底：主题色大半径柔光（参考图盘外那圈弥散辉光）
                ctx.stroke(Path(ellipseIn: rect),
                           with: .color(accent.opacity(style.isEmpty ? 0.12 : 0.20)),
                           lineWidth: rr * 0.16)
                ctx.stroke(Path(ellipseIn: rect),
                           with: .color(accent.opacity(0.28)),
                           lineWidth: rr * 0.075)

                // 2) 主辉光环：亮主题色细环
                ctx.stroke(Path(ellipseIn: rect),
                           with: .color(accent.opacity(0.92)),
                           lineWidth: max(1.6, rr * 0.024))

                // 3) 圆周光点：均匀分布 + 呼吸亮度 + 缓慢公转
                let n = dotCount
                for i in 0..<n {
                    let base = Double(i) / Double(n) * 360.0
                    let ang = (base + (animating ? t * 5.0 : 0)) * .pi / 180.0
                    let px = c.x + rr * CGFloat(cos(ang))
                    let py = c.y + rr * CGFloat(sin(ang))
                    // 呼吸：相邻光点错相位，亮度在 0.45~1 间起伏
                    let breath = 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 2.2 + Double(i) * 0.9))
                    let col = dotColors[i % dotColors.count]
                    let haloR = max(2.2, rr * 0.045)
                    // 光晕
                    ctx.fill(Path(ellipseIn: CGRect(x: px - haloR, y: py - haloR,
                                                    width: haloR * 2, height: haloR * 2)),
                             with: .color(col.opacity(0.30 * CGFloat(breath))))
                    // 亮点
                    let dr = max(1.1, rr * 0.020)
                    ctx.fill(Path(ellipseIn: CGRect(x: px - dr, y: py - dr,
                                                    width: dr * 2, height: dr * 2)),
                             with: .color(col.opacity(CGFloat(breath))))
                }
            }
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
    }
}
