import SwiftUI

enum MainTab: Int, CaseIterable, Identifiable {
    case compass, map, speedometer, trips, settings
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .compass: return "时速表"
        case .map: return "地图"
        case .speedometer: return "车速表"
        case .trips: return "行程"
        case .settings: return "设置"
        }
    }

    var icon: String {
        switch self {
        case .compass: return "speedometer"
        case .map: return "map.fill"
        case .speedometer: return "speedometer"
        case .trips: return "clock.arrow.circlepath"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {

    @EnvironmentObject var location: LocationService
    @EnvironmentObject var cruise: CruiseService
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var weather: WeatherService
    @EnvironmentObject var stats: MotionStats
    @ObservedObject private var navi = NavigationService.shared
    @ObservedObject private var skinMgr = CustomSkinManager.shared
    // 【v2.18.22】停车找车 / 超速提醒 / 行程记录 三个新服务
    @ObservedObject private var parking = ParkingService.shared
    @ObservedObject private var overSpeed = OverSpeedAlertService.shared
    @ObservedObject private var trips = TripHistoryService.shared
    /// 【v2.18.26】动态特效事件源（只读速度/事件，驱动纯视觉叠加层）
    @ObservedObject private var dynFx = DynamicFxService.shared
    /// 【v2.18.38】地图俯角（车机风 +/- 调节），变化驱动底图重绘
    @ObservedObject private var mapCtl = MapController.shared
    @State private var tab: MainTab = .speedometer
    @State private var showNaviSearch = false
    /// 【v2.18.66】主盘页快捷换肤浮层（点按进入，替代误触的快滑换盘面）
    @State private var showQuickSkin = false
    /// 【v2.18.10 崩溃修复 · iOS 15】开屏 SplashView 内部有数十个定时器 + withAnimation
    /// 驱动进度条/透明度，持续触发视图树重算。iOS 15 上这与底层 UIViewRepresentable 的
    /// environment 更新叠加会触发 swift_dynamicCast fatalError，故 iOS 15 直接跳过开屏。
    @State private var showSplash: Bool = {
        // 【v2.18.41】每日一诗：今天已展示过则跳过，减少重复等待
        if #available(iOS 16, *) {
            return AppSettings.shared.splashEnabled && !SplashView.shownToday()
        } else { return false }
    }()

    /// 【v2.18.10 崩溃修复 · iOS 15】首帧 AttributeGraph 求值时，
    /// UIViewRepresentable（地图层 AMapMapRepresentable / DriveHost）的
    /// PlatformViewHost.updateEnvironment 会触发 swift_dynamicCast → fatalError。
    /// 延迟到视图层级稳定、开屏动画结束后再挂载地图，彻底避开启动崩溃窗口。
    @State private var mapReady = false

    private let barHeight: CGFloat = 44
    private var navigating: Bool { navi.phase == .navigating }
    /// 【v2.18.65】高速自动收敛：≥80km/h 时不再叠天气滤镜，保证强光下读数清晰、旧机更顺
    private var fastQuiet: Bool { settings.adaptiveDensityEnabled && location.speedKmh >= 80 }
    /// 【v2.18.70】四季特效层正在渲染与实时天气同类的雨/雪时，抑制天气层重复粒子。
    /// 与 SpeedometerView 的 showFx 条件严格一致，避免误抑制雾/沙尘或误判季节层未挂载。
    private var seasonDrawsSamePrecipitation: Bool {
        guard !settings.isMinimalFx, !settings.focusDriveEnabled, !fastQuiet,
              !navigating || !settings.navConvergeEnabled,
              settings.seasonEffectEnabled else { return false }
        switch settings.effectiveSeasonEffect {
        case .rain:  return weather.kind == .rain
        case .snow:  return weather.kind == .snow
        default:     return false
        }
    }
    /// 【v2.18.22】停车静止计时需要稳定心跳推进（原地不动时速度 onChange 不再触发），
    /// 每秒驱动一次停车/行程判定，确保静止满阈值后能落盘。
    private let driveTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { geo in
            // 【v2.1.3】用视图实际宽高判断横竖屏（比方向传感器可靠）。
            // 横屏隐藏底部黑栏，把整屏视野让给导航/地图，突出横屏优势。
            let landscape = geo.size.width > geo.size.height
            ZStack {
                // 底图：导航中显示高德导航视图（车头朝上/车道级/红绿灯），其余显示巡航地图。
                // 导航视图嵌在底图这一层，表盘照常浮在上面 —— 导航画面就出现在车速表界面里。
                // 【v2.18.10 崩溃修复 · iOS 15】mapReady 之前只放纯色底，不创建任何
                // UIViewRepresentable，避开首帧 AttributeGraph 求值的强转崩溃。
                if mapReady && !settings.hudMirrorEnabled {
                    if navigating, let dv = navi.driveViewObject {
                        DriveHost(view: dv)
                            .ignoresSafeArea()
                    } else {
                        MapSurface(bottomInset: landscape ? 0 : barHeight,
                                   show3DBuildings: settings.show3DBuildings,
                                   showTraffic: settings.showTraffic,
                                   showScale: settings.showScale,
                                   showPOI: settings.showPOI,
                                   mapTypeMode: settings.mapTypeMode,
                                   dynamicFollowView: settings.dynamicFollowView,
                                   mapMode: tab == .map,
                                   // 【v2.18.37】车机风横屏：地图强制车头朝上，静止也不丢失跟随，
                                   // 与中间固定朝上的车标统一参考系，根治方向歪/地图偏移。
                                   // 【v2.18.50】移除 EVA01；可爱皮肤独立开启时同样车头朝上。
                                   forceHeadingUp: (settings.carMachineEnabled || settings.cuteSkinEnabled) && landscape && !navigating,
                                   // 【v2.18.50】车机风/可爱皮肤：高德蓝点钉到与车标相同的锚点
                                   puckAnchor: (settings.carMachineEnabled || settings.cuteSkinEnabled) && landscape
                                       ? CarPuckAnchor.point(width: geo.size.width, height: geo.size.height) : nil,
                                   cameraTilt: mapCtl.cameraTilt)
                            .ignoresSafeArea()
                    }
                } else {
                    // 首帧占位：纯色底，零 UIViewRepresentable
                    Color.black.ignoresSafeArea()
                }

                // 天气滤镜只铺地图区：导航中不叠加，避免遮挡车道/红绿灯；非导航时且非地图 tab 才铺
                if !navigating, tab != .map, !settings.hudMirrorEnabled, !fastQuiet, !settings.isMinimalFx {
                    WeatherEffectView(kind: weather.kind,
                                      enabled: settings.weatherFilterEnabled,
                                      suppressPrecipitation: seasonDrawsSamePrecipitation)
                        .ignoresSafeArea()
                }

                content
                    .ignoresSafeArea()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                // 导航 HUD：车道条 + 结束按钮，叠在表盘之上、tabBar 之上
                if navigating {
                    naviHud(landscape: landscape)
                }

                // 悬浮「导航」入口：非导航时、且在车速表/地图/指南针页显示（设置页不显示）
                if !navigating, tab != .settings {
                    naviEntryButton(landscape: landscape)
                }

                // 【v2.18.19】横屏翻页按钮：左下角「上一页」+ 右下角「下一页」，底栏隐藏后靠按钮切页
                // （替代 v2.18.18 的滑动手势）。四页通用，含设置页也能切走；
                // 导航中隐藏，避免与导航 HUD 的「结束导航」按钮重叠（导航为专注模式）。
                if landscape, !navigating {
                    pageSwitchButtons
                }

                // 【v2.14.1】横屏设置入口：横屏隐藏底部标签栏后无法进设置，
                // 故在右下角加悬浮齿轮按钮，随时可进设置页（含导航中），不必再切回竖屏。
                // 【v2.18.19】上移到右下角翻页按钮上方，避免重叠。
                if landscape, tab != .settings {
                    settingsEntryButton
                }

                // 【v2.1.3】底部标签栏仅竖屏显示；横屏彻底隐藏，释放整屏给导航/表盘
                if !landscape {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        tabBar
                    }
                }

                if permissionIssue != nil { permissionBanner }

                // 【v2.11.1】外部文件导入结果横幅（zip → 用本 App 打开）
                if !skinMgr.externalImportNotice.isEmpty {
                    VStack {
                        HStack(spacing: 8) {
                            Image(systemName: skinMgr.externalImportNotice.contains("失败") || skinMgr.externalImportNotice.contains("不支持") ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            Text(skinMgr.externalImportNotice)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(3)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(skinMgr.externalImportNotice.contains("失败") || skinMgr.externalImportNotice.contains("不支持") ? Theme.red.opacity(0.92) : Theme.cyan.opacity(0.92)))
                        .padding(.top, 12)
                        .onTapGesture { skinMgr.externalImportNotice = "" }
                        Spacer()
                    }
                    .transition(.opacity)
                }

                // 【v2.18.66】主盘快捷换肤浮层
                if showQuickSkin {
                    QuickSkinSheet { showQuickSkin = false }
                        .environmentObject(settings)
                        .zIndex(90)
                }

                // 【v2.18.65】挡风玻璃 HUD 顶层覆盖：屏蔽地图/滤镜/按钮，只保留镜像大字
                if settings.hudMirrorEnabled {
                    WindshieldHUDView {
                        settings.hudMirrorEnabled = false
                    }
                    .environmentObject(location)
                    .environmentObject(cruise)
                    .environmentObject(settings)
                    .zIndex(100)
                }
            }
            .background(Color.black.ignoresSafeArea())
            // 【v2.1.6】诗词开屏画面：3 秒自动进入或点击跳过，可朗读
            // 【v2.18.10 崩溃修复 · iOS 15】iOS 15 上不做 withAnimation/transition，
            // 避免动画驱动 ZStack 重算时触发 UIViewRepresentable 的 environment 强转崩溃。
            .overlay {
                if showSplash {
                    SplashView {
                        if #available(iOS 16, *) {
                            withAnimation(.easeOut(duration: 0.5)) {
                                showSplash = false
                            }
                        } else {
                            showSplash = false
                        }
                    }
                    .transition(.opacity)
                }
            }
            .fullScreenCover(isPresented: $showNaviSearch) {
                NaviPageView()
                    .environmentObject(location)
                    .environmentObject(settings)
            }
            .onChange(of: navi.phase) { phase in
                // 导航真正开始后自动收起搜索面板，让导航视图回到车速表界面显示
                if phase == .navigating { showNaviSearch = false }
            }
            // 【v2.11.9】横竖屏切换时高德会重置车标屏幕锚点，
            // 这里按最新开窗几何重新对齐，箭头始终落在开窗正中不被边缘裁切。
            .onChange(of: landscape) { _ in
                navi.realignCarAnchor()
            }
            .onAppear {
                Diagnostics.shared.write("root: appeared")
                // 【v2.18.66】若上次在 HUD 中被系统杀进程，恢复原屏幕亮度并关闭 HUD 标记
                WindshieldHUDView.recoverIfInterrupted(settings: settings)
                location.start()
                cruise.configureIfNeeded()
                refreshWeatherIfPossible()
                // 【v2.18.22】首次同步一次驾驶功能状态
                syncDrivingFeatures()

                // 【v2.18.10 崩溃修复 · iOS 15】延迟 1 秒再挂载地图 UIViewRepresentable。
                // 首帧 AttributeGraph 求值期间只放纯色底，避开 PlatformViewHost.updateEnvironment
                // 的 swift_dynamicCast fatalError；1 秒后视图层级已稳定，再创建地图不会崩。
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    Diagnostics.shared.write("root: mapReady")
                    mapReady = true
                }

                // 音乐服务延后 2.5s 启动：不占用启动关键路径，
                // 万一 MediaRemote 不受支持也只是少一块内容，不会整机崩。
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    Diagnostics.shared.write("root: kick music")
                    NowPlayingService.shared.start()
                }
            }
            // 定位到位 / 坐标变化时刷新天气（服务内部有 10 分钟 + 3km 节流）
            .onChange(of: location.latitude) { _ in
                refreshWeatherIfPossible()
            }
            // 【v2.18.61】东西向移动也刷新天气（此前只监听纬度，纯东西向行驶永远不更新）
            .onChange(of: location.longitude) { _ in
                refreshWeatherIfPossible()
            }
            // 【v2.18.22】速度变化：全局注入超速判断 + 超速提醒 + 行程快照 + 停车计时刷新
            .onChange(of: location.speedKmh) { _ in
                syncDrivingFeatures()
            }
            // 移动/静止翻转：静止瞬间落盘行程、开始停车静止计时
            .onChange(of: stats.moving) { _ in
                syncDrivingFeatures()
            }
            // 每秒心跳：推进停车静止计时（原地静止时无速度变化，靠它累计到阈值）
            .onReceive(driveTimer) { _ in
                guard location.hasFix else { return }
                parking.onMotionState(stats.moving, lat: location.latitude, lng: location.longitude,
                                      accuracy: location.accuracy, address: cruise.currentRoad)
                // 行程被杀前兜底：移动中每秒刷新快照
                if stats.moving {
                    trips.update(distanceKm: stats.distanceKm, durationSec: stats.duration,
                                 avgKmh: stats.avgSpeed, maxKmh: stats.maxSpeed,
                                 lat: location.latitude, lng: location.longitude)
                }
            }
        }
    }

    private func refreshWeatherIfPossible() {
        guard location.hasFix else { return }
        weather.updateIfNeeded(latitude: location.latitude, longitude: location.longitude)
    }

    /// 【v2.18.22】统一驱动三个新功能：全局速度注入（修地图页外超速判断失效）、
    /// 超速声光震动提醒、停车记录、行程历史落盘。挂在速度/moving 变化上，四个 tab 通用。
    private func syncDrivingFeatures() {
        // 1) 实时速度注入巡航服务（原逻辑只在地图页注入，其他 tab 超速判断拿到的是旧值）
        cruise.currentSpeedKmh = location.speedKmh
        // 2) 超速提醒（CruiseService 内部已含限速+5 容差判断）
        let spd = Int(location.speedKmh.rounded())
        overSpeed.update(overSpeed: cruise.isOverSpeed, speed: spd, limit: cruise.effectiveSpeedLimit ?? 0)
        // 2.5) 【v2.18.26】动态特效事件源（纯视觉，只读速度与事件）
        dynFx.update(speed: location.speedKmh, isOverSpeed: cruise.isOverSpeed, moving: stats.moving)
        // 3) 行程记录：移动中持续写快照；静止时落盘一段
        if stats.moving {
            trips.update(distanceKm: stats.distanceKm, durationSec: stats.duration,
                         avgKmh: stats.avgSpeed, maxKmh: stats.maxSpeed,
                         lat: location.latitude, lng: location.longitude)
        } else {
            trips.finishIfNeeded()
        }
        // 4) 停车记录：由 moving 翻转驱动，静止累计到阈值才记
        parking.onMotionState(stats.moving, lat: location.latitude, lng: location.longitude,
                              accuracy: location.accuracy, address: cruise.currentRoad)
    }

    /// 【v2.18.19】横屏翻页：底部左右角按钮，上一页/下一页在 4 个 tab 间移动（到边界不循环）
    private func switchPage(_ dir: Int) {
        let all = MainTab.allCases
        guard let idx = all.firstIndex(of: tab) else { return }
        let next = min(max(idx + dir, 0), all.count - 1)
        if #available(iOS 16, *) {
            withAnimation(.easeOut(duration: 0.2)) { tab = all[next] }
        } else {
            tab = all[next]
        }
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        // 【v2.18.18】原「指南针」tab 改为「时速表」：行车电脑初版米白表盘+红针+左右数据列
        case .compass:     SpeedComputerView()
        case .map:         MapPageView()
        case .speedometer: SpeedometerView(navigationActive: navigating)
        case .trips:       TripHistoryView()
        case .settings:    SettingsView()
        }
    }

    private var tabBar: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.55), .black],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 8)

            HStack(spacing: 0) {
                ForEach(MainTab.allCases) { item in
                    Button {
                        tab = item
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: item.icon)
                                .font(.system(size: 15, weight: .semibold))
                            Text(item.title)
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundColor(tab == item ? Theme.tabActive : Theme.tabIdle)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: 36)
            .padding(.horizontal, 6)
        }
        .background(Color.black)
    }

    /// 导航中的悬浮信息：顶部道路/剩余/红绿灯，底部车道条 + 结束按钮
    /// 【v2.12.1】布局 C：settings.naviLayoutC 开启时走三段式避让 HUD（转向卡/车道条/ETA 收敛到中间安全区）。
    private func naviHud(landscape: Bool) -> some View {
        Group {
            if settings.naviLayoutC {
                naviHudLayoutC(landscape: landscape)
            } else {
                naviHudLegacy(landscape: landscape)
            }
        }
    }

    // MARK: - 布局 C（扩窗·表盘外移）：收敛到中间安全区，避开底部两角悬浮双盘

    /// 高德转向码 → SF Symbol（与 NaviInDial 一致）
    private func turnSymbol(_ t: Int) -> String {
        switch t {
        case 1:  return "arrow.turn.right.up"   // 右转
        case 2:  return "arrow.turn.left.up"    // 左转
        case 3:  return "arrow.uturn.right"     // 掉头
        case 4:  return "arrow.up.left"         // 左转 angles
        case 5:  return "arrow.up.right"
        default: return "arrow.up"              // 直行/无
        }
    }

    private func naviHudLayoutC(landscape: Bool) -> some View {
        GeometryReader { g in
            let W = g.size.width
            // 中间安全区宽度：网页 C 转向卡占画布 328/852≈0.385，取 0.46~0.52 兼顾文字可读
            let cardW = min(W * 0.52, 460)
            // 距下个转向距离优先用专门字段
            let turnDist = navi.turnRemainDistance
            let turnNum = turnDist >= 1000 ? String(format: "%.1f", Double(turnDist) / 1000.0) : "\(turnDist)"
            let turnUnit = turnDist >= 1000 ? "公里" : "米"
            ZStack(alignment: .top) {
                // ===== 顶部中段：转向卡 + 车道条（收敛居中，远离两下角盘）=====
                VStack(spacing: 8) {
                    // 转向卡（布局 C：x262 y50 w328 h50）
                    HStack(spacing: 12) {
                        // 蓝色渐变箭头方块
                        Image(systemName: turnSymbol(navi.nextTurnType))
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 42, height: 42)
                            .background(
                                LinearGradient(colors: [
                                    Color(red: 0.24, green: 0.59, blue: 1.0),
                                    Color(red: 0.09, green: 0.41, blue: 0.88)
                                ], startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                            .cornerRadius(11)
                            .shadow(color: Color.black.opacity(0.3), radius: 6, y: 3)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(navi.currentRoad.isEmpty ? "导航中" : navi.currentRoad)
                                .font(.system(size: 15, weight: .heavy))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text(navi.nextRoad.isEmpty ? "沿当前道路行驶" : "前往 \(navi.nextRoad)")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(Color.white.opacity(0.62))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(turnNum).font(.system(size: 22, weight: .heavy)).monospacedDigit()
                                .foregroundColor(.white)
                            Text(turnUnit).font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(Color.white.opacity(0.62))
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 50)
                    .background(naviCardBackground)
                    .frame(width: cardW)

                    // 车道条（布局 C：x272 y104 w308 h26，转向卡正下方）
                    if navi.laneVisible, !navi.laneBack.isEmpty {
                        LaneGuideBar(back: navi.laneBack, select: navi.laneSelect)
                            .frame(width: cardW * 0.94)
                    }
                }
                .padding(.top, landscape ? 8 : 44)   // 竖屏避开刘海/状态栏
                .frame(maxWidth: .infinity, alignment: .top)
                // 【v2.18.61】纯展示区透传地图手势
                .allowsHitTesting(false)

                // ===== 右上角：控制钮小列（罗盘/车头/2D3D/语音/关闭），收拢避让转向卡 =====
                VStack(spacing: 8) {
                    LocalHeadingCompass(heading: location.heading)
                    navCtlButton(system: navi.trackMode == .carNorth ? "location.north.fill" : "location.north",
                                 label: navi.trackMode == .carNorth ? "车头" : "北向",
                                 tint: Theme.blue) { navi.toggleTrackMode() }
                    navCtlButton(system: nil, label: navi.viewMode == .threeD ? "3D" : "2D", tint: Theme.cyan) { navi.toggleViewMode() }
                    navCtlButton(system: navi.voiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                                 label: nil, tint: Theme.blue.opacity(navi.voiceEnabled ? 1 : 0.5)) { navi.toggleVoice() }
                    navCtlButton(system: "xmark", label: nil, tint: Color.white.opacity(0.5)) { navi.stopNavi() }
                }
                .padding(.top, landscape ? 8 : 44)
                .padding(.trailing, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

                // ===== 底部中段：ETA 宽条（布局 C：x228 y286 w396 h46），避开右下音乐盘 =====
                VStack {
                    Spacer(minLength: 0)
                    HStack(spacing: 0) {
                        etaCell(value: naviRemainKmh, unit: "公里")
                        etaSep
                        etaCell(value: "\(max(0, navi.remainSeconds / 60))", unit: "分钟")
                        if navi.remainLightCount > 0 {
                            etaSep
                            etaCell(value: "\(navi.remainLightCount)", unit: "红绿灯")
                        }
                        Spacer(minLength: 0)
                        // 结束按钮
                        Button { navi.stopNavi() } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "xmark.octagon.fill")
                                Text("结束").font(.system(size: 12, weight: .bold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Capsule().fill(Theme.red.opacity(0.92)))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 13)
                    .frame(height: 46)
                    .background(naviCardBackground)
                    .frame(width: cardW)
                    .padding(.bottom, landscape ? 12 : barHeight + 14)
                    // 底部条整体左移一点，避开右下角音乐盘（音乐盘中心 0.87w,0.72h）
                    .padding(.trailing, landscape ? W * 0.0 : 0)
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        // 【v2.18.61】不给 HUD 铺可点击背景：空白区透传地图手势，仅顶部展示区禁用命中、
        // 右上角与底部按钮列自身响应点击（父级禁用会连带禁按钮，故不在此层统一关闭）
    }

    /// 剩余里程（公里，数字部分）
    private var naviRemainKmh: String {
        navi.remainDistance >= 1000
            ? String(format: "%.1f", Double(navi.remainDistance) / 1000.0)
            : "\(max(0, navi.remainDistance))"
    }

    private var etaSep: some View {
        Text("·").font(.system(size: 12, weight: .bold)).foregroundColor(Color.white.opacity(0.35))
            .padding(.horizontal, 8)
    }

    private func etaCell(value: String, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value).font(.system(size: 15, weight: .heavy)).monospacedDigit().foregroundColor(.white)
            Text(unit).font(.system(size: 9, weight: .medium)).foregroundColor(Color.white.opacity(0.6))
        }
    }

    private var naviCardBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            // 【v2.18.61】导航 HUD 改实色半透明底：去掉毛玻璃实时采样，旧系统导航更流畅
            .fill(Color.black.opacity(0.64))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.18), lineWidth: 0.8))
            .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
    }

    private func navCtlButton(system: String?, label: String?, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                if let s = system { Image(systemName: s).font(.system(size: 13, weight: .bold)) }
                if let l = label { Text(l).font(.system(size: 11, weight: .heavy)) }
            }
            .foregroundColor(.white)
            .padding(.horizontal, system != nil && label != nil ? 9 : 0)
            .frame(width: system != nil && label == nil ? 32 : nil, height: 32)
            .background(Capsule().fill(tint.opacity(0.9)))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 旧版全宽顶部条（布局 C 关闭时回退）

    private func naviHudLegacy(landscape: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                Button { navi.stopNavi() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.black.opacity(0.5)))
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 3) {
                    Text(navi.currentRoad.isEmpty ? "导航中" : navi.currentRoad)
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    HStack(spacing: 10) {
                        Label(navi.naviRemainText, systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                        Label(navi.naviTimeText, systemImage: "clock")
                        if navi.remainLightCount > 0 {
                            Label("\(navi.remainLightCount)", systemImage: "trafficlight")
                        }
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))
                    .lineLimit(1)
                }
                Spacer(minLength: 0)

                // 【v2.1.0】本机 GPS 罗盘小三角：方向完全来自本机 CLLocationManager，
                // 不依赖高德定位。随手机/车身转动实时指向，解决"小三角方向不动"。
                LocalHeadingCompass(heading: location.heading)
                    .padding(.trailing, 4)

                // 2D/3D 视角切换：点一下在「正俯视」与「低镜头立体」间切换
                Button { navi.toggleTrackMode() } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "location.north.fill")
                            .font(.system(size: 11, weight: .bold))
                            .rotationEffect(.degrees(navi.trackMode == .carNorth ? 0 : 180))
                        Text(navi.trackMode == .carNorth ? "车头" : "北向")
                            .font(.system(size: 11, weight: .heavy))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                    .background(Capsule().fill(Theme.blue.opacity(0.85)))
                }
                .buttonStyle(.plain)

                Button { navi.toggleViewMode() } label: {
                    Text(navi.viewMode == .threeD ? "3D" : "2D")
                        .font(.system(size: 12, weight: .heavy))
                        .monospacedDigit()
                        .foregroundColor(.white)
                        .frame(width: 38, height: 30)
                        .background(Capsule().fill(Theme.cyan.opacity(0.85)))
                }
                .buttonStyle(.plain)

                // 语音播报开关：点一下静音/恢复
                Button { navi.toggleVoice() } label: {
                    Image(systemName: navi.voiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.blue.opacity(navi.voiceEnabled ? 0.85 : 0.4)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            // 【v2.18.61】改实色半透明底，去毛玻璃采样开销，旧系统更流畅
            .background(
                RoundedRectangle(cornerRadius: 15)
                    .fill(Color.black.opacity(0.58))
                    .overlay(RoundedRectangle(cornerRadius: 15)
                        .stroke(Color.white.opacity(0.16), lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 3)
            )
            .allowsHitTesting(true)
            .padding(.horizontal, 14)
            .padding(.top, 8)

            Spacer(minLength: 0)

            // 中间不再叠 SwiftUI 自绘车道条 —— 用户要的"灰色箭头框"就是它，已去掉。
            // 车道级引导仍由高德原生 DriveView 在地图内绘制，不丢失功能。

            HStack {
                Spacer()
                Button { navi.stopNavi() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "xmark.octagon.fill")
                        Text("结束导航").font(.system(size: 13, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Theme.red.opacity(0.92)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            // 【v2.1.3】横屏无底栏，结束按钮贴近屏幕底部；竖屏保留底栏高度
            .padding(.bottom, landscape ? 16 : barHeight + 12)
            .allowsHitTesting(true)
        }
        // 注意：不要在外层加 allowsHitTesting(false) —— 它会连带禁用内部按钮的点击，
        // 导致「结束导航」点了没反应。透明 VStack/Spacer 本身不拦截触摸，空白区天然透传。
    }

    /// 悬浮导航入口（车速表/地图/指南针页共用）
    private func naviEntryButton(landscape: Bool) -> some View {
        VStack {
            HStack(spacing: landscape ? 6 : 8) {
                Spacer()
                // 【v2.18.66】主盘一键换肤（点按浮层，不用手势避免误触）
                Button { showQuickSkin = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "paintbrush.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("皮肤")
                            .font(.system(size: 12, weight: .heavy))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color.black.opacity(0.62)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .allowsHitTesting(true)

                // 【v2.18.65】开车前一键进挡风玻璃 HUD（镜像大字）
                Button { settings.hudMirrorEnabled = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 11, weight: .bold))
                        Text("HUD")
                            .font(.system(size: 12, weight: .heavy))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Color.black.opacity(0.62)))
                    .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .allowsHitTesting(true)

                Button { showNaviSearch = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "location.north.fill")
                            .font(.system(size: 13, weight: .bold))
                        Text("导航")
                            .font(.system(size: 13, weight: .heavy))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Theme.cyan))
                    .shadow(color: Theme.cyan.opacity(0.5), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
                .allowsHitTesting(true)
                .padding(.trailing, 16)
                .padding(.top, landscape ? 12 : 8)
            }
            Spacer()
        }
        // 不要在最外层加 allowsHitTesting(false)：父级 false 会让内部「导航」按钮也点不动。
        // 透明容器 + Spacer 不拦截触摸，空白区仍可透传到底图/表盘。
    }

    /// 【v2.14.1】横屏右下角设置入口：横屏隐藏底部标签栏后，用此按钮直达设置页。
    /// 半透明毛玻璃齿轮，导航中也保持可见；点击切到 .settings，返回后仍是原页面。
    private var settingsEntryButton: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button { tab = .settings } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.black.opacity(0.42)))
                        .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 0.8))
                        .shadow(color: .black.opacity(0.35), radius: 5, y: 2)
                }
                .buttonStyle(.plain)
                .allowsHitTesting(true)
                .padding(.trailing, 14)
                // 【v2.18.19】上移到右下角翻页按钮上方，避免重叠
                .padding(.bottom, 70)
            }
        }
        // 透明容器 + Spacer 不拦截触摸，空白区仍透传地图/表盘手势。
    }

    /// 【v2.18.19】横屏翻页按钮：左下「上一页」、右下「下一页」，替代滑动手势。
    /// 到边界（第一页/最后一页）按钮仍在但置灰不可点，避免无响应误触。
    private var pageSwitchButtons: some View {
        VStack {
            Spacer(minLength: 0)
            HStack {
                prevPageButton
                Spacer(minLength: 0)
                nextPageButton
            }
        }
        .padding(.bottom, 0)
    }

    private var prevPageButton: some View {
        let all = MainTab.allCases
        let enabled = (all.firstIndex(of: tab) ?? 0) > 0
        return Button { switchPage(-1) } label: {
            HStack(spacing: 5) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                Text("上一页")
                    .font(.system(size: 12, weight: .bold))
            }
            .foregroundColor(enabled ? .white : .white.opacity(0.4))
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.black.opacity(0.5)))
            .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 0.8))
            .shadow(color: .black.opacity(0.35), radius: 5, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .padding(.leading, 16)
        .padding(.bottom, 14)
    }

    private var nextPageButton: some View {
        let all = MainTab.allCases
        let enabled = (all.firstIndex(of: tab) ?? 0) < all.count - 1
        return Button { switchPage(1) } label: {
            HStack(spacing: 5) {
                Text("下一页")
                    .font(.system(size: 12, weight: .bold))
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .bold))
            }
            .foregroundColor(enabled ? .white : .white.opacity(0.4))
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.black.opacity(0.5)))
            .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 0.8))
            .shadow(color: .black.opacity(0.35), radius: 5, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .padding(.trailing, 16)
        .padding(.bottom, 14)
    }

    /// 本机 GPS 罗盘（v2.1.0）：小三角随本机 heading 实时转动，完全不依赖高德定位。
    private struct LocalHeadingCompass: View {
        var heading: Double
        private var cardinal: String {
            let names = ["北","东北","东","东南","南","西南","西","西北"]
            let h = heading.isFinite ? ((heading.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360) : 0
            let idx = Int((h / 45).rounded()) % 8
            return names[idx]
        }
        var body: some View {
            ZStack {
                Circle().stroke(Color.white.opacity(0.55), lineWidth: 1.5)
                    .frame(width: 30, height: 30)
                // 三角始终朝屏幕上方（车头朝上），罗盘刻度反向旋转代表朝向左下
                Image(systemName: "location.north.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Theme.cyan)
                    .rotationEffect(.degrees(-heading))
            }
            .frame(width: 30, height: 30)
            .overlay(
                Text(cardinal)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundColor(.white)
                    .offset(y: 20)
            )
            .accessibilityLabel("本机方向 \(Int(heading)) 度")
        }
    }

    /// 【v2.18.62】权限与后台续航自检：只在会真实影响测速/里程时提示
    private var permissionIssue: String? {
        if location.denied { return "定位权限被拒绝，车速与里程无法记录" }
        if !location.isFullAccuracy { return "已关闭「精确位置」，定位降到公里级，车速和里程会失真" }
        if settings.backgroundLocationEnabled && !location.isAlwaysAuthorized {
            return "已开后台续里程，但定位不是「始终允许」，锁屏后会中断"
        }
        return nil
    }

    private var permissionBanner: some View {
        VStack {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text(permissionIssue ?? "")
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(2)
                Button("去设置") { location.openSystemSettings() }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.white))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Capsule().fill(Theme.orange.opacity(0.94)))
            .padding(.top, 12)
            Spacer()
        }
    }
}
