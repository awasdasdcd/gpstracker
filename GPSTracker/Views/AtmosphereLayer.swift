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
    /// 开窗描边主题色（来自当前皮肤 accent），用于参考图那种玻璃描边
    var accentColor: Color = .cyan
    /// 开窗大小档位（v2.1.2：来自换肤台 MAP_SIZE）
    var windowSize: MapWindowSize = .mid
    /// 沉浸透明（v2.1.2：来自 IMMERSIVE.flush，遮罩近乎全透明）
    var immersiveTransparent: Bool = false
    /// 开窗大小微调倍率（v2.1.5：0.6~1.4，叠加在 windowSize 档位之上）
    var windowScale: Double = 1.0
    /// 【v2.1.9】开窗交互回调：点击=切换形状样式；拖动=调大小（位置永远固定正中）
    var onWindowTap: (() -> Void)? = nil
    var onWindowScaleDrag: ((CGFloat) -> Void)? = nil
    /// 【v2.2.1】背景点击回调：点击开窗外的氛围区循环切换成套皮肤
    var onBackgroundTap: (() -> Void)? = nil

    @State private var resizeStartY: CGFloat = 0
    @State private var resizeStartScale: Double = 1.0

    private var p: AtmospherePalette { skin.palette }
    /// 沉浸透明时遮罩整体透明度降到很低（只剩极淡暗角与开窗描边）
    private var veilOpacity: CGFloat { immersiveTransparent ? 0.12 : 1.0 }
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

    /// 【参考图适配 v2.1.1】中间地图开窗：居中圆角矩形小窗。
    /// 参考换肤台画布 852×393：窗 halfW≈100(宽200/852=23%)、halfH≈106(高212/393=54%)、圆角 rx=22。
    /// 当前竖屏 App 按屏宽比例换算：窗宽约 34%、高约 47%，居中偏上，表盘浮在窗两侧壁纸上。
    private var windowW: CGFloat { w * windowSize.widthRatio }
    private var windowH: CGFloat { h * windowSize.heightRatio }
    private var windowX: CGFloat { (w - windowW) / 2 }
    private var windowY: CGFloat { h * 0.245 }   // 顶部状态栏下方起，与双表盘中心对齐

    /// 【v2.1.8】按形状计算圆角半径（基于传入的实际 rect，缩放后依旧准确）
    private func windowCorner(for rect: CGRect) -> CGFloat {
        let base = min(rect.width, rect.height)
        switch (windowShape ?? .arc) {
        case .arc:        return base * 0.26    // 贴盘超圆角
        case .round:      return base * 0.125   // 中圆角
        case .square:     return base * 0.045   // 方形（小圆角）
        case .rectangle:  return base * 0.05    // 长形（直边小圆角）
        case .capsule:    return base / 2       // 两边弧形（短边一半=两端半圆）
        case .waist:      return base * 0.16    // 束腰形：四角圆润度
        case .circle, .ellipse: return 0        // 用 addEllipse 绘制
        }
    }

    /// 是否用椭圆绘制（圆形/椭圆形）
    private var usesEllipse: Bool {
        let s = windowShape ?? .arc
        return s == .circle || s == .ellipse
    }

    /// 【v2.2.1】统一开窗路径：mask / 描边 / 热区共用，保证边缘完全一致。
    /// 束腰形用贝塞尔曲线：上下边近直、左右两侧在中点向内收、四角圆润。
    private func windowPath(_ rect: CGRect) -> Path {
        let shape = windowShape ?? .arc
        var path = Path()
        if shape == .circle || shape == .ellipse {
            path.addEllipse(in: rect)
            return path
        }
        if shape == .waist {
            let w = rect.width, h = rect.height
            let r = windowCorner(for: rect)
            let inset = w * 0.085           // 腰部内收深度（每侧）
            let midY = rect.midY
            let neck = h * 0.22             // 内凹曲线的垂直过渡带
            // 顶边（左→右）
            path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r),
                              control: CGPoint(x: rect.maxX, y: rect.minY))
            // 右侧上段：从右上角平滑内收到腰点
            path.addCurve(to: CGPoint(x: rect.maxX - inset, y: midY),
                          control1: CGPoint(x: rect.maxX, y: rect.minY + neck),
                          control2: CGPoint(x: rect.maxX - inset, y: midY - neck))
            // 右侧下段：从腰点平滑外扩到右下角
            path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - r),
                          control1: CGPoint(x: rect.maxX - inset, y: midY + neck),
                          control2: CGPoint(x: rect.maxX, y: rect.maxY - neck))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY),
                              control: CGPoint(x: rect.maxX, y: rect.maxY))
            // 底边（右→左）
            path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r),
                              control: CGPoint(x: rect.minX, y: rect.maxY))
            // 左侧下段：从右下角平滑内收到腰点
            path.addCurve(to: CGPoint(x: rect.minX + inset, y: midY),
                          control1: CGPoint(x: rect.minX, y: rect.maxY - neck),
                          control2: CGPoint(x: rect.minX + inset, y: midY + neck))
            // 左侧上段：从腰点平滑外扩到左上角
            path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY + r),
                          control1: CGPoint(x: rect.minX + inset, y: midY - neck),
                          control2: CGPoint(x: rect.minX, y: rect.minY + neck))
            path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY),
                              control: CGPoint(x: rect.minX, y: rect.minY))
            path.closeSubpath()
            return path
        }
        let cr = windowCorner(for: rect)
        path.addRoundedRect(in: rect, cornerSize: CGSize(width: max(0, cr), height: max(0, cr)))
        return path
    }

    var body: some View {
        Group {
            if showsLayer {
                ZStack {
                    // —— 氛围内容（会被开窗 mask 裁掉中间）——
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
                        p.tint.opacity(effectiveWallpaper != nil ? 0.10 : p.tintOpacity)

                        // 5) 四边暗角（v2.1.5：有壁纸时进一步减弱，避免压暗窗内地图）
                        vignetteLayer.opacity(effectiveWallpaper != nil ? 0.40 : 0.85)
                    }
                    // v2.1.2 沉浸透明：整层暗区透明度降低，地图壁纸几乎全透
                    .opacity(veilOpacity)
                    // 【参考图适配】even-odd：外框减中间圆角窗，只保留窗外暗区，窗内露底图
                    .mask(
                        Canvas { ctx, s in
                            var path = Path()
                            path.addRect(CGRect(origin: .zero, size: s))
                            let win = windowRect(s)
                            // 【v2.2.1】统一路径：含新增束腰形，even-odd 挖空
                            path.addPath(windowPath(win))
                            ctx.fill(path, with: .color(.white), style: FillStyle(eoFill: true))
                        }
                    )

                    // 【v2.2.1】背景点击热区：全屏减去开窗(even-odd)，点窗外氛围区换肤。
                    // 放在 windowBorder 之下、开窗交互层之下，点开窗内优先被上面热区拦截。
                    if onBackgroundTap != nil {
                        backgroundHitLayer
                    }

                    // 【参考图适配】开窗主题色玻璃描边：外辉光 + 主题色细线 + 白色内高光
                    windowBorder
                        .allowsHitTesting(false)

                    // 【v2.1.9】开窗交互层：位置永远固定正中，点击切形状、上下拖动调大小。
                    // 只在开窗矩形范围内响应，且仅在地图静止（非导航）场景下由外部启用。
                    if onWindowTap != nil || onWindowScaleDrag != nil {
                        windowInteraction
                    }
                }
            }
        }
    }

    /// 【v2.2.1】背景点击热区：全屏矩形挖掉开窗(even-odd)，点击窗外氛围区换肤。
    private var backgroundHitLayer: some View {
        let r = windowRect(size)
        let shp = windowShape ?? .arc
        return Color.clear
            .frame(width: w, height: h)
            .contentShape(BackgroundHitShape(win: r,
                                             shape: shp,
                                             corner: windowCorner(for: r)), eoFill: true)
            .onTapGesture { onBackgroundTap?() }
    }

    /// 【v2.1.9】开窗透明交互热区：点击切换形状样式，垂直拖动调节大小，位置不变。
    private var windowInteraction: some View {
        let r = windowRect(size)
        let shp = windowShape ?? .arc
        return Rectangle()
            .fill(Color.clear)
            .frame(width: r.width, height: r.height)
            .position(x: r.midX, y: r.midY)
            // 【v2.2.1】热区贴合开窗实际轮廓（束腰形内凹处不误触）
            .contentShape(WindowHitShape(shape: shp, corner: windowCorner(for: r)))
            .onTapGesture { onWindowTap?() }
            .gesture(
                DragGesture(minimumDistance: 14)
                    .onChanged { g in
                        if resizeStartY == 0 {
                            resizeStartY = g.startLocation.y
                            resizeStartScale = windowScale
                        }
                        // 上拖放大、下拖缩小；全屏高度一半对应 0.4 倍率
                        let dy = resizeStartY - g.location.y
                        let delta = Double(dy / max(1, h)) * 0.8
                        onWindowScaleDrag?(CGFloat(delta) + CGFloat(resizeStartScale - windowScale))
                    }
                    .onEnded { _ in resizeStartY = 0 }
            )
    }

    /// 开窗矩形（按 Canvas 实际 size 用比例换算，横竖屏自适应；w/h 为 0 时兜底）
    /// v2.1.5：乘 windowScale 微调倍率，实现开窗大小连续可调
    private func windowRect(_ s: CGSize) -> CGRect {
        let sw = s.width > 0 ? s.width : w
        let sh = s.height > 0 ? s.height : h
        let scale = CGFloat(windowScale)
        var ww = sw * windowSize.widthRatio * scale
        var wh = sh * windowSize.heightRatio * scale
        let wx = (sw - ww) / 2
        let wy = sh * 0.245

        switch (windowShape ?? .arc) {
        case .circle:
            // 圆形窗：用正方形居中
            let side = min(ww, wh)
            return CGRect(x: (sw - side) / 2, y: wy + (wh - side) / 2, width: side, height: side)
        case .square:
            // 方形窗：宽高取一致（以高度为准，居中）
            let side = min(ww, wh)
            return CGRect(x: (sw - side) / 2, y: wy + (wh - side) / 2, width: side, height: side)
        case .ellipse:
            // 椭圆形：横向拉宽一点，高度略收，得到扁椭圆
            ww = sw * windowSize.widthRatio * scale * 1.12
            wh = sh * windowSize.heightRatio * scale * 0.82
        case .rectangle:
            // 长形窗：收窄 + 拉高
            ww = sw * windowSize.widthRatio * scale * 0.78
            wh = sh * windowSize.heightRatio * scale * 1.12
        case .capsule, .arc, .round, .waist:
            // 束腰形保持标准开窗宽高比（上下宽、两侧内凹由 windowPath 处理）
            break
        }
        return CGRect(x: (sw - ww) / 2, y: wy, width: ww, height: wh)
    }

    /// 开窗主题色玻璃描边（v2.1.4 加强：参考图那种清晰可见的金色/主题色圆角框）
    /// 四层：深色外衬(对比) → 主题色辉光 → 主题色主线 → 白色内高光
    private var windowBorder: some View {
        Canvas { ctx, s in
            let r = windowRect(s)

            func path(_ rect: CGRect) -> Path {
                windowPath(rect)
            }

            // 1) 深色外衬：让边框在亮色地图上也有清晰轮廓
            ctx.stroke(path(r.insetBy(dx: -3.5, dy: -3.5)),
                       with: .color(Color.black.opacity(0.55)), lineWidth: 4.5)
            // 2) 主题色外辉光
            ctx.stroke(path(r.insetBy(dx: -2, dy: -2)),
                       with: .color(accentColor.opacity(0.30)), lineWidth: 9)
            // 3) 主题色主线（明显，参考图的金色描边）
            ctx.stroke(path(r),
                       with: .color(accentColor.opacity(0.95)), lineWidth: 2.6)
            // 4) 白色内高光
            ctx.stroke(path(r.insetBy(dx: 2.2, dy: 2.2)),
                       with: .color(Color.white.opacity(0.45)), lineWidth: 1.0)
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

/// 【v2.2.1】开窗热区形状：贴合实际开窗轮廓（含束腰形内凹），避免点到内凹处误触发。
private struct WindowHitShape: Shape {
    var shape: WindowShape
    var corner: CGFloat
    func path(in rect: CGRect) -> Path {
        var path = Path()
        if shape == .circle || shape == .ellipse {
            path.addEllipse(in: rect); return path
        }
        if shape == .waist {
            let w = rect.width, h = rect.height
            let r = corner
            let inset = w * 0.085
            let midY = rect.midY
            let neck = h * 0.22
            path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r),
                              control: CGPoint(x: rect.maxX, y: rect.minY))
            path.addCurve(to: CGPoint(x: rect.maxX - inset, y: midY),
                          control1: CGPoint(x: rect.maxX, y: rect.minY + neck),
                          control2: CGPoint(x: rect.maxX - inset, y: midY - neck))
            path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - r),
                          control1: CGPoint(x: rect.maxX - inset, y: midY + neck),
                          control2: CGPoint(x: rect.maxX, y: rect.maxY - neck))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY),
                              control: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r),
                              control: CGPoint(x: rect.minX, y: rect.maxY))
            path.addCurve(to: CGPoint(x: rect.minX + inset, y: midY),
                          control1: CGPoint(x: rect.minX, y: rect.maxY - neck),
                          control2: CGPoint(x: rect.minX + inset, y: midY + neck))
            path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY + r),
                          control1: CGPoint(x: rect.minX + inset, y: midY - neck),
                          control2: CGPoint(x: rect.minX, y: rect.minY + neck))
            path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY),
                              control: CGPoint(x: rect.minX, y: rect.minY))
            path.closeSubpath()
            return path
        }
        path.addRoundedRect(in: rect, cornerSize: CGSize(width: max(0, corner), height: max(0, corner)))
        return path
    }
}

/// 【v2.2.1】背景热区形状：全屏矩形挖掉开窗，even-odd 填充只保留窗外区域。
private struct BackgroundHitShape: Shape {
    var win: CGRect
    var shape: WindowShape
    var corner: CGFloat
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        let inner = WindowHitShape(shape: shape, corner: corner).path(in: win)
        path.addPath(inner)
        return path  // 配合 contentShape(eoFill:true) 挖空开窗区域
    }
}
