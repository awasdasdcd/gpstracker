import SwiftUI

/// 车速表页：左右两块表盘浮在地图"开窗"上，顶部日期 + 行程数据
struct SpeedometerView: View {

    /// 导航进行中：隐藏为巡航地图设计的缩放控件，避免与高德导航视图自带控件重叠
    var navigationActive: Bool = false

    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var cruise: CruiseService

    @ObservedObject private var battery = BatteryMonitor.shared
    @ObservedObject private var road = RoadService.shared
    @ObservedObject private var wallpaper = WallpaperManager.shared
    @ObservedObject private var navi = NavigationService.shared
    /// 【v2.18.26】统一动态特效事件源（只读速度/事件，不改速度逻辑）
    @ObservedObject private var dynFx = DynamicFxService.shared
    /// 【v2.18.30】QQ 宠物式行为服务（纯视觉，不改测速）
    @ObservedObject private var petBehavior = PetBehaviorService.shared

    // 【v2.18.32】苹果车机风：取消雷达扫描（左盘改经典刻度盘）+ 双盘毛玻璃透明透出壁纸
    /// 车机模式下强制经典盘（无雷达扫描扇形），其余模式保持用户选择
    private var effectiveDialStyle: DialStyle {
        settings.carMachineEnabled ? .classic : settings.dialStyle
    }
    /// 车机模式下双盘用毛玻璃透明（透出山水壁纸，读数仍清晰），其余模式保持用户选择
    private var effectiveTransparency: DialTransparency {
        settings.carMachineEnabled ? .frosted : settings.dialTransparency
    }

    /// 当前皮肤的粒子参数（皮肤包可覆盖，0=用默认）
    private var currentParticleCount: Int {
        CustomSkinManager.shared.skin?.particleCount ?? 0
    }
    private var currentParticleSpeed: Double {
        CustomSkinManager.shared.skin?.particleSpeed ?? 0
    }
    /// 车速联动强度：皮肤开关 speedReactive 关闭时为 0（不联动）
    private var currentSpeedIntensity: Double {
        if !currentSpeedReactiveEnabled { return 0 }
        return dynFx.speedIntensity
    }
    /// 皮肤 speedReactive 开关（空/1/on = 开）
    private var currentSpeedReactiveEnabled: Bool {
        let s = CustomSkinManager.shared.skin?.speedReactive ?? ""
        return !(s == "0" || s == "off" || s == "false")
    }
    /// 皮肤 triggerFx 开关（空/1/on = 开）
    private var currentTriggerEnabled: Bool {
        let s = CustomSkinManager.shared.skin?.triggerFx ?? ""
        return !(s == "0" || s == "off" || s == "false")
    }
    /// 【v2.18.27】桌面宠物表情样式（内置优先于皮肤字段）：
    /// 皮肤 petFace 显式写 0/off = 强制关闭；写样式名 = 用皮肤样式；
    /// 留空 = 回退到 App 内置开关（默认开）。
    private var currentPetStyle: String? {
        let s = CustomSkinManager.shared.skin?.petFace ?? ""
        if s == "0" || s == "off" || s == "false" { return nil }   // 皮肤强制关闭
        if !s.isEmpty { return (s == "1" || s == "true") ? "robot" : s }  // 皮肤指定样式
        return settings.petFaceEnabled ? settings.petFaceStyle : nil      // 内置开关
    }
    /// 宠物表情边长：皮肤 petSize > 0 用皮肤值，否则用内置设置值。
    private func petSize(faceR: CGFloat) -> CGFloat {
        let skinRatio = CustomSkinManager.shared.skin?.petSize ?? 0
        let r = skinRatio > 0 ? skinRatio : settings.petFaceSize
        return faceR * 2 * min(0.85, max(0.25, r > 0 ? r : 0.52))
    }
    /// 宠物主题色：皮肤 petColor 显式色优先，否则跟随 accent；两者皆空返回 nil（按样式默认青/橘）
    private var petAccent: Color? {
        let explicit = settings.petColorEffective
        let hex = explicit.isEmpty ? (CustomSkinManager.shared.skin?.accent ?? "") : explicit
        guard !hex.isEmpty else { return nil }
        return Self.petColor(hex: hex)
    }
    /// 皮肤 petX/petY 位置（相对左盘中心的盘半径倍数），由 AppSettings 统一解析
    private var petOffsetX: CGFloat { CGFloat(settings.petPosXEffective) }
    private var petOffsetY: CGFloat { CGFloat(settings.petPosYEffective) }
    /// 配置宠物行为开关（皮肤显式优先，否则 App 设置）+ 注入实时车速
    private func syncPetBehavior() {
        petBehavior.configure(
            skinAuto: CustomSkinManager.shared.skin?.petAuto ?? "",
            skinStats: CustomSkinManager.shared.skin?.petStats ?? "",
            skinBubbles: CustomSkinManager.shared.skin?.petBubbles ?? "",
            appAuto: settings.petAutoEnabled,
            appStats: settings.petStatsEnabled,
            appBubbles: settings.petBubblesEnabled,
            lines: settings.petLinesEffective
        )
        petBehavior.update(speed: loc.speedKmh)
    }
    private static func petColor(hex: String) -> Color {
        let fallback = Color(red: 0.13, green: 0.78, blue: 0.84)
        var h = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return fallback }
        return Color(red: Double((v >> 16) & 0xff) / 255,
                     green: Double((v >> 8) & 0xff) / 255,
                     blue: Double(v & 0xff) / 255)
    }

    @State private var gestureScale: Double = 1.0
    @State private var lastStoredScale: Double = 1.0
    @State private var dragStartY: CGFloat = 0
    @State private var dragStartOffset: Double = 0
    @State private var dragStartX: CGFloat = 0
    @State private var dragStartOffsetX: Double = 0
    /// 【v2.1.3】本次拖动作用于右盘（音乐）还是左盘（车速），按拖动起点落在左/右半屏判断
    @State private var dragIsRight = false

    /// 【v2.7.0】彻底取消网页皮肤：横竖屏一律使用原生表盘（真实地图 + 双盘 + 图标）。
    /// 网页皮肤（WebView embed）曾导致中间白底、导入红蓝掌机看不到效果，现已完全移除。
    var body: some View {
        // 【v2.11.5】订阅皮肤重绘令牌：skinVersion 变化时强制本视图重算，
        // 让下方所有读 CustomSkinManager.shared.skin 的计算属性拿到新皮肤值。
        let _ = settings.skinVersion
        // 【v2.18.33】苹果车机风·全面复刻：车机模式且非导航时整体替换为胶囊车机屏。
        // 【v2.18.50】移除 EVA01 皮肤；卡通可爱皮肤独立入口（不再依赖苹果车机风，默认开）。
        // 导航时仍回退原生双盘（让位高德导航 HUD/车道）。
        if (settings.carMachineEnabled || settings.cuteSkinEnabled) && !navigationActive {
            AppleCarDashboardView()
                .environmentObject(loc)
                .environmentObject(stats)
                .environmentObject(settings)
                .environmentObject(cruise)
        } else {
            nativeBody
            // 【v2.11.9 导航触摸透传】导航时整个表盘视图不接收触摸，
            // 让开窗内地图的拖动/缩放/点击全部透传给底层高德 DriveView。
            // 导航中表盘纯显示（速度/音乐/转向），无需交互；顶部/结束按钮在 RootView 的 naviHud 层，不受影响。
                .allowsHitTesting(!navigationActive)
        }
    }

    /// 【v2.7.2】音乐盘调色板：红蓝掌机（fx=console）时右盘走 Joy-Con 红主题，
    /// 左盘仍用青色，实现网页原版"左青右红"。其余皮肤两盘保持一致，行为不变。
    private var musicPalette: SkinPalette {
        settings.currentSkinFx == "console" ? settings.effectivePalette.joyConRed() : settings.effectivePalette
    }

    /// 【v2.8.0】深色游戏氛围层是否显示：仅红蓝掌机（fx=console）+ 设置开关开启时。
    private var showsConsoleGameLayer: Bool {
        settings.darkGameMode && settings.currentSkinFx == "console"
    }

    /// 【v2.9.0】数据驱动装饰层是否显示：皮肤 motion 为已知装饰标识时。
    /// 与 console 游戏层互斥（console 有自己的 HUD 层）。
    /// 【v2.10.0】若皮肤带 decorJSON（通用渲染器数据），优先走 GenericDecorLayer，
    /// 不再走 switch 写死的 SkinDecorLayer，避免重复渲染。
    private var showsGenericDecorLayer: Bool {
        !showsConsoleGameLayer && settings.currentDecorDoc != nil
    }
    private var showsSkinDecorLayer: Bool {
        !showsConsoleGameLayer && !showsGenericDecorLayer && SkinDecorLayer.supports(settings.currentSkinMotion)
    }

    private var nativeBody: some View {
        GeometryReader { geo in
            // 基准半径 × 用户捏合缩放（v2.0.5）
            let baseR = geo.size.width * 0.134
            let effectiveScale = lastStoredScale * gestureScale
            // 【v2.11.11】导航全屏专注模式：导航时地图铺满、双盘缩小移到两下角。
            let naviFullscreen = navigationActive && settings.naviFullscreenFocus
            // 【v2.1.3】导航中双盘自动缩小，把视野让给导航路线；退出导航自动恢复。
            // 全屏专注模式下进一步缩小到 0.52，作为半透明悬浮小盘。
            let navFactor: CGFloat = naviFullscreen ? 0.52 : (navigationActive ? 0.78 : 1.0)
            // 【v2.1.7】贴盘精细调节：外圈/盘面倍率（来自换肤台 SLIDER_GROUPS）
            let fineFactor = (CGFloat(settings.dialOuterScale) + CGFloat(settings.dialFaceScale)) / 2
            // 【v2.2.3 修正】开窗与双盘各自独立缩放：盘半径只由 dialScale 决定，
            // 开窗拖动缩放(windowScale)不再带动表盘/音乐盘。
            let faceR = baseR * CGFloat(effectiveScale) * navFactor * fineFactor
            // 左右盘各自独立位置（v2.1.3）：左盘 dialOffsetX/Y，右盘 dialRightOffsetX/Y
            // 【v2.18.54】Motuan 伙伴尺寸
            let buddySize = min(geo.size.width * 0.13, 76)
            let dyL = geo.size.height * CGFloat(settings.dialOffsetY)
            let dxL = geo.size.width * CGFloat(settings.dialOffsetX)
            let dyR = geo.size.height * CGFloat(settings.dialRightOffsetY)
            let dxR = geo.size.width * CGFloat(settings.dialRightOffsetX)
            let centerYL = geo.size.height * 0.422 + dyL
            let centerYR = geo.size.height * 0.422 + dyR
            // 【v2.11.11】导航全屏专注：双盘缩到左下/右下角悬浮，避开顶部导航条与右下结束按钮。
            // 结束按钮在右下角底部，音乐盘中心抬到 0.80h，车速盘对称放 0.80h。
            let speedX = naviFullscreen ? geo.size.width * 0.13 : geo.size.width * 0.209 + dxL
            let speedY = naviFullscreen ? geo.size.height * 0.76 : centerYL
            let musicX = naviFullscreen ? geo.size.width * 0.87 : geo.size.width * 0.792 + dxR
            // 音乐盘略高于车速盘，避开右下角"结束导航"按钮
            let musicY = naviFullscreen ? geo.size.height * 0.72 : centerYR - geo.size.height * 0.002
            /// 悬浮小盘半透明；巡航时完全不透明
            let dialOpacity: Double = naviFullscreen ? 0.82 : 1.0
            /// 位置/缩放切换加平滑动画（导航开始/结束过渡自然）
            let dialAnim = Animation.easeInOut(duration: 0.35)

            ZStack {
                // 氛围遮罩层：地图之上、双盘之下，中间开窗露地图（含自定义壁纸）
                // 【v2.11.11】导航全屏专注模式下不渲染：让高德导航地图铺满全屏，
                // 双盘缩为半透明悬浮小窗（见下方 position），彻底解决开窗边缘遮挡路线/车道的问题。
                if !naviFullscreen {
                    AtmosphereLayer(skin: settings.atmosphere, size: geo.size,
                                    wallpaper: wallpaper.image,
                                    wallpaperName: settings.currentWallpaperName,
                                    washHex: settings.currentWash,
                                    windowShape: settings.effectiveWindowShape,
                                    accentColor: settings.effectivePalette.accent,
                                    windowSize: settings.mapWindowSize,
                                    immersiveTransparent: settings.immersiveTransparent,
                                    appleStyle: settings.carMachineEnabled,
                                    windowScale: settings.windowScale,
                                    // 【v2.2.7 无缝】传入左右盘真实中心 x/y(占屏)、半径(占屏宽)；
                                    // 开窗腰线咬合半径锁定盘面内侧、左右盘心各自独立 → 拖动任一盘对应腰线同步，无缝。
                                    leftDiscCenterX: 0.209 + settings.dialOffsetX,
                                    rightDiscCenterX: 0.792 + settings.dialRightOffsetX,
                                    discCenterY: 0.422 + settings.dialOffsetY,
                                    // 【v2.2.7】右盘独立 Y：开窗右腰线跟随右盘真实位置（含其 -0.002h 视觉偏移），
                                    // 左右盘各自拖动时对应腰线同步移动，杜绝盘窗错位缝。
                                    rightDiscCenterY: 0.422 + settings.dialRightOffsetY - 0.002,
                                    discRadius: 0.134 * CGFloat(effectiveScale) * navFactor * fineFactor,
                                    // 【v2.1.9】开窗交互：导航中禁用（让位高德地图手势），其余场景点击切形状/拖动调大小
                                    onWindowTap: navigationActive ? nil : { settings.cycleWindowShape() },
                                    onWindowScaleDrag: navigationActive ? nil : { delta in
                                        // 【v2.18.4】拖动中暂缓落盘，结束时统一写
                                        settings.isLiveTransforming = true
                                        settings.adjustWindowScale(by: delta)
                                    },
                                    onWindowScaleDragEnded: navigationActive ? nil : {
                                        settings.commitDialTransforms()
                                    },
                                    // 【v2.2.1】点开窗外的背景/边缘切换下一套皮肤（导航中禁用）
                                    // 【v2.18.3 修复】官方库下线后改轮播「已导入的皮肤包」，恢复此前点边缘换肤的手感；
                                    // 无已导入皮肤时 cycleImportedSkin() 内部安全返回，不误触。
                                    onBackgroundTap: navigationActive ? nil : { settings.cycleImportedSkin() })
                        .frame(width: geo.size.width, height: geo.size.height)
                }

                // 【v2.8.1】红蓝掌机深色游戏氛围层：铺满整屏盖住地图（地图透出变暗），
                // 含 HUD/能量条/金币/跑动小人。置于氛围层之上、双盘之下，触摸穿透不挡地图。
                // night 按日夜自适应（白天调亮 wash）；spriteMode 由设置里"掌机角色·金币"选项控制。
                if showsConsoleGameLayer {
                    ConsoleGameLayer(size: geo.size,
                                     intensity: 1.0,
                                     night: AMapMapRepresentable.isNighttime(),
                                     spriteMode: settings.consoleSpriteMode)
                        .frame(width: geo.size.width, height: geo.size.height)
                }

                // 【v2.10.0 B方案】通用数据驱动装饰层：读皮肤 decorJSON，由 GenericDecorLayer
                // 解释执行任意 SVG 元素 + 动画。以后新皮肤只要在网页带 decor 数据，链接导入即出装饰，
                // 无需改 Swift、无需发版（真正的"热推送"）。spriteMode 0 时仍显示静态画面。
                if showsGenericDecorLayer, let doc = settings.currentDecorDoc {
                    // 【v2.13.2】导航时装饰层（书法大字/竖排诗/悬浮歌词）淡成水印，
                    // 让导航箭头、方位尺、车道、车速、乐盘保持清晰；结束导航自动恢复。
                    GenericDecorLayer(doc: doc, fontName: settings.currentDecorFont, dimmed: navigationActive)
                        .frame(width: geo.size.width, height: geo.size.height)
                }

                // 【v2.9.0】按 motion 分发的装饰层（江南烟雨/白地青花），仅当无 decorJSON 时兜底。
                // spriteMode 0=关动效；1/2=开（雨丝/雾/水波持续动画）。
                if showsSkinDecorLayer {
                    SkinDecorLayer(motion: settings.currentSkinMotion,
                                   size: geo.size,
                                   animated: settings.consoleSpriteMode != 0)
                        .frame(width: geo.size.width, height: geo.size.height)
                }

                SpeedDialView(speed: settings.unit.value(fromKmh: loc.speedKmh),
                              maxScale: settings.unit == .kmh ? 180 : 120,
                              unit: settings.unit.short,
                              altitude: loc.altitude,
                              hasFix: loc.hasFix,
                              size: faceR * 2,
                              palette: settings.effectivePalette,
                              lightFace: settings.isLightSkin,
                              skin: settings.skin,
                              style: effectiveDialStyle,
                              needleStyle: settings.needleStyle,
                              needleFx: settings.needleFx,
                              bezelGlowBoost: settings.bezelGlowBoost,
                              rhythm: settings.rhythm,
                              haloStyle: settings.currentSkinFx,
                              roadName: cruise.currentRoad.isEmpty ? road.roadName : cruise.currentRoad,
                              naviEnabled: navigationActive && settings.naviInDialEnabled,
                              naviTurnType: navi.nextTurnType,
                              naviTurnDistance: navi.turnRemainDistance,
                              naviRemainText: navi.naviRemainText,
                              headingRotation: settings.dialRotateWithHeading ? loc.heading : 0,
                              transparency: effectiveTransparency)
                    // 【v2.11.11】天气角标从盘顶移到盘内道路名下方（位置文字下面）。
                    // 盘内道路名在盘心下 0.445r，此处贴底放到约 0.37r 处，紧随其后且不压住中心大数字。
                    .overlay(alignment: .bottom) {
                        WeatherBadge(radius: faceR)
                            .padding(.bottom, faceR * 0.37)
                    }
                    // 【v2.1.4】表盘外装饰框（参考图那圈彩色描边+控制点）
                    .overlay {
                        DialDecorFrame(side: faceR * 2.12,
                                       accent: settings.effectivePalette.accent,
                                       enabled: settings.dialFrameEnabled)
                    }
                    .position(x: speedX, y: speedY)
                    .opacity(dialOpacity)
                    .animation(dialAnim, value: naviFullscreen)

                MusicDialView(size: faceR * 2,
                              batteryLevel: battery.level,
                              charging: battery.charging,
                              // 【v2.7.2】红蓝掌机：右盘走 Joy-Con 红主题，左盘仍青 → 左青右红。
                              palette: musicPalette,
                              lightFace: settings.isLightSkin,
                              skin: settings.skin,
                              lyricsEnabled: settings.lyricsEnabled,
                              face: settings.musicFace,
                              lyricSizeStep: settings.lyricSizeStep,
                              lyricRainbow: settings.lyricRainbow,
                              lyricMarquee: settings.lyricMarquee,
                              lyricDelayStep: settings.lyricDelayStep,
                              haloStyle: settings.currentSkinFx,
                              transparency: effectiveTransparency)
                    // 【v2.2.9】音乐盘边框：0=无 1=经典描边 2=音律跳动
                    .overlay {
                        if settings.musicFrameStyle == 2 {
                            MusicBeatFrame(side: faceR * 2.12,
                                           accent: musicPalette.accent,
                                           playing: NowPlayingService.shared.available && NowPlayingService.shared.playing)
                        } else if settings.musicFrameStyle == 1 {
                            DialDecorFrame(side: faceR * 2.12,
                                           accent: musicPalette.accent,
                                           enabled: true)
                        }
                    }
                    .position(x: musicX, y: musicY)
                    .opacity(dialOpacity)
                    .animation(dialAnim, value: naviFullscreen)

                // 【v2.1.1】开窗中心：本机 GPS 驱动的蓝色箭头车标，随方向实时转动。
                // 【v2.1.7】导航时隐藏：改用高德原生车标（贴真实路线、随镜头跟随），
                // 否则本机固定箭头与路线错位；非导航巡航时仍用本机箭头。
                if !navigationActive {
                    LocalHeadingPuck(heading: loc.heading, size: faceR * 0.30)
                        .position(x: geo.size.width * 0.5, y: geo.size.height * 0.48)
                }

                // 【v2.18.0】四季场景特效：落雪堆积融化 / 落雨顺盘滑落 / 落叶 / 飞花。
                // 铺在双盘之上但触摸穿透；两盘圆心与半径驱动"雪帽/水珠"贴盘效果。
                // 导航时用淡水印逻辑：直接隐藏，避免遮挡车道/红绿灯。
                if !navigationActive {
                    SeasonEffectView(kind: settings.effectiveSeasonEffect,
                                     leftCenter: CGPoint(x: speedX, y: speedY),
                                     rightCenter: CGPoint(x: musicX, y: musicY),
                                     radius: faceR,
                                     frameSide: faceR * 2.12,
                                     windowRect: approximateWindowRect(geo.size),
                                     particleCount: currentParticleCount,
                                     particleSpeed: currentParticleSpeed,
                                     speedIntensity: currentSpeedIntensity)
                        .frame(width: geo.size.width, height: geo.size.height)
                }

                // 【v2.18.26 A+E】动态特效叠加层：车速流光 + 起步/急刹/超速反馈
                if !navigationActive {
                    DynamicFxOverlay(fx: dynFx,
                                     center: CGPoint(x: speedX, y: speedY),
                                     radius: faceR,
                                     triggerEnabled: currentTriggerEnabled,
                                     speedReactiveEnabled: currentSpeedReactiveEnabled)
                        .frame(width: geo.size.width, height: geo.size.height)
                }

                // 【v2.18.30】桌面宠物 QQ 式：可拖动、自主漫步、气泡台词、状态条。
                // 位置：用户自定义/漫步（归一化全屏）优先，否则用皮肤 petX/petY（相对左盘）。
                // 皮肤 petFace 为空/0 时不渲染；导航时隐藏让位引导。
                if !navigationActive, let petStyle = currentPetStyle {
                    let petDockSize = petSize(faceR: faceR) * 0.55
                    let px: CGFloat = petBehavior.hasCustomPos
                        ? geo.size.width * CGFloat(petBehavior.displayPosX ?? 0)
                        : speedX + petOffsetX * faceR
                    let py: CGFloat = petBehavior.hasCustomPos
                        ? geo.size.height * CGFloat(petBehavior.displayPosY ?? 0)
                        : speedY + petOffsetY * faceR
                    PetFaceView(fx: dynFx,
                                behavior: petBehavior,
                                speed: loc.speedKmh,
                                size: petDockSize,
                                accent: petAccent,
                                style: petStyle,
                                showStats: settings.petStatsEffective,
                                showBubbles: settings.petBubblesEffective)
                        .position(x: px, y: py)
                        // 子视图手势：拖动宠物。父级表盘拖动会按起手点排除宠物区域（见下）。
                        .gesture(
                            DragGesture(coordinateSpace: .named("petSpace"))
                                .onChanged { g in
                                    petBehavior.moveTo(
                                        nx: Double(g.location.x / max(1, geo.size.width)),
                                        ny: Double(g.location.y / max(1, geo.size.height)))
                                }
                        )
                }

                // 地图缩放（中间开窗区域，避开双盘与底部方位尺）
                // 导航时隐藏：高德 DriveView 自带缩放/车标，两套叠加会图标错乱
                if !navigationActive {
                    MapZoomControls(compact: true)
                        .position(x: geo.size.width * 0.545, y: geo.size.height * 0.655)
                }

                // 【v2.18.55】Motuan 虚拟车载伙伴（可拖动+位置记忆，默认左下角）
                if settings.motuanEnabled && !navigationActive {
                    MotuanBuddyView(
                        size: buddySize,
                        screen: geo.size,
                        defaultPos: CGPoint(x: 0.10, y: 0.86)
                    )
                }

                // 【v2.18.31】苹果车机风：整屏状态栏改为车机样式（顶部时间温度 / 底部里程挡位油量 / 音乐盘氛围环）
                if settings.carMachineEnabled && !navigationActive {
                    CarMachineChrome(speed: loc.speedKmh,
                                     distanceKm: stats.distanceKm,
                                     musicCenter: CGPoint(x: musicX, y: musicY),
                                     musicRadius: faceR)
                } else {
                    TopStatusBar(duration: stats.duration,
                                 distanceText: String(format: "%.3f公里", settings.unit.distance(fromKm: stats.distanceKm)),
                                 avgText: String(format: "%.2f%@", settings.unit.value(fromKmh: stats.avgSpeed), settings.unit.short),
                                 curText: String(format: "%.2f%@", settings.unit.value(fromKmh: loc.speedKmh), settings.unit.short),
                                 altitude: loc.altitude,
                                 signalLevel: settings.signalWarnEnabled ? loc.signalLevel : nil)
                        .padding(.top, 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            }
            // 双指捏合缩放表盘 + 单指上下拖动调整位置（v2.0.5）
            // 只放一个透明拾取层在双盘之间的中间区域，避免遮挡盘上信息与按钮
            // 【v2.18.4 流畅度】缩放/拖动期间暂缓 UserDefaults 落盘（结束时统一写），
            // 且缩放进行中屏蔽拖动，消除"边捏边飘"的漂移感；起手阈值 18→8 更跟手。
            .gesture(
                MagnificationGesture()
                    .onChanged { v in
                        settings.isLiveTransforming = true
                        gestureScale = Double(v)
                    }
                    .onEnded { v in
                        let new = min(1.35 / lastStoredScale, max(0.55 / lastStoredScale, Double(v)))
                        let final = min(1.35, max(0.55, lastStoredScale * new))
                        settings.dialScale = final
                        lastStoredScale = final
                        gestureScale = 1.0
                        settings.commitDialTransforms()
                    }
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { g in
                        // 【v2.18.4】双指缩放进行中，不响应拖动，避免缩放时表盘漂移
                        if abs(gestureScale - 1.0) > 0.001 { return }
                        // 【v2.1.9】起手点落在开窗内时交给开窗交互（调大小），不移动表盘
                        if isInWindow(g.startLocation, geo.size) { return }
                        // 【v2.18.30】起手点落在宠物上时交给宠物自己拖动，不移动表盘
                        if petHit(g.startLocation, geo.size, speedX: speedX, speedY: speedY, faceR: faceR) { return }
                        // 【v2.18.55】起手点落在 Motuan 伙伴上时交给它自己拖动
                        if motuanHit(g.startLocation, geo.size, buddySize: buddySize) { return }
                        settings.isLiveTransforming = true
                        if dragStartY == 0 && dragStartX == 0 {
                            dragStartY = g.startLocation.y
                            dragStartX = g.startLocation.x
                            // 【v2.1.3】按落点左/右半屏决定拖哪个盘，各自独立记忆位置
                            dragIsRight = g.startLocation.x >= geo.size.width * 0.5
                            if dragIsRight {
                                dragStartOffset = settings.dialRightOffsetY
                                dragStartOffsetX = settings.dialRightOffsetX
                            } else {
                                dragStartOffset = settings.dialOffsetY
                                dragStartOffsetX = settings.dialOffsetX
                            }
                        }
                        let dy = (g.location.y - dragStartY) / geo.size.height
                        let ddx = (g.location.x - dragStartX) / geo.size.width
                        let newY = min(0.22, max(-0.22, dragStartOffset + Double(dy)))
                        let newX = min(0.20, max(-0.20, dragStartOffsetX + Double(ddx)))
                        if dragIsRight {
                            settings.dialRightOffsetY = newY
                            settings.dialRightOffsetX = newX
                        } else {
                            settings.dialOffsetY = newY
                            settings.dialOffsetX = newX
                        }
                    }
                    .onEnded { _ in
                        dragStartY = 0; dragStartX = 0
                        settings.commitDialTransforms()
                    }
            )
            // 【v2.18.30】宠物拖动用的命名坐标空间（相对整屏）
            .coordinateSpace(name: "petSpace")
            .onAppear {
                lastStoredScale = settings.dialScale
                syncPetBehavior()
            }
            .onChange(of: settings.skinVersion) { _ in syncPetBehavior() }
            .onChange(of: settings.petAutoEnabled) { _ in syncPetBehavior() }
            .onChange(of: settings.petStatsEnabled) { _ in syncPetBehavior() }
            .onChange(of: settings.petBubblesEnabled) { _ in syncPetBehavior() }
            .onReceive(dynFx.$speedIntensity) { _ in petBehavior.update(speed: loc.speedKmh) }
        }
    }

    /// 【v2.18.1】开窗矩形（屏幕坐标），供雪檐贴开窗顶沿。与 isInWindow 同一套几何。
    /// 贴盘家族（fitDisc/车机）窗口是整屏异形，不积雪，返回 nil。
    private func approximateWindowRect(_ s: CGSize) -> CGRect? {
        let shape = settings.effectiveWindowShape
        if shape == .fitDisc || shape.isCarMachineFamily { return nil }
        let scale = CGFloat(settings.windowScale)
        var ww = s.width * settings.mapWindowSize.widthRatio * scale
        var wh = s.height * settings.mapWindowSize.heightRatio * scale
        switch shape {
        case .ellipse: ww *= 1.12; wh *= 0.82
        case .rectangle: ww *= 0.78; wh *= 1.12
        case .circle, .square:
            let side = min(ww, wh); ww = side; wh = side
        default: break
        }
        let wx = (s.width - ww) / 2
        let wy = s.height * 0.245
        return CGRect(x: wx, y: wy, width: ww, height: wh)
    }

    /// 【v2.1.9】判断落点是否落在中间开窗矩形内（与 AtmosphereLayer.windowRect 同一套几何），
    /// 避免开窗拖放时被双盘拖动手势抢走。（保持原逻辑，不受雪檐改动影响）
    private func isInWindow(_ p: CGPoint, _ s: CGSize) -> Bool {
        let scale = CGFloat(settings.windowScale)
        var ww = s.width * settings.mapWindowSize.widthRatio * scale
        var wh = s.height * settings.mapWindowSize.heightRatio * scale
        switch settings.effectiveWindowShape {
        case .ellipse:
            ww *= 1.12; wh *= 0.82
        case .rectangle:
            ww *= 0.78; wh *= 1.12
        case .circle, .square:
            let side = min(ww, wh)
            ww = side; wh = side
        default:
            break
        }
        let wx = (s.width - ww) / 2
        let wy = s.height * 0.245
        return p.x >= wx && p.x <= wx + ww && p.y >= wy && p.y <= wy + wh
    }

    /// 【v2.18.30】起手点是否落在宠物上（含气泡/状态条余量），避免拖宠物时误拖表盘
    private func petHit(_ p: CGPoint, _ s: CGSize, speedX: CGFloat, speedY: CGFloat, faceR: CGFloat) -> Bool {
        guard currentPetStyle != nil else { return false }
        let px = petBehavior.hasCustomPos
            ? s.width * CGFloat(petBehavior.displayPosX ?? 0)
            : speedX + petOffsetX * faceR
        let py = petBehavior.hasCustomPos
            ? s.height * CGFloat(petBehavior.displayPosY ?? 0)
            : speedY + petOffsetY * faceR
        let half = petSize(faceR: faceR) * 0.55 * 0.9 + 14
        return abs(p.x - px) <= half && abs(p.y - py) <= half * 1.5
    }

    /// 【v2.18.55】起手点是否落在 Motuan 伙伴上（含天线/手臂余量），避免拖伙伴时误拖表盘
    private func motuanHit(_ p: CGPoint, _ s: CGSize, buddySize: CGFloat) -> Bool {
        guard settings.motuanEnabled else { return false }
        let bx = s.width * CGFloat(MotuanBuddyService.shared.displayPosX ?? 0.10)
        let by = s.height * CGFloat(MotuanBuddyService.shared.displayPosY ?? 0.86)
        let half = buddySize * 0.72
        return abs(p.x - bx) <= half && abs(p.y - by) <= half * 1.25
    }
}

/// 表盘内天气角标：小图标 + 天气文字（+ 温度），跟随实时天气自动变化
private struct WeatherBadge: View {
    @ObservedObject private var weather = WeatherService.shared
    var radius: CGFloat

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: weather.kind.icon)
            Text(weather.kind.title)
            if let t = weather.temperature {
                Text("\(t)°")
            }
        }
        .font(.system(size: max(8, radius * 0.105), weight: .semibold))
        .foregroundColor(.white.opacity(0.92))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.black.opacity(0.34)))
        .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
        .fixedSize()
    }
}

/// 顶部：日期 + 计时/里程/平均速度/当前速度，右侧海拔
struct TopStatusBar: View {

    var duration: TimeInterval
    var distanceText: String
    var avgText: String
    var curText: String
    var altitude: Double
    /// 【v2.18.25】信号等级；nil=不显示提示（开关关闭）。信号弱时在左上角主动提示。
    var signalLevel: GPSSignalLevel? = nil

    var body: some View {
        ZStack {
            // 【v2.18.25】信号角标：仅在信号弱/无/未授权时显示，解决"速度卡住不知为何"
            if let sig = signalLevel, sig.warns {
                HStack(spacing: 4) {
                    Image(systemName: sig.symbol)
                    Text(sig.label)
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(Capsule().fill(Color.orange.opacity(0.82)))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 18)
                .padding(.top, 2)
            }

            VStack(spacing: 3) {
                Text(dateText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)

                HStack(spacing: 14) {
                    item("clock", timeText)
                    item("point.topleft.down.curvedto.point.bottomright.up", distanceText)
                    item("speedometer", avgText)
                    item("speedometer", curText)
                }
            }
            .shadow(color: .black.opacity(0.6), radius: 4, y: 1)

            HStack(spacing: 5) {
                Image(systemName: "triangle.fill")
                    .font(.system(size: 8, weight: .semibold))
                Text(String(format: "%.1fm", altitude))
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundColor(.white.opacity(0.92))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Capsule().fill(Color.black.opacity(0.34)))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 18)
            .padding(.top, 2)
        }
    }

    private func item(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
        }
        .foregroundColor(.white.opacity(0.93))
    }

    private var timeText: String {
        let total = Int(max(0, duration))
        return String(format: "%02d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }

    private var dateText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日 EEEE HH:mm"
        return f.string(from: Date())
    }
}
