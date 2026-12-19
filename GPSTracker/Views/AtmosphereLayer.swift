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
    /// 【v2.18.32】苹果车机风：开窗描边改为极简淡白边 + 遮罩淡化，去掉厚重主题色/深色外衬
    var appleStyle: Bool = false
    /// 开窗大小微调倍率（v2.1.5：0.6~1.4，叠加在 windowSize 档位之上）
    var windowScale: Double = 1.0

    /// 【v2.2.3】贴盘丝滑几何：左右盘的真实中心 x（占屏宽比例）与半径（占屏宽比例），
    /// 由 SpeedometerView 按当前 dialScale/fineFactor/offset 实时传入。
    /// 开窗腰线内收 = 盘内缘 + gap，使盘窗共用同一 scale 时腰线始终贴盘不脱开。
    var leftDiscCenterX: CGFloat? = nil
    var rightDiscCenterX: CGFloat? = nil
    var discCenterY: CGFloat = 0.422       // 左盘心 y（占屏高比例）
    /// 【v2.2.7】右盘心 y（独立）：左右盘分别拖动后，开窗左右腰线各自跟随对应盘，杜绝错位缝。
    var rightDiscCenterY: CGFloat = 0.422
    var discRadius: CGFloat? = nil
    var discGap: CGFloat = 0.014           // 兼容旧字段（fitDisc 已改用 biteRatio）
    /// 【v2.2.7】咬合半径 = 盘面半径 × 此系数。取 0.985（略小于盘面半径 R），
    /// 让不透明盘面完整盖住开窗挖空边界 → 盘外沿直接接开窗地图，杜绝壁纸色缝；
    /// 拖动/缩放盘时腰线随盘实时移动，自动覆盖对应贴盘区域。
    var discBiteRatio: CGFloat = 0.985
    var phoneCornerRatio: CGFloat = 0.12   // 手机边框圆角，占屏幕短边比例（文档 44~47pt）
    /// 【v2.11.8 开度优化】收腰丝滑度 p：sin^p。p 越大中段腰线越外放、开窗越饱满、
    /// 地图露出越多，橄榄形两端的尖角拉伸区随之缩小。2.7 比旧默认 2.0 明显更开。
    /// 盘心处 sin=1 恒为 1 → 贴盘咬合点不受影响，无缝保持。
    var waistSmoothness: CGFloat = 2.7

    /// 【v2.1.9】开窗交互回调：点击=切换形状样式；拖动=调大小（位置永远固定正中）
    var onWindowTap: (() -> Void)? = nil
    var onWindowScaleDrag: ((CGFloat) -> Void)? = nil
    /// 【v2.18.4】开窗缩放拖动结束回调：让外部一次性落盘，避免逐帧写磁盘
    var onWindowScaleDragEnded: (() -> Void)? = nil
    /// 【v2.2.1】背景点击回调：点击开窗外的氛围区循环切换成套皮肤
    var onBackgroundTap: (() -> Void)? = nil

    @State private var resizeStartY: CGFloat = 0
    @State private var resizeStartScale: Double = 1.0

    private var p: AtmospherePalette { skin.palette }
    /// 沉浸透明时遮罩整体透明度降到很低（只剩极淡暗角与开窗描边）
    /// 【v2.11.8 四角半透】fitDisc 贴盘时窗外区几乎只剩屏幕四角，把这层适度半透
    /// 能让四角拉伸出的暗区透出地图/壁纸，视觉更协调；其他开窗形状保持全不透，
    /// 避免盘周围大字/刻度失去暗底对比。
    private var veilOpacity: CGFloat {
        if appleStyle { return 0.10 }          // 【v2.18.32】苹果风：遮罩几乎全透，山水壁纸透出
        if immersiveTransparent { return 0.12 }
        if (windowShape ?? .arc) == .fitDisc { return 0.62 }
        return 1.0
    }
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
        case .fitDisc:    return min(rect.width, rect.height) * 0.16  // 贴盘丝滑：四角顺手机圆角
        case .carMachine, .carRound, .carSquare, .carCircle: return 0  // 车机模板：独立路径
        case .circle, .ellipse: return 0        // 用 addEllipse 绘制
        }
    }

    /// 是否用椭圆绘制（圆形/椭圆形）
    private var usesEllipse: Bool {
        let s = windowShape ?? .arc
        return s == .circle || s == .ellipse
    }

    /// 【v2.2.7】全屏贴盘无缝几何：咬合半径锁定盘面内侧，左右盘心各自独立。
    /// 盘本体半径 R 不含 windowScale，腰线咬合半径也不含 → 缩放窗时盘不动、也不脱缝。
    private var fullDiscGeom: FullDiscGeom? {
        guard let lc = leftDiscCenterX, let rc = rightDiscCenterX, let rad = discRadius else { return nil }
        let sw = w > 0 ? w : size.width
        let sh = h > 0 ? h : size.height
        let R = rad * sw
        // 【v2.2.7 无缝核心】开窗腰线的咬合半径 = 盘面半径 × biteRatio(0.985)。
        // 盘的不透明盘面半径 = R（size/2 的黑圆实填）；bezel 只是描边环（内沿≈1.05R，环内透明），
        // 故咬合半径取 0.985R < R → 腰线落在实心盘面内，盘面+金边完整盖住开窗边界，杜绝壁纸缝。
        // windowScale 不再改变咬合半径（Rw 已废弃），只微调中段腰线松紧，缩放窗时盘不动也不脱缝。
        return FullDiscGeom(W: sw, H: sh,
                            CLx: lc * sw, CRx: rc * sw,
                            CLy: discCenterY * sh, CRy: rightDiscCenterY * sh,
                            R: R, bite: R * discBiteRatio,
                            corner: min(sw, sh) * phoneCornerRatio,
                            p: waistSmoothness,
                            waistTight: CGFloat(max(0.6, min(1.4, windowScale))))
    }

    /// 【v2.16.0 车机贴盘】按 852×393 画布 arc 数据生成的开窗几何。
    /// JSON：左盘心(178,166)/右盘心(675,166)、rArc=130.7、弧端点 ±58°、
    /// 中央地图裸露、两侧壁纸由皮肤自带。弧半径按盘面半径同比缩放，窗口随盘联动。
    private var carMachineGeom: CarMachineGeom? {
        let shape = windowShape ?? .arc
        guard shape.isCarMachineFamily else { return nil }
        let sw = w > 0 ? w : size.width
        let sh = h > 0 ? h : size.height
        // arc 需盘心盘径（弧跟随表盘）；其余三种按 852×393 画布 meet 缩放，不依赖盘。
        // 盘位缺失时给画布默认值，保证四种形状都能独立渲染。
        let lc = leftDiscCenterX ?? (178 / CarMachineGeom.canvasW)
        let rc = rightDiscCenterX ?? (675 / CarMachineGeom.canvasW)
        let rad = discRadius ?? (114 / CarMachineGeom.canvasW)
        let cyL = discCenterY * sh
        let cyR = rightDiscCenterY * sh
        let faceR = rad * sw
        let rArc = faceR * CarMachineGeom.arcRatio
        return CarMachineGeom(kind: shape, W: sw, H: sh,
                              CLx: lc * sw, CRx: rc * sw,
                              CLy: cyL, CRy: cyR,
                              rArc: rArc)
    }

    /// 【v2.2.3】旧束腰形固定内收（waist 专用，保留手绘造型）
    private func waistInsets(_ rect: CGRect) -> (left: CGFloat, right: CGFloat) {
        let v = rect.width * 0.16
        return (v, v)
    }

    /// 【v2.2.1 / v2.2.3】统一开窗路径：mask / 描边 / 热区共用，保证边缘完全一致。
    /// fitDisc=贴盘圆弧采样；waist=固定束腰贝塞尔；其余=圆角矩形/椭圆。
    private func windowPath(_ rect: CGRect) -> Path {
        let shape = windowShape ?? .arc
        var path = Path()
        if shape == .circle || shape == .ellipse {
            path.addEllipse(in: rect)
            return path
        }
        if shape == .fitDisc, let g = fullDiscGeom {
            return g.path()
        }
        if shape.isCarMachineFamily, let g = carMachineGeom {
            return g.path()
        }
        if shape == .waist {
            return buildWaistPath(rect, leftInset: waistInsets(rect).left,
                                  rightInset: waistInsets(rect).right,
                                  corner: windowCorner(for: rect))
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

    /// 【v2.2.1 / v2.2.5】背景点击热区：整屏挖掉开窗(even-odd)，点击窗外氛围区换肤。
    private var backgroundHitLayer: some View {
        let r = windowRect(size)
        let shp = windowShape ?? .arc
        let ins = waistInsets(r)
        return Color.clear
            .frame(width: w, height: h)
            .contentShape(BackgroundHitShape(win: r,
                                             shape: shp,
                                             corner: windowCorner(for: r),
                                             leftInset: ins.left, rightInset: ins.right,
                                             disc: fullDiscGeom,
                                             carMachine: carMachineGeom), eoFill: true)
            .onTapGesture { onBackgroundTap?() }
    }

    /// 【v2.1.9】开窗透明交互热区：点击切换形状样式，垂直拖动调节大小，位置不变。
    private var windowInteraction: some View {
        let r = windowRect(size)
        let shp = windowShape ?? .arc
        let ins = waistInsets(r)
        return Rectangle()
            .fill(Color.clear)
            .frame(width: r.width, height: r.height)
            .position(x: r.midX, y: r.midY)
            // 【v2.2.3】热区贴合开窗实际轮廓（贴盘/束腰内凹处不误触），与 mask/描边完全同一路径
            .contentShape(WindowHitShape(shape: shp, corner: windowCorner(for: r),
                                         leftInset: ins.left, rightInset: ins.right,
                                         disc: fullDiscGeom,
                                         carMachine: carMachineGeom))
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
                    .onEnded { _ in
                        resizeStartY = 0
                        // 【v2.18.4】拖动结束通知外部统一落盘
                        onWindowScaleDragEnded?()
                    }
            )
    }

    /// 开窗矩形（按 Canvas 实际 size 用比例换算，横竖屏自适应；w/h 为 0 时兜底）
    /// v2.1.5：乘 windowScale 微调倍率，实现开窗大小连续可调
    private func windowRect(_ s: CGSize) -> CGRect {
        let sw = s.width > 0 ? s.width : w
        let sh = s.height > 0 ? s.height : h
        let scale = CGFloat(windowScale)

        // 【v2.2.2】中心锚点：以未缩放时的开窗中心为固定锚点，缩放时上下/左右同时扩展，
        // 修复旧版 wy 写死导致"只往下长、上面不动"的问题。
        let baseW = sw * windowSize.widthRatio
        let baseH = sh * windowSize.heightRatio
        let anchorX = sw / 2                    // 水平永远正中
        let anchorY = sh * 0.245 + baseH / 2    // 未缩放开窗的垂直中心

        // 【v2.2.5】全屏贴盘：开窗矩形 = 整屏，腰由 FullDiscGeom 在路径层"咬"出，
        // 不再用中间小窗。这样地图铺满整屏，双盘浮在地图上、腰线贴盘。
        if (windowShape ?? .arc) == .fitDisc {
            return CGRect(x: 0, y: 0, width: sw, height: sh)
        }
        // 【v2.16.1 车机开窗模板】同 fitDisc：几何由 CarMachineGeom 独立路径定义，矩形给整屏
        if (windowShape ?? .arc).isCarMachineFamily {
            return CGRect(x: 0, y: 0, width: sw, height: sh)
        }

        var ww: CGFloat
        var wh: CGFloat
        switch (windowShape ?? .arc) {
        case .circle, .square:
            let side = min(baseW, baseH) * scale
            ww = side; wh = side
        case .ellipse:
            ww = baseW * scale * 1.12
            wh = baseH * scale * 0.82
        case .rectangle:
            ww = baseW * scale * 0.78
            wh = baseH * scale * 1.12
        case .capsule, .arc, .round, .waist, .fitDisc,
             .carMachine, .carRound, .carSquare, .carCircle:
            ww = baseW * scale
            wh = baseH * scale
        }
        return CGRect(x: anchorX - ww / 2, y: anchorY - wh / 2, width: ww, height: wh)
    }

    /// 开窗主题色玻璃描边（v2.1.4 加强：参考图那种清晰可见的金色/主题色圆角框）
    /// 四层：深色外衬(对比) → 主题色辉光 → 主题色主线 → 白色内高光
    private var windowBorder: some View {
        Canvas { ctx, s in
            let r = windowRect(s)

            func path(_ rect: CGRect, _ inset: CGFloat) -> Path {
                if (windowShape ?? .arc) == .fitDisc, let g = fullDiscGeom {
                    return g.path(inset: inset)
                }
                if (windowShape ?? .arc).isCarMachineFamily, let g = carMachineGeom {
                    return g.path(inset: inset)
                }
                return windowPath(rect.insetBy(dx: -inset, dy: -inset))
            }

            // 【v2.2.6】盘窗融合：贴盘腰线弧段画宽柔主题色辉光，连接圆盘辉光与开窗描边、消除黑缝
            if (windowShape ?? .arc) == .fitDisc, let g = fullDiscGeom {
                let arcs = g.waistArcs()
                ctx.stroke(arcs.left, with: .color(accentColor.opacity(0.22)), lineWidth: 22)
                ctx.stroke(arcs.right, with: .color(accentColor.opacity(0.22)), lineWidth: 22)
                ctx.stroke(arcs.left, with: .color(accentColor.opacity(0.34)), lineWidth: 10)
                ctx.stroke(arcs.right, with: .color(accentColor.opacity(0.34)), lineWidth: 10)
            }
            // 【v2.16.0 车机贴盘弧】仅 arc 形状两段贴盘弧画柔辉光，与盘边辉光连成一片
            if (windowShape ?? .arc) == .carMachine, let g = carMachineGeom {
                let arcs = g.waistArcs()
                ctx.stroke(arcs.left, with: .color(accentColor.opacity(0.22)), lineWidth: 22)
                ctx.stroke(arcs.right, with: .color(accentColor.opacity(0.22)), lineWidth: 22)
                ctx.stroke(arcs.left, with: .color(accentColor.opacity(0.34)), lineWidth: 10)
                ctx.stroke(arcs.right, with: .color(accentColor.opacity(0.34)), lineWidth: 10)
            }
            // 【v2.16.1】其余三种车机形状：沿中央裸露区外缘画一道柔辉光
            if let shp = windowShape, shp != .carMachine, shp.isCarMachineFamily, let g = carMachineGeom {
                let edge = g.path(inset: -6)
                ctx.stroke(edge, with: .color(accentColor.opacity(0.20)), lineWidth: 16)
                ctx.stroke(edge, with: .color(accentColor.opacity(0.30)), lineWidth: 7)
            }

            if appleStyle {
                // 【v2.18.32】苹果风开窗：极简细白边 + 极淡阴影，完全照搬苹果地图的干净观感
                ctx.stroke(path(r, -1),
                           with: .color(Color.black.opacity(0.14)), lineWidth: 5)
                ctx.stroke(path(r, 0),
                           with: .color(Color.white.opacity(0.85)), lineWidth: 1.8)
            } else {
                // 1) 深色外衬：让边框在亮色地图上也有清晰轮廓
                ctx.stroke(path(r, -3.5),
                           with: .color(Color.black.opacity(0.55)), lineWidth: 4.5)
                // 2) 主题色外辉光
                ctx.stroke(path(r, -2),
                           with: .color(accentColor.opacity(0.30)), lineWidth: 9)
                // 3) 主题色主线（明显，参考图的金色描边）
                ctx.stroke(path(r, 0),
                           with: .color(accentColor.opacity(0.95)), lineWidth: 2.6)
                // 4) 白色内高光
                ctx.stroke(path(r, 2.2),
                           with: .color(Color.white.opacity(0.45)), lineWidth: 1.0)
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

/// 【v2.2.7】全屏贴盘开窗几何（盘窗无缝版 · 单一几何源）。
/// 开窗 = 整屏矩形被左右双盘"咬"出腰：四角顺手机圆角、两段 sin 连续收腰、贴盘段精确盘弧。
/// 无缝关键：腰线在盘附近**内收进实心盘面**（bite = R*0.985 < R，盘面不透明可完整覆盖边界），
/// 且左右各用自己的盘心 CLy/CRy —— 拖动任一盘，对应腰线同步跟随，盘面盖住开窗边界，绝无缝。
/// R 是盘面半径；windowScale 只调中段腰线松紧(waistTight)，不改变贴盘咬合半径 → 缩放窗盘不动、也不脱缝。
private struct FullDiscGeom {
    let W: CGFloat, H: CGFloat
    let CLx: CGFloat, CRx: CGFloat          // 左/右盘心 x（绝对 px）
    let CLy: CGFloat, CRy: CGFloat          // 【v2.2.7】左/右盘心 y（各自独立，默认相同）
    let R: CGFloat                          // 盘面半径（绝对 px）
    let bite: CGFloat                       // 腰线咬合半径（绝对 px）= R * biteRatio，贴盘无缝
    let corner: CGFloat                     // 手机圆角（绝对 px）
    let p: CGFloat                          // 丝滑度（sin^p）
    let waistTight: CGFloat                 // 中段腰线松紧（windowScale，仅调中段不碰贴盘弧）

    /// 两段 sin：腰峰严格落在给定盘心 cy，顶/底=0、腰=1；两端导数为 0 → 切线水平贴手机边框。
    func shape(_ y: CGFloat, cy: CGFloat) -> CGFloat {
        let s: CGFloat
        if y <= cy { s = sin(.pi / 2 * max(0, y) / max(1, cy)) }
        else       { s = sin(.pi / 2 * max(0, H - y) / max(1, H - cy)) }
        return pow(max(0, s), p)
    }
    /// 手机左上角圆弧基线（顶角切点 → 左边切点）
    func edgeL(_ y: CGFloat) -> CGFloat {
        if corner <= 0 { return 0 }
        if y < corner { let t = corner - y; return corner - sqrt(max(0, corner * corner - t * t)) }
        if y > H - corner { let t = y - (H - corner); return corner - sqrt(max(0, corner * corner - t * t)) }
        return 0
    }
    /// 手机右上角圆弧基线
    func edgeR(_ y: CGFloat) -> CGFloat {
        if corner <= 0 { return W }
        if y < corner { let t = corner - y; return W - corner + sqrt(max(0, corner * corner - t * t)) }
        if y > H - corner { let t = y - (H - corner); return W - corner + sqrt(max(0, corner * corner - t * t)) }
        return W
    }
    /// 中段 sin 腰线的目标 x（比手机边框更内收的程度由 waistTight 微调）。
    /// waistTight>1 略内收（窗更小/腰更深），<1 略外放（窗更大/腰更浅）—— 仅影响中段，贴盘弧不受影响。
    func midWaistL() -> CGFloat { CLx + bite * waistTight }
    func midWaistR() -> CGFloat { CRx - bite * waistTight }

    /// 左边界 x(y)：角→腰连续 sin 曲线，贴盘段(y≈CLy)精确咬合盘外沿圆弧。
    func leftX(_ y: CGFloat) -> CGFloat {
        let sh = shape(y, cy: CLy), edge = edgeL(y), waist = midWaistL()
        var x = edge + (waist - edge) * sh
        let d = y - CLy
        if abs(d) < bite {
            // 盘外沿圆弧：bite 落在 bezel 描边带内，盘的金边正好盖住这条边界 → 无缝。
            let disc = CLx + sqrt(max(0, bite * bite - d * d))
            // 过渡权重：贴盘中心附近完全用精确盘弧，远离盘时平滑接回 sin 腰线。
            let q = min(max((abs(d) / bite - 0.38) / 0.62, 0), 1)
            let wt = q * q * (3 - 2 * q)
            x = disc * (1 - wt) + x * wt
        }
        return x
    }
    /// 右边界 x(y)：镜像，用右盘自己的 CRy。
    func rightX(_ y: CGFloat) -> CGFloat {
        let sh = shape(y, cy: CRy), edge = edgeR(y), waist = midWaistR()
        var x = edge + (waist - edge) * sh
        let d = y - CRy
        if abs(d) < bite {
            let disc = CRx - sqrt(max(0, bite * bite - d * d))
            let q = min(max((abs(d) / bite - 0.38) / 0.62, 0), 1)
            let wt = q * q * (3 - 2 * q)
            x = disc * (1 - wt) + x * wt
        }
        return x
    }
    /// 采样闭合路径（步长 2pt，2x/3x 屏足够平滑）。单一路径供开窗/描边/热区共用。
    /// inset>0 向内缩（描边内高光），<0 向外扩（描边外衬/辉光）。
    func path(inset: CGFloat = 0) -> Path {
        var path = Path()
        let step: CGFloat = 2
        func lx(_ y: CGFloat) -> CGFloat { leftX(y) + inset }
        func rx(_ y: CGFloat) -> CGFloat { rightX(y) - inset }
        let top = max(0, inset), bottom = max(0, H - inset)
        path.move(to: CGPoint(x: lx(top), y: top))
        path.addLine(to: CGPoint(x: rx(top), y: top))
        var y = top
        while y < bottom { y = min(y + step, bottom); path.addLine(to: CGPoint(x: rx(y), y: y)) }
        path.addLine(to: CGPoint(x: lx(bottom), y: bottom))
        y = bottom
        while y > top { y = max(y - step, top); path.addLine(to: CGPoint(x: lx(y), y: y)) }
        path.closeSubpath()
        return path
    }

    /// 【v2.2.7】左右贴盘腰线弧段：左弧绕左盘心、右弧绕右盘心（独立），供盘窗融合光晕用。
    /// 贴盘弧段画宽柔主题色辉光，把圆盘辉光与开窗描边连成一片、消除黑缝。
    func waistArcs() -> (left: Path, right: Path) {
        var lp = Path(), rp = Path()
        let step: CGFloat = 2
        let ly0 = max(0, CLy - bite), ly1 = min(H, CLy + bite)
        var y = ly0
        lp.move(to: CGPoint(x: leftX(ly0), y: ly0))
        while y < ly1 { y = min(y + step, ly1); lp.addLine(to: CGPoint(x: leftX(y), y: y)) }
        let ry0 = max(0, CRy - bite), ry1 = min(H, CRy + bite)
        y = ry0
        rp.move(to: CGPoint(x: rightX(ry0), y: ry0))
        while y < ry1 { y = min(y + step, ry1); rp.addLine(to: CGPoint(x: rightX(y), y: y)) }
        return (lp, rp)
    }
}

/// 【v2.16.0 车机贴盘开窗几何】来自换肤台 852×393 画布的 arc 开窗数据。
/// 【v2.16.1 车机开窗模板】按 852×393 设计画布精确实现四种开窗形状。
/// 四种形状都返回「中央地图裸露区」路径，与 .circle/.square 约定一致：
/// mask = 外框矩形 + 本路径，even-odd 挖空中央 → 中央露地图，两侧壁纸/装饰由皮肤自带。
///
/// 规格来源：开窗数据.json（console-skin 引擎）
///  · arc      贴盘弧：rArc=R_OUT+min(spread,6)=130.7；左弧 -58°→+58°、右弧 238°→122°；跟随盘心盘径
///  · round    圆角方窗：mid 档 mapHalfW=132，左块到 x=294、右块从 x=558
///  · square   居中小方块：洞 (326,90.5)-(526,302.5)、r=22，evenodd 挖洞
///  · circle   圆形开窗：rWin=156(mid)、圆心(426,196.5)，dx=sqrt(r²-CY²)（默认档不触边）
private struct CarMachineGeom {
    static let arcRatio: CGFloat = 130.7 / 114.0   // rArc / rFace
    static let canvasW: CGFloat = 852
    static let canvasH: CGFloat = 393

    let kind: WindowShape
    let W: CGFloat, H: CGFloat
    let CLx: CGFloat, CRx: CGFloat, CLy: CGFloat, CRy: CGFloat
    let rArc: CGFloat

    // —— meet 等比缩放（min(W/852,H/393) 居中，留边由 wash 底色补）——
    private var scale: CGFloat { min(W / CarMachineGeom.canvasW, H / CarMachineGeom.canvasH) }
    private var offX: CGFloat { (W - CarMachineGeom.canvasW * scale) / 2 }
    private var offY: CGFloat { (H - CarMachineGeom.canvasH * scale) / 2 }
    private func px(_ x: CGFloat) -> CGFloat { offX + x * scale }
    private func py(_ y: CGFloat) -> CGFloat { offY + y * scale }
    private func pl(_ v: CGFloat) -> CGFloat { v * scale }

    // arc 弧端点（跟随盘心盘径）
    private var cosA: CGFloat { cos(58 * .pi / 180) }   // ≈0.530
    private var sinA: CGFloat { sin(58 * .pi / 180) }   // ≈0.848

    /// 中央地图裸露区（供 mask/描边/热区共用）。inset>0 为描边外扩。
    func path(inset: CGFloat = 0) -> Path {
        switch kind {
        case .carRound:   return roundPath(inset: inset)
        case .carSquare:  return squarePath(inset: inset)
        case .carCircle:  return circlePath(inset: inset)
        default:          return arcPath(inset: inset)   // .carMachine
        }
    }

    // ① arc 贴盘弧：地图区上下贯通画布顶底，左右被两盘弧咬出凹口。
    // 【v2.16.3 修正】旧版把顶边封在 y=55.2、底边封在 y=276.8，导致上下约 44% 屏高变成壁纸，
    // 与参考图（顶栏/导航卡片/Dock 背后都是地图，壁纸只在左右两条竖带）严重不符。
    // 现按 JSON 的 leftMaskPath/rightMaskPath：地图区顶底贯通全宽，仅左右两段斜线+弧咬入。
    private func arcPath(inset: CGFloat) -> Path {
        var p = Path()
        let rad = rArc + inset
        let cA = cosA, sA = sinA
        let laT = CGPoint(x: CLx + rad * cA, y: CLy - rad * sA)  // 左弧上端
        let laB = CGPoint(x: CLx + rad * cA, y: CLy + rad * sA)  // 左弧下端
        let laM = CGPoint(x: CLx + rad, y: CLy)                  // 左弧最右凸点
        let rbT = CGPoint(x: CRx - rad * cA, y: CRy - rad * sA)  // 右弧上端
        let rbB = CGPoint(x: CRx - rad * cA, y: CRy + rad * sA)  // 右弧下端
        let rbM = CGPoint(x: CRx - rad, y: CRy)                  // 右弧最左凸点
        // 逆时针闭合：顶边贯通 → 左斜线 → 左弧咬入 → 左斜线 → 底边贯通 → 右斜线 → 右弧咬入 → 右斜线
        p.move(to: CGPoint(x: -2, y: -2))
        p.addLine(to: laT)                                        // 左上斜线（leftMaskPath 顶边）
        p.addArc(tangent1End: laM, tangent2End: laB, radius: rad) // 左弧向右咬（贴左盘）
        p.addLine(to: CGPoint(x: -2, y: H + 2))                   // 左下斜线
        p.addLine(to: CGPoint(x: W + 2, y: H + 2))                // 底边贯通全宽
        p.addLine(to: rbB)                                        // 右下斜线
        p.addArc(tangent1End: rbM, tangent2End: rbT, radius: rad) // 右弧向左咬（贴右盘）
        p.addLine(to: CGPoint(x: W + 2, y: -2))                   // 右上斜线
        p.closeSubpath()                                          // 顶边贯通全宽
        return p
    }

    // ② round 圆角方窗：左右矩形墙之间 x∈[294,558]，顶底贯通（全高）
    private func roundPath(inset: CGFloat) -> Path {
        var p = Path()
        let left = px(CarMachineGeom.mapLeft) - inset
        let right = px(CarMachineGeom.mapRight) + inset
        p.addRect(CGRect(x: left, y: -2, width: right - left, height: H + 4))
        return p
    }

    // ③ square 居中小方块：evenodd 洞 (326,90.5)-(526,302.5)、r=22（meet 缩放）
    private func squarePath(inset: CGFloat) -> Path {
        var p = Path()
        let x = px(326) - inset, y = py(90.5) - inset
        let w = pl(200) + inset * 2, hgt = pl(212) + inset * 2
        let r = max(0, pl(22) + inset)
        p.addRoundedRect(in: CGRect(x: x, y: y, width: w, height: hgt),
                         cornerSize: CGSize(width: r, height: r))
        return p
    }

    // ④ circle 圆窗：圆心(426,196.5)、rWin=156（meet 等比 → 正圆，不触边）
    private func circlePath(inset: CGFloat) -> Path {
        var p = Path()
        let cx = px(426), cy = py(196.5)
        let rad = pl(156) + inset
        p.addEllipse(in: CGRect(x: cx - rad, y: cy - rad, width: rad * 2, height: rad * 2))
        return p
    }

    // mapHalfW=132（mid 档）：左墙内沿=426-132=294，右墙内沿=426+132=558
    static let mapLeft: CGFloat = 426 - 132
    static let mapRight: CGFloat = 426 + 132

    /// 左右贴盘弧段（仅供 arc 的主题色辉光连接盘边；其余形状返回空）
    func waistArcs() -> (left: Path, right: Path) {
        var lp = Path(), rp = Path()
        guard kind == .carMachine else { return (lp, rp) }
        let laT = CGPoint(x: CLx + rArc * cosA, y: CLy - rArc * sinA)
        let laB = CGPoint(x: CLx + rArc * cosA, y: CLy + rArc * sinA)
        let laM = CGPoint(x: CLx + rArc, y: CLy)
        let rbT = CGPoint(x: CRx - rArc * cosA, y: CRy - rArc * sinA)
        let rbB = CGPoint(x: CRx - rArc * cosA, y: CRy + rArc * sinA)
        let rbM = CGPoint(x: CRx - rArc, y: CRy)
        lp.move(to: laT); lp.addArc(tangent1End: laM, tangent2End: laB, radius: rArc)
        rp.move(to: rbT); rp.addArc(tangent1End: rbM, tangent2End: rbB, radius: rArc)
        return (lp, rp)
    }
}

/// 【v2.2.3】固定束腰路径（文件级，waist 手绘造型 / fitDisc 无盘几何兜底共用）
private func buildWaistPath(_ rect: CGRect, leftInset li: CGFloat, rightInset ri: CGFloat,
                            corner r: CGFloat) -> Path {
    var path = Path()
    let w = rect.width, h = rect.height
    let insetL = min(max(0, li), w * 0.42)
    let insetR = min(max(0, ri), w * 0.42)
    let midY = rect.midY
    let neck = h * 0.26
    path.move(to: CGPoint(x: rect.minX + r, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
    path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + r),
                      control: CGPoint(x: rect.maxX, y: rect.minY))
    path.addCurve(to: CGPoint(x: rect.maxX - insetR, y: midY),
                  control1: CGPoint(x: rect.maxX, y: rect.minY + neck),
                  control2: CGPoint(x: rect.maxX - insetR, y: midY - neck))
    path.addCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - r),
                  control1: CGPoint(x: rect.maxX - insetR, y: midY + neck),
                  control2: CGPoint(x: rect.maxX, y: rect.maxY - neck))
    path.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY),
                      control: CGPoint(x: rect.maxX, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
    path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r),
                      control: CGPoint(x: rect.minX, y: rect.maxY))
    path.addCurve(to: CGPoint(x: rect.minX + insetL, y: midY),
                  control1: CGPoint(x: rect.minX, y: rect.maxY - neck),
                  control2: CGPoint(x: rect.minX + insetL, y: midY + neck))
    path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY + r),
                  control1: CGPoint(x: rect.minX + insetL, y: midY - neck),
                  control2: CGPoint(x: rect.minX, y: rect.minY + neck))
    path.addQuadCurve(to: CGPoint(x: rect.minX + r, y: rect.minY),
                      control: CGPoint(x: rect.minX, y: rect.minY))
    path.closeSubpath()
    return path
}

/// 【v2.2.1 / v2.2.3】开窗热区形状：贴合实际开窗轮廓（含贴盘/束腰内凹），避免点到内凹处误触发。
private struct WindowHitShape: Shape {
    var shape: WindowShape
    var corner: CGFloat
    var leftInset: CGFloat = 0
    var rightInset: CGFloat = 0
    var disc: FullDiscGeom? = nil
    var carMachine: CarMachineGeom? = nil
    func path(in rect: CGRect) -> Path {
        if shape == .circle || shape == .ellipse {
            var p = Path(); p.addEllipse(in: rect); return p
        }
        if shape == .fitDisc, let g = disc {
            return g.path()
        }
        if shape.isCarMachineFamily, let g = carMachine {
            return g.path()
        }
        if shape == .waist {
            return buildWaistPath(rect, leftInset: leftInset, rightInset: rightInset, corner: corner)
        }
        var p = Path()
        p.addRoundedRect(in: rect, cornerSize: CGSize(width: max(0, corner), height: max(0, corner)))
        return p
    }
}

/// 【v2.2.1 / v2.2.3】背景热区形状：全屏矩形挖掉开窗，even-odd 填充只保留窗外区域。
private struct BackgroundHitShape: Shape {
    var win: CGRect
    var shape: WindowShape
    var corner: CGFloat
    var leftInset: CGFloat = 0
    var rightInset: CGFloat = 0
    var disc: FullDiscGeom? = nil
    var carMachine: CarMachineGeom? = nil
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        let inner = WindowHitShape(shape: shape, corner: corner,
                                   leftInset: leftInset, rightInset: rightInset,
                                   disc: disc, carMachine: carMachine).path(in: win)
        path.addPath(inner)
        return path  // 配合 contentShape(eoFill:true) 挖空开窗区域
    }
}
