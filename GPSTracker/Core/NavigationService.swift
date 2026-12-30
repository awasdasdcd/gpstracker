import Foundation
import Combine
import CoreLocation
import UIKit
import AVFoundation

/// 导航阶段
enum NaviPhase: Equatable {
    case idle
    case calculating
    case ready
    case navigating
    case failed
}

/// 真·驾车导航：高德算路 + 官方 AMapNaviDriveView 渲染。
///
/// 为什么用官方 DriveView：
/// 高德 iOS SDK **不对外暴露红绿灯倒计时数据**（delegate / DataRepresentable 里都没有），
/// 只在 AMapNaviDriveView 内部绘制。因此要让红绿灯倒计时、车道级指引、路口放大图
/// 一起出现，唯一可行方式就是把 DriveView 作为子视图承载。
///
/// 全程反射调用：SDK 缺失或版本差异时优雅降级，不影响仪表盘与地图。
final class NavigationService: NSObject, ObservableObject {

    static let shared = NavigationService()

    private override init() {
        super.init()
        voiceDelegate.owner = self
        let raw = UserDefaults.standard.integer(forKey: "gpstracker.naviViewMode")
        if let mode = ViewMode(rawValue: raw) { viewMode = mode }
        // 【v2.1.8】默认改回正北朝上(mapNorth=0)：地图固定正北、有方位感，车标随手机方向实时旋转，
        // 解决"导航箭头不跟随手机方向旋转、点车头按钮不切换"。
        // v2.1.7 曾改车头朝上(carNorth)想解决"地图不跟随路线"，但车头朝上会把车标固定在屏幕上方、
        // 看着像箭头不转；现用高德原生车标（本就贴真实路线），正北朝上同样跟随移动，只是地图不旋转。
        // 用户之后手动切换的选择照常保留。
        let defs = UserDefaults.standard
        let migratedKey = "gpstracker.naviTrackMode.migrated218"
        if !defs.bool(forKey: migratedKey) {
            defs.set(true, forKey: migratedKey)
            defs.set(TrackMode.mapNorth.rawValue, forKey: "gpstracker.naviTrackMode")
        }
        if let tRaw = defs.object(forKey: "gpstracker.naviTrackMode") as? Int,
           let t = TrackMode(rawValue: tRaw) {
            trackMode = t
        } else {
            trackMode = .mapNorth
        }
        // 语音播报默认开启
        if let v = UserDefaults.standard.object(forKey: "gpstracker.naviVoice") as? Bool {
            voiceEnabled = v
        }
    }

    @Published var phase: NaviPhase = .idle
    @Published var results: [POIItem] = []
    @Published var errorText: String = ""
    @Published var routeDistance: Int = 0      // 米
    @Published var routeSeconds: Int = 0
    @Published var destName: String = ""
    @Published var trafficLightEnabled = false

    // MARK: 语音播报（系统 AVSpeechSynthesizer，无需联网/语音包）
    /// 高德通过 eventListener 回调 playNaviSoundString:soundStringType: 把播报文本给我们，
    /// 我们再用系统中文 TTS 念出来。默认开启，可一键静音。
    @Published var voiceEnabled: Bool = true {
        didSet { UserDefaults.standard.set(voiceEnabled, forKey: "gpstracker.naviVoice") }
    }
    private let speechSynthesizer = AVSpeechSynthesizer()
    private var lastSpoken: String = ""
    private var lastSpokenAt: TimeInterval = 0

    /// 【v2.1.2 闪退根治】独立的语音代理对象：只实现**一个**精确签名的语音回调。
    /// v2.1.1 把 NavigationService 自己（实现了十几个 @objc 回调、其中多个是老签名）
    /// 设为 AMapNaviDriveManagerDelegate → 高德回调 updateNaviInfo:/showLaneBackInfo 等方法时，
    /// 因 self 同时挂在 delegate + eventListener + dataRepresentative 三处，同一方法被多次/签名不符调用，
    /// 在 startGPSNavi 启动瞬间触发野指针/参数错配 → 闪退。
    /// 改为单一职责代理：它只暴露语音回调，其他回调仍由 eventListener/dataRepresentative 承接，彻底隔离。
    private let voiceDelegate = VoiceDelegateProxy()

    func toggleVoice() {
        voiceEnabled.toggle()
        if !voiceEnabled { speechSynthesizer.stopSpeaking(at: .immediate) }
        Diagnostics.shared.write("navi: 语音播报 \(voiceEnabled ? "开" : "关")")
    }

    // MARK: 导航中实时数据（来自 updateNaviInfo / 车道回调）
    @Published var currentRoad: String = ""
    @Published var nextRoad: String = ""
    @Published var remainDistance: Int = 0      // 米
    @Published var remainSeconds: Int = 0
    @Published var remainLightCount: Int = 0    // 当前路径剩余红绿灯数
    // 【v2.1.7】转向引导（供表盘内嵌显示）：转向类型 + 距下个转向距离
    @Published var nextTurnType: Int = 0        // 高德 AMapNaviTurnType
    @Published var turnRemainDistance: Int = 0  // 距下个转向米数
    @Published var laneBack: String = ""        // 例如 "1|0|0|4"
    @Published var laneSelect: String = ""      // 例如 "255|0|0|0"
    @Published var laneVisible = false
    @Published var laneKey: Int = 0             // 用于判断车道是否变化，避免无谓重绘

    /// 导航视角：2D 正俯视 / 3D 低镜头立体（用户可在导航中点小三角切换）
    enum ViewMode: Int { case threeD = 0, twoD = 1 }
    @Published var viewMode: ViewMode = .threeD {
        didSet { UserDefaults.standard.set(viewMode.rawValue, forKey: "gpstracker.naviViewMode") }
    }
    /// 3D 镜头俯仰角（越大越贴近地面、越立体）。2D 用 0=正俯视。
    /// 【v2.18.51】58→60（官方上限），对齐高德 3D 车道级导航的大俯角观感。
    private let degree3D: CGFloat = 60
    private let degree2D: CGFloat = 0

    /// 导航朝向：车头朝上(随车转) / 正北朝上。高德枚举 AMapNaviViewTrackingMode：
    /// MapNorth=0(默认，正北朝上)，CarNorth=1(车头朝上)。默认正北朝上→车标随手机方向转。
    enum TrackMode: Int { case carNorth = 1, mapNorth = 0 }
    @Published var trackMode: TrackMode = .mapNorth {
        didSet { UserDefaults.standard.set(trackMode.rawValue, forKey: "gpstracker.naviTrackMode") }
    }

    private var manager: NSObject?
    private var driveView: NSObject?
    private var configured = false
    private var endCoord: CLLocationCoordinate2D?

    // MARK: - 配置

    func configure() {
        guard !configured else { return }
        configured = true

        guard AMapBridge.hasClass("AMapNaviDriveManager") else {
            errorText = "未加载高德导航 SDK"
            return
        }
        manager = AMapBridge.sharedInstance("AMapNaviDriveManager", selectors: ["sharedInstance"])
        guard let m = manager else {
            errorText = "导航管理器不可用"
            return
        }

        // 用 addEventListener 而不是 delegate，避免把 CruiseService 的代理顶掉。
        // 算路成功回调（driveManagerOnCalculateRouteSuccess:）已验证通过它正常收到。
        // didStartNavi 即使收不到也无妨：startNavi() 里会主动把 phase 切到 .navigating。
        AMapBridge.callInstanceObject(m, "addEventListener:", self)
        // 注册为"数据代表"，才能收到车道信息 / 导航信息 / 路况等实时数据
        AMapBridge.callInstanceObject(m, "addDataRepresentative:", self)
        AMapBridge.setProperty(m, "updateTrafficInfo", true)
        AMapBridge.setProperty(m, "allowsBackgroundLocationUpdates", false)

        // 【闪退修复】高德 iOS SDK 没有公开的 setIsOpenTrafficLight: 方法。
        // 之前反射调用它的 IMP，签名不匹配（参数个数/类型不符）会在真机上直接崩溃。
        // 红绿灯倒计时由官方 AMapNaviDriveView 在导航时自动绘制，不需要也不能手动开关。
        trafficLightEnabled = true

        // 【闪退修复】DriveView 不在进页面时创建，推迟到真正点击「开始导航」时再建，
        // 避免搜索页还没点导航就因裸创建 AMapNaviDriveView 崩溃。
        Diagnostics.shared.write("navi: configured sdk=\(AMapBridge.hasClass("AMapNaviDriveView"))")
    }

    private func prepareDriveView() {
        guard driveView == nil, let m = manager else { return }
        guard AMapBridge.hasClass("AMapNaviDriveView") else {
            Diagnostics.shared.write("navi: 缺少 AMapNaviDriveView（降级为纯算路）")
            return
        }
        let frame = UIScreen.main.bounds
        if let v = AMapBridge.makeView("AMapNaviDriveView", frame: frame) {
            driveView = v
            AMapBridge.callInstanceObject(m, "addDataRepresentative:", v)
            configureDriveViewUI(v)
            Diagnostics.shared.write("navi: DriveView 已创建并精简 UI")
        }
    }

    /// 精简高德导航视图的原生控件：本 App 用 SwiftUI 自绘了双表盘、HUD。
    /// 关掉原生浮动 UI（顶部横幅/按钮），只保留地图上的图面引导：路线/车标/电子眼/转向/红绿灯。
    private func configureDriveViewUI(_ v: NSObject) {
        AMapBridge.setProperty(v, "showCompass", false)        // 我们有底部方位尺（布局C hideRuler）
        AMapBridge.setProperty(v, "showScale", false)          // 比例尺可选，先关
        AMapBridge.setProperty(v, "mapShowTraffic", true)      // 路况直接上色到路线，不靠按钮
        // 【v2.12.1 布局C / v2.18.6 可回退】原生速度浮层、路口放大图改为用户开关：
        // setProperty 内部有 responds 保护，属性在 SDK 中不存在时静默跳过，不会闪退。
        let st = AppSettings.shared
        AMapBridge.setProperty(v, "showSpeedView", st.showNativeSpeedView) // 默认关，用自绘表盘
        AMapBridge.setProperty(v, "showCrossView", st.showCrossView)       // 默认开，复杂路口放大图
        AMapBridge.setProperty(v, "showLinkRoadView", false)   // 收掉悬浮路名浮层，转向卡已有

        // 【v2.1.0 路线显示修复】某些高德 SDK 版本 showUIElements=false 会连路线一起隐藏，
        // 用户实测"导航没有路线"。改回 true 让高德完整绘制路线与引导面板，路线优先。
        AMapBridge.setProperty(v, "showUIElements", true)
        AMapBridge.setProperty(v, "showLaneInfoView", true)   // 车道引导条恢复
        // 显式打开全部图面引导元素，双保险
        AMapBridge.setProperty(v, "showRoute", true)          // 路线（连带电子眼/红绿灯/转向箭头/牵引线）
        AMapBridge.setProperty(v, "showTurnArrow", true)
        AMapBridge.setProperty(v, "showTrafficLights", true)
        AMapBridge.setProperty(v, "showCamera", true)
        // 【v2.1.7 导航车标修复】重新打开高德原生车标。
        // v2.1.3 曾关掉它只留本机箭头，但本机箭头只画在车速表 tab、且固定在开窗几何中心，
        // 导致：地图 tab 导航时完全没有车标、车速表 tab 车标与实际路线错位（看着"偏移"）。
        // 高德车标贴在真实路线上、随镜头跟随，是导航场景唯一正确的车标。
        // 防双箭头：导航时 SpeedometerView 会隐藏本机 LocalHeadingPuck（见该文件）。
        AMapBridge.setProperty(v, "showCar", true)
        // 【v2.18.51】可爱皮肤开启时，导航自车图标套用当前主题车标（橘猫/水豚/兔子）
        applyCuteCarImage(v)

        // 【朝向跟随 v2.1.8】用 NSNumber 包装枚举值（KVC 对 Swift Int 桥接不可靠，是按钮不生效的根因）。
        // canChangeTrackingMode=YES 允许导航中动态切换朝向（IPA 确认该属性存在）。
        AMapBridge.setProperty(v, "canChangeTrackingMode", true)
        AMapBridge.setProperty(v, "trackingMode", NSNumber(value: trackMode.rawValue))

        // 应用视角（3D 低镜头 / 2D 俯视）+ 车标锚点对齐开窗中心
        applyViewMode()
        applyCarAnchor()
        // DriveView 刚创建时内部地图可能还没挂上，延迟再补一次
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.applyViewMode()
            self?.applyCarAnchor()
        }
        Diagnostics.shared.write("navi: DriveView UI精简 + 视角\(viewMode.rawValue) + 车标锚点\(carAnchorPoint.x),\(carAnchorPoint.y)")
    }

    /// 【v2.18.51】可爱皮肤开启时把导航自车图标换成当前主题车标（橘猫/水豚/兔子），
    /// 玩家自定义车标优先；否则传 nil 恢复高德默认车标。
    private func applyCuteCarImage(_ v: NSObject) {
        let st = AppSettings.shared
        let puck = PuckIconManager.shared
        let img: UIImage?
        if puck.useCustom, let c = puck.customImage {
            img = c
        } else if st.cuteSkinEnabled {
            img = st.cuteSkinStyle.puckImage
        } else {
            img = nil
        }
        AMapBridge.callInstanceObjectOpt(v, "setCarImage:", img)
        if img != nil {
            // 车标随朝向旋转与否：可爱车标默认不转，保持正向
            AMapBridge.setProperty(v, "showSensorHeading", false)
        }
    }

    /// 设置页切换可爱主题 / 开关 / 上传车标后调用，导航中即时刷新车标
    func refreshCuteCarImage() {
        guard let v = driveView else { return }
        applyCuteCarImage(v)
    }

    /// 用户切换 2D/3D：改状态并把角度应用到 DriveView 及其内部地图
    func toggleViewMode() {
        viewMode = (viewMode == .threeD) ? .twoD : .threeD
        applyViewMode()
        applyCarAnchor()
        Diagnostics.shared.write("navi: 视角切换 -> \(viewMode == .threeD ? "3D" : "2D")")
    }

    /// 【v2.18.6】设置里改「路口放大图/原生速度浮层」后即时生效（导航中也能切换）
    func applyMapFigureToggles() {
        guard let v = driveView else { return }
        let st = AppSettings.shared
        AMapBridge.setProperty(v, "showSpeedView", st.showNativeSpeedView)
        AMapBridge.setProperty(v, "showCrossView", st.showCrossView)
        Diagnostics.shared.write("navi: 图面开关 speed=\(st.showNativeSpeedView) cross=\(st.showCrossView)")
    }

    /// 【v2.11.9】横竖屏切换 / 开窗形状变化后，重新把车标锚点对齐到开窗中心。
    /// 供 RootView 在几何变化时调用：高德会在旋屏时重置 screenAnchor，
    /// 且开窗大小/形状在导航中用户仍可能改，需要按最新值重算。
    func realignCarAnchor() {
        guard phase == .navigating else { return }
        // 延迟两拍：等高德旋屏布局与 SwiftUI 几何都稳定后再写，避免被重置覆盖
        applyCarAnchor()
        for delay in [0.15, 0.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.applyCarAnchor()
            }
        }
    }

    /// 用户切换朝向：车头朝上 <-> 正北朝上（转手机是否跟随）
    /// 【v2.1.8 按钮修复】之前传 Swift Int 给 KVC，枚举属性桥接不可靠 → 点按钮文字变了但地图不动。
    /// 修复：① 用 NSNumber 包装枚举值（官方 setTrackingMode: 期望 NSInteger）；
    /// ② KVC + 官方方法双通道；③ 切换后 0.05/0.4/1.2s 三次重应用，对抗导航引擎内部重置。
    /// 仍不用裸 IMP unsafeBitCast（历史闪退源），全部走 setProperty(有 responds 保护)。
    func toggleTrackMode() {
        trackMode = (trackMode == .carNorth) ? .mapNorth : .carNorth
        Diagnostics.shared.write("navi: 朝向切换 -> \(trackMode == .carNorth ? "车头朝上" : "正北朝上")")
        applyTrackingMode()
    }

    /// 把当前 trackMode 写回 DriveView（KVC + 多次延迟重应用）
    private func applyTrackingMode() {
        let mode = NSNumber(value: trackMode.rawValue)
        // 立即写一次
        if let v = driveView { AMapBridge.setProperty(v, "trackingMode", mode) }
        // 导航中高德会重建朝向，延迟补写确保生效
        for delay in [0.05, 0.4, 1.2] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self, let v = self.driveView else { return }
                AMapBridge.setProperty(v, "trackingMode", NSNumber(value: self.trackMode.rawValue))
                // 朝向切换会令高德重建锚点，同步重新对齐开窗中心
                self.applyCarAnchor()
            }
        }
    }

    private func applyViewMode() {
        let degree = (viewMode == .threeD) ? degree3D : degree2D
        if let v = driveView {
            // DriveView 的 cameraDegree 就是"锁车态俯仰角"（官方范围 0~60，默认 35），KVC 直接设即可
            AMapBridge.setProperty(v, "cameraDegree", NSNumber(value: Double(degree)))
        }
        applyInnerMap(driveView, degree: degree)
    }

    /// 递归找到 DriveView 内部嵌入的 MAMapView，开 3D 建筑、同步俯仰角、禁双指拉成 3D。
    /// SDK 未公开 mapView 属性，遍历 subviews 是安全做法；不要用 KVC value(forKey:"mapView")（键不存在会崩）。
    private func applyInnerMap(_ v: NSObject?, degree: CGFloat) {
        guard let v = v as? UIView, let inner = Self.findMapView(v) else { return }
        AMapBridge.setProperty(inner, "showsBuildings", true)
        AMapBridge.setProperty(inner, "cameraDegree", NSNumber(value: Double(degree)))
        AMapBridge.setProperty(inner, "isRotateCameraEnabled", false)
        // 【v2.12.1 布局C hideCtl】收掉缩放控件/指南针/比例尺，让地图区干净不遮挡路线。
        AMapBridge.setProperty(inner, "showsZoomControls", false)
        AMapBridge.setProperty(inner, "showsCompass", false)
        AMapBridge.setProperty(inner, "showsScale", false)
    }

    private static func findMapView(_ root: UIView) -> NSObject? {
        if let cls = NSClassFromString("MAMapView"), root.isKind(of: cls) { return root }
        for sub in root.subviews {
            if let found = findMapView(sub) { return found }
        }
        return nil
    }

    var driveViewObject: UIView? { driveView as? UIView }

    // MARK: - 车标屏幕锚点（导航体验 v2.11.9）
    /// 高德原生车标位置由 DriveView 的 screenAnchor（屏幕比例坐标）决定，默认偏屏幕下方
    /// （竖屏约 y=0.75）。本 App 把地图裁在中间开窗里，开窗中心与高德默认锚点不重合，
    /// 导致导航箭头偏在开窗右下、被圆形边缘裁掉。这里按开窗实际几何算出中心比例，
    /// 让车标正好落在开窗正中、贴路线、不被边缘遮挡。
    private var carAnchorPoint: CGPoint {
        let s = AppSettings.shared
        let hr = s.mapWindowSize.heightRatio
        // 与 AtmosphereLayer.windowRect 的 anchorY 完全同一套公式；
        // 贴盘开窗铺满全屏、车标放双盘中间高度即可。
        let y: CGFloat = s.effectiveWindowShape == .fitDisc
            ? 0.422
            : 0.245 + hr / 2
        return CGPoint(x: 0.5, y: y)
    }

    /// 把车标锚点写回高德。导航引擎会在启动/横竖屏/全览切换时重置锚点，
    /// 所以这个方法会被多处、多次调用（0.3/1.0/2.0s + 交互切换时）。
    private func applyCarAnchor() {
        guard let v = driveView else { return }
        AMapBridge.setProperty(v, "screenAnchor", NSValue(cgPoint: carAnchorPoint))
        // 导航中用户拖动地图看周边后，自动切回锁车态，车标回到锚点；
        // 不动 showMode 本身，避免枚举值差异导致车标被强制钉死、无法全览。
        AMapBridge.setProperty(v, "autoSwitchShowModeToCarPositionLocked", true)
    }

    // MARK: - 搜索

    func search(keyword: String, near: CLLocationCoordinate2D?) {
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kw.isEmpty else { return }
        errorText = ""
        results = []
        TiandituSearch.search(keyword: kw, near: near) { [weak self] items in
            guard let self = self else { return }
            self.results = items
            if items.isEmpty {
                self.errorText = "没搜到「\(kw)」，换个关键词或靠近城区再试"
            }
        }
    }

    func clearResults() {
        results = []
        errorText = ""
    }

    // MARK: - 算路

    func calculateRoute(from: CLLocationCoordinate2D, to poi: POIItem) {
        configure()
        guard let m = manager else { return }
        // 算路阶段不需要 DriveView，不再在这里创建（推迟到 startNavi）

        destName = poi.name
        // 终点 poi.coordinate 已是 GCJ-02（TiandituSearch 里转换过），直接用。
        endCoord = poi.coordinate
        phase = .calculating
        errorText = ""

        // 【导航偏移根治 v2.0.5】起点 from 来自 CLLocation，是 WGS-84；高德算路期望 GCJ-02。
        // 起点 WGS-84 + 终点 GCJ-02 混用会让路线整体偏几百米（车标压不上道路）。
        // 统一转成 GCJ-02。已转换过的坐标再转误差 <1m，可忽略，幂等容错。
        let startGCJ = CoordTransform.wgs84ToGcj02(lat: from.latitude, lon: from.longitude)

        guard let sp = AMapBridge.classDouble2("AMapNaviPoint",
                                               "locationWithLatitude:longitude:",
                                               startGCJ.latitude, startGCJ.longitude),
              let ep = AMapBridge.classDouble2("AMapNaviPoint",
                                               "locationWithLatitude:longitude:",
                                               endCoord!.latitude, endCoord!.longitude) else {
            phase = .failed
            errorText = "坐标构造失败（AMapNaviPoint 不可用）"
            return
        }

        // drivingStrategy 0 = 单路径默认
        let ok = AMapBridge.callInstanceMix(m,
                                            "calculateDriveRouteWithStartPoints:endPoints:wayPoints:drivingStrategy:",
                                            [sp] as NSArray, [ep] as NSArray, nil, 0)
        if !ok {
            phase = .failed
            errorText = "算路调用失败（接口名不匹配）"
        }
    }

    // MARK: - 导航开关

    func startNavi() {
        guard let m = manager else { return }
        // 【v2.1.2 闪退根治 ②】delegate 改为单一职责的 voiceDelegate：
        // v2.1.1 把 self（实现了十几个高德回调、且同时挂在 delegate/eventListener/dataRepresentative
        // 三处）设为 delegate，startGPSNavi 启动瞬间高德回调方法签名错配 → 闪退。
        // 现在 delegate 只指向只含一个语音回调的 VoiceDelegateProxy，从根上隔离冲突。
        AMapBridge.setProperty(m, "delegate", voiceDelegate)
        // 【没声音根治 ③】激活 playback 音频会话：系统 TTS 默认走 ambient，静音键一拨就没声。
        activateAudioSession()

        // 到真正开始导航时才创建 DriveView，且用 try 保护，避免裸创建崩溃
        prepareDriveView()
        // 导航与巡航互斥：关掉电子狗巡航播报
        AMapBridge.setProperty(m, "detectedMode", 0)

        // 【闪退/无反应修复】高德 AMapNaviDriveManager 没有 startNavi: 方法（IPA 符号确认），
        // 官方启动实时导航的方法是无参 startGPSNavi。之前调 startNavi: 静默失败，
        // 导航根本没启动、didStartNavi 也不会回调，表现为「点了没反应」。
        let started = AMapBridge.callInstance(m, "startGPSNavi", [])
        Diagnostics.shared.write("navi: startGPSNavi call=\(started)")
        // 【v2.18.61】反射调用失败时不要伪造导航态，明确回退并提示
        guard started else {
            Diagnostics.shared.write("navi: startGPSNavi 接口不可用，放弃进入导航态")
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.phase = .failed
                self.errorText = "无法启动实时导航（高德导航接口不可用）"
            }
            return
        }

        // 【车头朝向修复】高德在 startGPSNavi 内部会重建/重置 DriveView 的 trackingMode
        // 与 cameraDegree，导致之前设的「车头朝上」被冲掉（表现为转手机地图不跟随）。
        // 必须在导航启动后分几次重新应用，确保用户选的朝向/视角最终生效。
        reapplyOrientation(delay: 0.3)
        reapplyOrientation(delay: 1.0)
        reapplyOrientation(delay: 2.0)

        // 保险：不单纯依赖 didStartNavi 回调（delegate 可能被巡航占用/回调丢失），
        // 主动切到导航态，确保界面一定进入导航视图。高德若真失败会走 error 回调再回退。
        DispatchQueue.main.async { [weak self] in
            self?.phase = .navigating
        }
    }

    /// 导航启动后重新把「车头朝上 + 视角角度」写回 DriveView（高德会在启动瞬间重置它们）
    private func reapplyOrientation(delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self = self, let v = self.driveView, self.phase == .navigating else { return }
            // v2.1.8：NSNumber 包装枚举值，确保朝向真正写回
            AMapBridge.setProperty(v, "trackingMode", NSNumber(value: self.trackMode.rawValue))
            self.applyViewMode()
            // v2.11.9：高德启动后多次重置车标锚点，这里每次重应用都重新对齐开窗中心
            self.applyCarAnchor()
        }
    }

    /// 激活导航语音音频会话：playback 保证静音键/锁屏下也能播报
    private func activateAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default,
                                    options: [.mixWithOthers, .duckOthers])
            try session.setActive(true, options: [])
            Diagnostics.shared.write("navi: 音频会话已激活 (playback)")
        } catch {
            Diagnostics.shared.write("navi: 音频会话激活失败 \(error.localizedDescription)")
        }
    }

    /// 【v2.18.61】退出导航时归还音频会话，避免长期占用 playback 影响音乐与其它 App
    private func deactivateAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            Diagnostics.shared.write("navi: 音频会话已释放")
        } catch {
            Diagnostics.shared.write("navi: 音频会话释放失败 \(error.localizedDescription)")
        }
    }

    func stopNavi() {
        // 停止语音播报，避免退出导航后还在念
        speechSynthesizer.stopSpeaking(at: .immediate)
        deactivateAudioSession()
        guard let m = manager else { return }
        AMapBridge.callInstance(m, "stopNavi", [])
        // 归还 delegate 给巡航服务，恢复电子狗播报能力
        AMapBridge.setProperty(m, "delegate", CruiseService.shared)
        Diagnostics.shared.write("navi: delegate 已归还巡航")
        DispatchQueue.main.async { [weak self] in
            self?.phase = .ready
        }
    }

    func reset() {
        if phase == .navigating { stopNavi() }
        phase = .idle
        results = []
        errorText = ""
        destName = ""
        routeDistance = 0
        routeSeconds = 0
        endCoord = nil
    }

    // MARK: - 格式化

    var routeDistanceText: String {
        routeDistance >= 1000
            ? String(format: "%.1f 公里", Double(routeDistance) / 1000.0)
            : "\(routeDistance) 米"
    }

    var routeTimeText: String {
        let mins = max(1, routeSeconds / 60)
        if mins >= 60 {
            return "\(mins / 60) 小时 \(mins % 60) 分"
        }
        return "\(mins) 分钟"
    }

    /// 导航中的剩余距离
    var naviRemainText: String {
        if remainDistance >= 1000 {
            return String(format: "%.1f 公里", Double(remainDistance) / 1000.0)
        }
        return "\(max(0, remainDistance)) 米"
    }

    /// 导航中的剩余时间
    var naviTimeText: String {
        let mins = max(0, remainSeconds / 60)
        if mins >= 60 {
            return "\(mins / 60) 小时 \(mins % 60) 分"
        }
        return "\(mins) 分钟"
    }
}

// MARK: - 高德回调（选择器必须与 SDK 完全一致）

extension NavigationService {

    @objc func driveManagerOnCalculateRouteSuccess(_ dm: NSObject) {
        var dist = 0
        var secs = 0
        if let route = AMapBridge.getProperty(dm, "naviRoute") as? NSObject {
            dist = AMapBridge.intProperty(route, "routeLength")
                ?? AMapBridge.intProperty(route, "length") ?? 0
            secs = AMapBridge.intProperty(route, "routeTime")
                ?? AMapBridge.intProperty(route, "time") ?? 0
        }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.routeDistance = dist
            self.routeSeconds = secs
            self.phase = .ready
            Diagnostics.shared.write("navi: route ok dist=\(dist) secs=\(secs)")
        }
    }

    @objc func driveManager(_ dm: NSObject, onCalculateRouteFailure error: NSError) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.phase = .failed
            self.errorText = "算路失败：\(error.localizedDescription)"
            Diagnostics.shared.write("navi: route fail \(error.code) \(error.localizedDescription)")
        }
    }

    @objc func driveManager(_ dm: NSObject, didStartNavi naviMode: Int) {
        DispatchQueue.main.async { [weak self] in
            self?.phase = .navigating
        }
    }

    @objc func driveManager(_ dm: NSObject, didStopNavi stopped: Bool) {
        // 【防自动消失】GPS 信号抖动/偏航重算时高德会短暂回调 stop，随后立即恢复。
        // 立即把 phase 打回 ready 会让导航画面"闪一下就没了"。延迟复查 naviMode：
        // 仍在导航(1=GPS/2=模拟)就保持；确实归 0 才回退。
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self = self, self.phase == .navigating else { return }
            let mode = AMapBridge.intProperty(dm, "naviMode") ?? 0
            if mode == 0 {
                self.phase = .ready
                Diagnostics.shared.write("navi: didStopNavi 确认停止 naviMode=0")
            } else {
                Diagnostics.shared.write("navi: didStopNavi 抖动忽略 naviMode=\(mode)")
            }
        }
    }

    @objc func driveManagerOnArrivedDestination(_ dm: NSObject) {
        DispatchQueue.main.async { [weak self] in
            self?.phase = .ready
        }
    }

    // MARK: - 语音播报
    /// 高德通过 eventListener 把要播报的文本回调过来（IPA 已确认 selector：
    /// playNaviSoundString:soundStringType:，签名 v36@0:8@16@24i32）。
    /// 之前没实现这个方法 → 高德以为我们自行处理 TTS，结果没有任何声音。
    /// 现在用系统 AVSpeechSynthesizer 念中文，无需联网、无需高德语音包。
    /// 【v2.1.1 没声音根治 ①】官方 AMapNaviDriveManagerDelegate 的语音回调是**三参数**：
    /// driveManager:playNaviSoundString:soundStringType:  → 类型编码 v36@0:8@16@24i32
    /// （manager@16, soundString@24, soundStringType i32）。
    /// 之前只实现了两参数 playNaviSoundString:soundStringType:（编码 v28@0:8@16i24），
    /// 与高德要调的 selector 不一致 → 高德永远找不到回调 → 完全没声音。现补齐三参数版本。
    @objc func driveManager(_ dm: NSObject, playNaviSoundString soundString: String,
                            soundStringType type: Int) {
        speakNaviText(soundString)
    }

    /// 兼容旧 SDK 可能用的两参数版本（保留，不冲突）
    @objc func playNaviSoundString(_ soundString: String, soundStringType: Int) {
        speakNaviText(soundString)
    }

    /// 真正的播报实现：用系统中文 TTS，主线程执行，1.2 秒内相同文本去重
    /// internal 供 VoiceDelegateProxy 调用
    func speakNaviText(_ soundString: String) {
        guard voiceEnabled, !soundString.isEmpty else { return }
        Diagnostics.shared.write("navi: 收到语音回调 \"\(soundString)\"")
        let now = Date().timeIntervalSince1970
        if soundString == lastSpoken && now - lastSpokenAt < 1.2 { return }
        lastSpoken = soundString
        lastSpokenAt = now

        let utterance = AVSpeechUtterance(string: soundString)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
            ?? AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0
        // 语音回调可能在高德内部线程，AVSpeech 必须在主线程调用
        if Thread.isMainThread {
            speechSynthesizer.speak(utterance)
        } else {
            DispatchQueue.main.async { [weak self] in self?.speechSynthesizer.speak(utterance) }
        }
    }

    // MARK: - 实时导航数据（AMapNaviDriveDataRepresentable）

    /// 导航信息：当前道路 / 下条道路 / 剩余距离时间 / 剩余红绿灯数
    /// 注意：SDK 声明该参数 nullable，必须用可选类型接，否则传 nil 会崩
    @objc func driveManager(_ dm: NSObject, updateNaviInfo info: NSObject?) {
        guard let info = info else { return }
        let road = AMapBridge.stringProperty(info, "currentRoadName") ?? ""
        let next = AMapBridge.stringProperty(info, "nextRoadName") ?? ""
        let dist = AMapBridge.intProperty(info, "routeRemainDistance") ?? 0
        let secs = AMapBridge.intProperty(info, "routeRemainTime") ?? 0
        let lights = AMapBridge.intProperty(info, "routeRemainTrafficLightCount") ?? 0
        // 【v2.1.7】转向类型 + 距下个转向距离（表盘内嵌引导用）。属性名按高德 SDK KVC 读取，缺失时为 0。
        let turn = AMapBridge.intProperty(info, "nextTurn") ?? 0
        let turnDist = AMapBridge.intProperty(info, "segmentRemainDistance") ?? 0

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            // 逐个比对，值没变就不赋值，避免每秒多次重绘把 DriveView 拖卡
            if self.currentRoad != road { self.currentRoad = road }
            if self.nextRoad != next { self.nextRoad = next }
            if self.remainDistance != dist { self.remainDistance = dist }
            if self.remainSeconds != secs { self.remainSeconds = secs }
            if self.remainLightCount != lights { self.remainLightCount = lights }
            if self.nextTurnType != turn { self.nextTurnType = turn }
            if self.turnRemainDistance != turnDist { self.turnRemainDistance = turnDist }
        }
    }

    /// 车道信息：laneBackInfo "1|0|0|4"，laneSelectInfo "255|0|0|0"
    @objc func driveManager(_ dm: NSObject, showLaneBackInfo back: String?, laneSelectInfo sel: String?) {
        guard let back = back, let sel = sel else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.laneBack != back || self.laneSelect != sel {
                self.laneBack = back
                self.laneSelect = sel
                self.laneKey &+= 1
            }
            if !self.laneVisible { self.laneVisible = true }
        }
    }

    @objc func driveManagerHideLaneInfo(_ dm: NSObject) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.laneVisible { self.laneVisible = false }
        }
    }
}

/// 【v2.1.2 闪退根治】单一职责的导航语音代理。
/// 只实现高德 AMapNaviDriveManagerDelegate 里的**语音回调**，其余回调一概不碰。
/// 这样即使把它设为 delegate，高德也只会调这一个签名正确的方法，
/// 不会像 v2.1.1 那样把实现了十几个老签名回调的 NavigationService 自己设为 delegate 而错配崩溃。
final class VoiceDelegateProxy: NSObject {
    weak var owner: NavigationService?

    /// 官方三参数签名：driveManager:playNaviSoundString:soundStringType:
    @objc func driveManager(_ dm: NSObject, playNaviSoundString soundString: String,
                            soundStringType type: Int) {
        owner?.speakNaviText(soundString)
    }

    /// 兼容两参数版本（部分 SDK 版本/eventListener 走这个）
    @objc func playNaviSoundString(_ soundString: String, soundStringType type: Int) {
        owner?.speakNaviText(soundString)
    }
}
