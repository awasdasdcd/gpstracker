import SwiftUI

enum MainTab: Int, CaseIterable, Identifiable {
    case compass, map, speedometer, settings
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .compass: return "指南针"
        case .map: return "地图"
        case .speedometer: return "车速表"
        case .settings: return "设置"
        }
    }

    var icon: String {
        switch self {
        case .compass: return "location.north.fill"
        case .map: return "map.fill"
        case .speedometer: return "speedometer"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {

    @EnvironmentObject var location: LocationService
    @EnvironmentObject var cruise: CruiseService
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var weather: WeatherService
    @ObservedObject private var navi = NavigationService.shared
    @ObservedObject private var skinMgr = CustomSkinManager.shared
    @State private var tab: MainTab = .speedometer
    @State private var showNaviSearch = false
    @State private var showSplash = AppSettings.shared.splashEnabled

    private let barHeight: CGFloat = 44
    private var navigating: Bool { navi.phase == .navigating }

    var body: some View {
        GeometryReader { geo in
            // 【v2.1.3】用视图实际宽高判断横竖屏（比方向传感器可靠）。
            // 横屏隐藏底部黑栏，把整屏视野让给导航/地图，突出横屏优势。
            let landscape = geo.size.width > geo.size.height
            ZStack {
                // 底图：导航中显示高德导航视图（车头朝上/车道级/红绿灯），其余显示巡航地图。
                // 导航视图嵌在底图这一层，表盘照常浮在上面 —— 导航画面就出现在车速表界面里。
                if navigating, let dv = navi.driveViewObject {
                    DriveHost(view: dv)
                        .ignoresSafeArea()
                } else {
                    MapSurface(bottomInset: landscape ? 0 : barHeight,
                               show3DBuildings: settings.show3DBuildings,
                               showTraffic: settings.showTraffic,
                               showScale: settings.showScale,
                               mapMode: tab == .map)
                        .ignoresSafeArea()
                }

                // 天气滤镜只铺地图区：导航中不叠加，避免遮挡车道/红绿灯；非导航时且非地图 tab 才铺
                if !navigating, tab != .map {
                    WeatherEffectView(kind: weather.kind, enabled: settings.weatherFilterEnabled)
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
                    naviEntryButton
                }

                // 【v2.1.3】底部标签栏仅竖屏显示；横屏彻底隐藏，释放整屏给导航/表盘
                if !landscape {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        tabBar
                    }
                }

                if location.denied { permissionBanner }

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
            }
            .background(Color.black.ignoresSafeArea())
            // 【v2.1.6】诗词开屏画面：3 秒自动进入或点击跳过，可朗读
            .overlay {
                if showSplash {
                    SplashView {
                        withAnimation(.easeOut(duration: 0.5)) {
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
                location.start()
                cruise.configureIfNeeded()
                refreshWeatherIfPossible()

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
        }
    }

    private func refreshWeatherIfPossible() {
        guard location.hasFix else { return }
        weather.updateIfNeeded(latitude: location.latitude, longitude: location.longitude)
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .compass:     CompassView()
        case .map:         MapPageView()
        case .speedometer: SpeedometerView(navigationActive: navigating)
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
    private func naviHud(landscape: Bool) -> some View {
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
            // 【v2.1.3 视觉融合】毛玻璃 + 渐变描边替代生硬纯黑块，让顶部条融进地图
            .background(
                RoundedRectangle(cornerRadius: 15)
                    .fill(.ultraThinMaterial)
                    .opacity(0.82)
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
    private var naviEntryButton: some View {
        VStack {
            HStack {
                Spacer()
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
                .padding(.top, 8)
            }
            Spacer()
        }
        // 不要在最外层加 allowsHitTesting(false)：父级 false 会让内部「导航」按钮也点不动。
        // 透明容器 + Spacer 不拦截触摸，空白区仍可透传到底图/表盘。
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

    private var permissionBanner: some View {
        VStack {
            HStack(spacing: 10) {
                Image(systemName: "location.slash.fill")
                Text("定位权限被拒绝，请到 设置 → 隐私 → 定位服务 中允许本 App")
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Theme.red.opacity(0.9)))
            .padding(.top, 12)
            Spacer()
        }
    }
}
