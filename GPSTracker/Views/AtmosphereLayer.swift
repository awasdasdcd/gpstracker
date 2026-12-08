import SwiftUI

/// 氛围层：铺在地图之上、双盘之下的盘外暗区氛围。
/// 移植自换肤预览台第①层（背景遮罩），中间开圆角窗露出地图路网。
/// 全部用 SwiftUI Path / 渐变实现，无图片依赖。
struct AtmosphereLayer: View {
    var skin: AtmosphereSkin
    var size: CGSize
    /// 用户手动上传的自定义壁纸（优先级最高）
    var wallpaper: UIImage? = nil
    /// 当前皮肤自带的壁纸文件名（v2.1.0：来自 RideSpeed-skins，铺满全屏）
    var wallpaperName: String = ""
    /// 当前皮肤的 wash 渐变（hex），无壁纸时作为背景底色
    var washHex: [String] = []
    /// 开窗形状（来自 winShape），nil=默认圆角窗
    var windowShape: WindowShape? = nil

    private var p: AtmospherePalette { skin.palette }
    /// 皮肤自带壁纸（从 Bundle 加载）
    private var builtInWallpaper: UIImage? {
        guard !wallpaperName.isEmpty else { return nil }
        return SkinWallpaper.image(named: wallpaperName)
    }
    /// 最终壁纸：手动上传优先，其次皮肤自带
    private var effectiveWallpaper: UIImage? { wallpaper ?? builtInWallpaper }
    /// 有壁纸时铺全屏；否则按氛围皮肤/渐变显示
    private var showsLayer: Bool { skin != .none || effectiveWallpaper != nil || !washHex.isEmpty }
    private var w: CGFloat { size.width }
    private var h: CGFloat { size.height }

    /// wash 渐变色（来自当前皮肤，兜底用氛围调色板）
    private var washColors: [Color] {
        if washHex.count >= 2 {
            return [SafeColor.make(washHex[0], fallback: p.wash.first ?? .black),
                    SafeColor.make(washHex[1], fallback: p.wash.last ?? .black)]
        }
        return p.wash
    }

    /// 开窗：中间地图保持清晰（左右各留一块暗区）
    private var windowHalf: CGFloat { w * 0.245 }

    var body: some View {
        Group {
            if showsLayer {
                ZStack {
                    // 1) 氛围底色（对角渐变）—— 来自当前皮肤 wash，无壁纸时可见
                    LinearGradient(colors: washColors, startPoint: .topLeading, endPoint: .bottomTrailing)

                    // 1.5) 壁纸铺满全屏（v2.1.0）：皮肤自带壁纸 / 用户上传壁纸，清晰可见
                    if let wp = effectiveWallpaper {
                        Image(uiImage: wp)
                            .resizable()
                            .scaledToFill()
                            .frame(width: w, height: h)
                            .clipped()
                            .opacity(0.82)
                    }

                    // 2) 氛围光斑（有壁纸时减弱，避免糊住画面）
                    ForEach(Array(p.spots.indices), id: \.self) { i in
                        let s = p.spots[i]
                        Circle()
                            .fill(RadialGradient(
                                colors: [s.color.opacity(effectiveWallpaper != nil ? s.opacity * 0.35 : s.opacity),
                                         s.color.opacity(0)],
                                center: .center, startRadius: 0, endRadius: w * s.r))
                            .frame(width: w * s.r * 2, height: w * s.r * 2)
                            .position(x: w * s.x, y: h * s.y)
                    }

                    // 3) 装饰纹理（有壁纸时不叠，保持画面干净）
                    if effectiveWallpaper == nil { decoLayer }

                    // 4) 轻压暗（有壁纸时大幅减弱，让背景可见）
                    p.tint.opacity(effectiveWallpaper != nil ? 0.12 : p.tintOpacity)

                    // 5) 四边暗角（有壁纸时减弱）
                    vignetteLayer.opacity(effectiveWallpaper != nil ? 0.55 : 1.0)
                }
                .mask(
                    // 中间圆角开窗：even-odd 填充，外框减内窗，只保留左右两条暗区
                    Canvas { ctx, s in
                        var path = Path()
                        path.addRect(CGRect(origin: .zero, size: s))
                        let winW = windowHalf * 2
                        let winH = s.height * 0.92
                        let win = CGRect(x: (s.width - winW) / 2,
                                         y: (s.height - winH) / 2,
                                         width: winW, height: winH)
                        // 开窗圆角随皮肤形状切换：arc=大圆角(近椭圆)、round=中圆角、square=直角
                        let shape = windowShape ?? .arc
                        let cr: CGFloat = shape == .arc ? min(winW, winH) * 0.30
                                        : (shape == .round ? 28 : 0)
                        path.addRoundedRect(in: win, cornerSize: CGSize(width: cr, height: cr))
                        ctx.fill(path, with: .color(.white), style: FillStyle(eoFill: true))
                    }
                )
                .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var decoLayer: some View {
        switch p.deco {
        case .none:
            EmptyView()
        case .grid:
            Canvas { ctx, s in
                var path = Path()
                let step: CGFloat = max(34, s.width / 22)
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
                ctx.stroke(path, with: .color(p.decoColor.opacity(0.06)), lineWidth: 1)
            }
        case .dots:
            ZStack {
                let pts: [(CGFloat, CGFloat, CGFloat)] = [
                    (0.07,0.18,2.2),(0.17,0.30,1.4),(0.10,0.53,1.4),(0.22,0.46,2.2),
                    (0.14,0.76,1.4),(0.05,0.73,2.2),(0.25,0.23,1.4),(0.20,0.84,2.2),
                    (0.93,0.20,2.2),(0.83,0.38,1.4),(0.95,0.51,1.4),(0.78,0.64,2.2),
                    (0.88,0.79,1.4),(0.96,0.70,2.2),(0.73,0.30,1.4),(0.82,0.84,2.2)
                ]
                ForEach(Array(pts.indices), id: \.self) { i in
                    let t = pts[i]
                    Circle()
                        .fill(p.decoColor.opacity(0.32))
                        .frame(width: t.2, height: t.2)
                        .position(x: w * t.0, y: h * t.1)
                }
            }
        case .diag:
            Canvas { ctx, s in
                var path = Path()
                let step: CGFloat = max(60, s.width / 12)
                for i in -2..<Int(s.width / step) + 2 {
                    let x = CGFloat(i) * step
                    path.move(to: CGPoint(x: x, y: s.height))
                    path.addLine(to: CGPoint(x: x + s.height * 0.45, y: 0))
                }
                ctx.stroke(path, with: .color(p.decoColor.opacity(0.10)), lineWidth: max(8, s.width * 0.012))
            }
        }
    }

    private var vignetteLayer: some View {
        ZStack {
            LinearGradient(colors: [.black.opacity(p.vignette), .black.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: h * 0.27)
                .frame(maxHeight: .infinity, alignment: .top)
            LinearGradient(colors: [.black.opacity(0), .black.opacity(p.vignette)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: h * 0.50)
                .frame(maxHeight: .infinity, alignment: .bottom)
            LinearGradient(colors: [.black.opacity(p.vignette * 0.7), .black.opacity(0)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: w * 0.34)
                .frame(maxWidth: .infinity, alignment: .leading)
            LinearGradient(colors: [.black.opacity(0), .black.opacity(p.vignette * 0.7)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: w * 0.34)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}
