import SwiftUI
import CoreLocation

/// 高德底图（运行时反射实现，不 import MAMapKit）。
///
/// 工程里高德 SDK 是通过 AMapNavi pod 间接带进来的，没有独立的 MAMapKit module，
/// 所以这里沿用 AMapBridge 的 KVC/反射方式访问 MAMapView —— 和 CruiseService 调
/// AMapNaviDriveManager 的做法一致：编译零依赖，pod 拉取失败也不会编译报错。
///
/// 用 SDK 原生的「车头朝上跟随」(userTrackingMode = followWithHeading)，
/// 坐标转换(GCJ-02)、车头旋转、缩放跟随都由高德内部完成，箭头天然压在道路上，
/// 不再用 SwiftUI 画那个会飘的车标。路况用高德自己的 showTraffic，国内数据完整。
struct AMapMapRepresentable: UIViewRepresentable {

    var command: MapCommand
    var speedKmh: Double = 0
    var heading: Double = 0
    var show3DBuildings: Bool = true
    var showTraffic: Bool = false
    var showScale: Bool = false
    /// 【v2.18.56】POI 兴趣点标注（默认开；关闭后路网更清爽）
    var showPOI: Bool = true
    /// 【v2.18.6】地图类型：auto/standard/satellite/night
    var mapTypeMode: MapTypeMode = .auto
    /// 【v2.18.6】动态跟车视角：按车速调俯角/缩放
    var dynamicFollowView: Bool = false
    /// true=地图 tab（自由浏览，不自动抢回跟随）；false=车速表/指南针页（自动恢复车头跟随）
    var autoFollow: Bool = true
    /// 【v2.18.37 车机方向根治】车机风横屏下车头朝上：静止也持续恢复 followWithHeading，
    /// 不受 speedKmh>1 门槛限制，地图始终以车头为屏幕正上方，避免手动拖动/静止后停在某角度看起来"歪/偏移"。
    var forceHeadingUp: Bool = false
    /// 【v2.18.38】高德原生蓝点的屏幕锚点（归一化比例）。设置后蓝点落在此处，与 SwiftUI 火箭重合。
    var puckAnchor: CGPoint? = nil
    /// 【v2.18.38】地图俯角（用户 +/- 调节）。forceHeadingUp 时接管动态视角，使用本值。
    /// 【v2.18.42】默认 58→62：3D 楼立体感更强。
    var cameraTilt: Float = 62

    /// 车道级默认缩放级别（高德 3~20，越大越近）
    /// 【v2.18.57】18.5→16.5：视野扩大约 3 倍，巡航可提前看到路口/拥堵
    static let defaultZoom: Float = 16.5
    /// 【v2.18.57】用户在设置页选的视野档位对应的基准 zoom（近/标准/远）
    private var baseZoom: Float { AppSettings.shared.mapDefaultZoom }
    /// 【v2.1.8 巡航模拟】改用 MAUserTrackingModeFollowWithHeading = 2（车头朝上，地图随手机方向转），
    /// 车标高德原生贴路、地图跟着车头转，模拟真实巡航/行车记录仪效果。
    /// 注：导航态由 NavigationService 的 DriveView 独立控制，此处只作用于非导航的车速表巡航地图。
    private static let trackingFollowHeading = 2

    func makeUIView(context: Context) -> UIView {
        ensureKey()

        // 【闪退根治 v2.0.0】必须用 Swift 标准 `NSClassFromString as? UIView.Type + init(frame:)`
        // 走 Objective-C 完整的 alloc + initWithFrame:，让 MAMapView 内部所有 ivar
        // （_locationManager、delegate weak 等）正确初始化。
        // 之前 v1.9.4 用的 AMapBridge.makeView/makeInstance 都是 class_createInstance 裸创建 +
        // 手动调 IMP，绕过了 alloc，内部 ivar 是野指针：
        //   - 设 showsUserLocation → 内部对野指针 ivar 发 startUpdatingLocation → SIGSEGV
        //     （x0=.str.86 字符串地址，证实 ivar 非对象）  ← 本次崩溃
        //   - 设 cameraDegree → objc_initWeak 对未初始化 weak ivar → _objc_fatal SIGABRT
        // 只有正规 init(frame:) 才能彻底解决，不要再退回 class_createInstance 裸创建方式。
        guard let mapClass = NSClassFromString("MAMapView") as? UIView.Type else {
            let fallback = UIView()
            fallback.backgroundColor = .black
            return fallback
        }
        let map = mapClass.init(frame: UIScreen.main.bounds)

        AMapBridge.setProperty(map, "showsUserLocation", true)
        AMapBridge.setProperty(map, "showTraffic", showTraffic)
        AMapBridge.setProperty(map, "showsBuildings", effectiveShow3DBuildings)
        AMapBridge.setProperty(map, "isZoomEnabled", true)
        AMapBridge.setProperty(map, "isScrollEnabled", true)
        AMapBridge.setProperty(map, "isRotateEnabled", false)
        // userTrackingMode / cameraDegree / zoomLevel 都不在 makeUIView 里设：此时视图
        // 还没进层级、高德内部 delegate/weak 引用未就绪，KVC 会触发 objc_initWeak 崩溃。
        // 全部延后到 updateUIView 首次调用再设（车头朝上 + 俯角 + 车道级缩放）。
        AMapBridge.setProperty(map, "showsCompass", false) // 指南针交给底部方位尺，避免遮挡画面
        // 【v2.18.56】显示细节：比例尺真正接入开关、POI 标注可控、关闭室内地图避免驾车弹层
        AMapBridge.setProperty(map, "showsScale", showScale)
        AMapBridge.setProperty(map, "showsPointsOfInterest", showPOI)
        AMapBridge.setProperty(map, "showsIndoorMap", false)
        context.coordinator.appliedScale = showScale
        context.coordinator.appliedPOI = showPOI
        // 【v2.18.6】地图类型：auto 跟随日夜；否则按用户选的标准/卫星/夜间
        let night = Self.isNighttime()
        applyMapStyle(map, night: night)
        context.coordinator.lastNight = night
        context.coordinator.lastMapType = mapTypeMode

        Diagnostics.shared.write("map: AMap 底图就绪 (initWithFrame, traffic=\(showTraffic), night=\(night))")
        return map
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        let c = context.coordinator
        // 【闪退修复】相机俯角/缩放延后到这里设：此时视图已在层级、高德内部 delegate
        // 已就绪，KVC 设 cameraDegree 不会再触发 objc_initWeak 崩溃。只设一次。
        if !c.cameraApplied {
            c.cameraApplied = true
            // 车头朝上 + 连续跟随（高德内部完成 GCJ-02 转换与旋转）
            AMapBridge.setProperty(uiView, "userTrackingMode", Self.trackingFollowHeading)
            // 【v2.18.38】俯角用用户设定值（默认 62，车机风可 +/- 调节）
            setNumber(uiView, "cameraDegree", cameraTilt)
            setNumber(uiView, "zoomLevel", baseZoom)
            c.appliedBaseZoom = baseZoom
            c.lastManualTilt = cameraTilt
            // 【v2.18.38】把高德原生蓝点钉到与 SwiftUI 火箭相同的锚点，两者合一
            if let a = puckAnchor {
                AMapBridge.setProperty(uiView, "screenAnchor", NSValue(cgPoint: a))
                c.appliedAnchor = a
            }
        }
        // 【v2.18.38】锚点变化（横竖屏切换）时重新钉蓝点
        if let a = puckAnchor {
            let prev = c.appliedAnchor
            let changed = prev == nil || abs((prev?.x ?? 0) - a.x) > 0.005 || abs((prev?.y ?? 0) - a.y) > 0.005
            if changed {
                AMapBridge.setProperty(uiView, "screenAnchor", NSValue(cgPoint: a))
                c.appliedAnchor = a
            }
        }
        // 【v2.18.38】倾角变化（用户点 +/-）时写入；车机风用手动值，不让动态视角覆盖
        // 【v2.18.60】动态跟车开启时俯角由 applyDynamicView 以 cameraTilt 为基准联动，这里只记录手动值变化
        if forceHeadingUp, c.lastManualTilt != cameraTilt {
            c.lastManualTilt = cameraTilt
            if !(dynamicFollowView && autoFollow) {
                c.appliedTilt = cameraTilt
                setNumber(uiView, "cameraDegree", cameraTilt)
            }
        }
        // 时间跨越白天/夜晚时自动切换底图（例如 18:00 到点、清晨 6:00 到点）
        let night = Self.isNighttime()
        // 【v2.18.6】地图类型变化（用户切换 自动/标准/卫星/夜间）或 auto 模式下日夜跨越，都重设 mapType
        if c.lastNight != night || c.lastMapType != mapTypeMode {
            c.lastNight = night
            c.lastMapType = mapTypeMode
            applyMapStyle(uiView, night: night)
            Diagnostics.shared.write("map: 底图切换 mode=\(mapTypeMode.title) night=\(night)")
        }
        if c.appliedTraffic != showTraffic {
            c.appliedTraffic = showTraffic
            AMapBridge.setProperty(uiView, "showTraffic", showTraffic)
            Diagnostics.shared.write("map: showTraffic=\(showTraffic)")
        }
        if c.appliedBuildings != effectiveShow3DBuildings {
            c.appliedBuildings = effectiveShow3DBuildings
            AMapBridge.setProperty(uiView, "showsBuildings", effectiveShow3DBuildings)
        }
        // 【v2.18.56】比例尺 / POI 开关即时生效（修复此前比例尺开关未接线的问题）
        if c.appliedScale != showScale {
            c.appliedScale = showScale
            AMapBridge.setProperty(uiView, "showsScale", showScale)
        }
        if c.appliedPOI != showPOI {
            c.appliedPOI = showPOI
            AMapBridge.setProperty(uiView, "showsPointsOfInterest", showPOI)
        }
        // 【v2.18.57】设置页切换视野档位即时生效，无需重启 App
        if c.appliedBaseZoom != baseZoom {
            c.appliedBaseZoom = baseZoom
            c.lastDynZoom = baseZoom
            // 【v2.18.59】档位切换带过渡动画
            setZoom(uiView, baseZoom, animated: true)
        }

        // 【v2.18.6】动态跟车视角（按车速调俯角/缩放）
        applyDynamicView(uiView, context: c)

        // 高德在用户手动拖动/缩放地图时会自动把 userTrackingMode 关掉，
        // 导致蓝色小三角不再跟随车头转动。这里在车速表/指南针页（非自由地图模式）自动恢复
        // 「车头朝上跟随」，让小三角持续跟随手机方向。
        // 【v2.18.37】车机风横屏（forceHeadingUp）下不再受 speedKmh>1 限制：
        // 静止时磁力计航向依然有效，地图必须保持车头朝上，否则一停车地图就停在拖动角度显得歪。
        if autoFollow, forceHeadingUp || speedKmh > 1 {
            let mode = AMapBridge.intProperty(uiView, "userTrackingMode") ?? -1
            if mode != Self.trackingFollowHeading {
                AMapBridge.setProperty(uiView, "userTrackingMode", Self.trackingFollowHeading)
            }
        }

        guard c.lastTick != command.tick else { return }
        c.lastTick = command.tick
        switch command.action {
        case .recenter:
            AMapBridge.setProperty(uiView, "userTrackingMode", Self.trackingFollowHeading)
            // 【v2.18.59】回中缩放用过渡动画，镜头回去不突兀
            setZoom(uiView, baseZoom, animated: true)
            // 【v2.18.56】回中时恢复用户设定的俯角，避免被动态/手势改歪后回中不复位
            // 【v2.18.59】非车机风也统一复位俯角；动态视角开启时下一帧会按车速重新接管
            c.appliedTilt = cameraTilt
            setNumber(uiView, "cameraDegree", cameraTilt)
            // 重置动态视角记忆值，保证回中后按当前车速重新计算
            c.lastDynDegree = -1
            c.lastDynZoom = -1
            // 【v2.18.60】回中恢复动态视角接管
            c.userZoomLockSpeed = -1
        case .zoomIn:
            let now = floatNumber(uiView, "zoomLevel") ?? baseZoom
            let z = min(now + 1, 20)
            // 【v2.18.59】手动 ＋ 缩放带过渡动画
            setZoom(uiView, z, animated: true)
            // 【v2.18.58】同步动态视角记忆值：手动 +/- 后速度不变时不再被下一帧动态 zoom 覆盖
            c.lastDynZoom = round(z * 2) / 2
            // 【v2.18.60】手动缩放后进入用户接管：车速变化不足 8km/h 前不再被动态视角改回
            c.userZoomLockSpeed = speedKmh
        case .zoomOut:
            let now = floatNumber(uiView, "zoomLevel") ?? baseZoom
            let z = max(now - 1, 3)
            // 【v2.18.59】手动 － 缩放带过渡动画
            setZoom(uiView, z, animated: true)
            c.lastDynZoom = round(z * 2) / 2
            // 【v2.18.60】手动缩放后进入用户接管：车速变化不足 8km/h 前不再被动态视角改回
            c.userZoomLockSpeed = speedKmh
        case .none:
            break
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    /// 地图在 RootView 创建得比巡航服务早，这里兜底确保 Key 先设好
    private func ensureKey() {
        guard let s = AMapBridge.sharedInstance("AMapServices",
                                                 selectors: ["sharedServices", "sharedInstance"]) else { return }
        let current = AMapBridge.getProperty(s, "apiKey") as? String
        if current == nil || current?.isEmpty == true {
            AMapBridge.setProperty(s, "apiKey", AppConfig.amapKey)
            AMapBridge.setProperty(s, "enableHTTPS", true)
        }
    }

    /// 本地时间判断夜间：18:00–06:00 为暗色，其余为白天浅色。
    /// 【v2.8.1 调亮白天】设置里"强制夜间地图"默认关闭：白天走浅色底图，红蓝掌机深色游戏层
    /// 随之减弱 wash，白天明亮；夜间自动转暗色底图 + 完整深色游戏层。
    static func isNighttime() -> Bool {
        let forced = (UserDefaults.standard.object(forKey: "gpstracker.forceNightMap") as? Bool) ?? false
        if forced { return true }
        let h = Calendar.current.component(.hour, from: Date())
        return h >= 18 || h < 6
    }

    /// 【v2.18.6】高德 mapType：
    /// auto → 白天 Standard(0)/夜间 StandardNight(2)；
    /// standard=0 卫星=1(MAMapTypeSatellite) 夜间=2。
    /// 【v2.18.42】satellite3D：卫星影像(1)，立体楼由 effectiveShow3DBuildings 强制打开。
    private func applyMapStyle(_ obj: NSObject, night: Bool) {
        let type: Int
        switch mapTypeMode {
        case .auto:    type = night ? 2 : 0
        case .standard: type = 0
        case .satellite: type = 1
        case .night:   type = 2
        case .satellite3D: type = 1
        }
        AMapBridge.setProperty(obj, "mapType", type)
    }

    /// 【v2.18.42】实际是否显示 3D 建筑：用户开关 or 卫星3D 模式（强制）。
    private var effectiveShow3DBuildings: Bool {
        show3DBuildings || mapTypeMode.forces3DBuildings
    }

    /// 【v2.18.6】动态跟车视角：车速越高镜头越拉远（俯角↓、zoom↓），低速拉近看细节。
    /// 只在 non-navigation 巡航底图生效；变化超过阈值才写，避免每帧 KVC 抖动。
    private func applyDynamicView(_ obj: NSObject, context c: Coordinator) {
        // 只在车速表巡航页（自动跟随）生效；地图 tab 自由浏览时不抢用户手动缩放
        guard dynamicFollowView, autoFollow else { return }
        // 【v2.18.60】手动缩放后由用户接管：车速变化不足 8km/h 时不覆盖，回中或明显变速后恢复自动
        if c.userZoomLockSpeed >= 0 {
            if abs(speedKmh - c.userZoomLockSpeed) < 8 { return }
            c.userZoomLockSpeed = -1
        }
        // 【v2.18.57】基准视野随档位（近17.8/标准16.5/远15.2），
        // 车速 0→120km/h 再拉远 2.0 级（标准档 16.5→14.5），俯角再降 8° 保留立体感
        let v = min(max(speedKmh, 0), 120)
        // 【v2.18.60】俯角以 cameraTilt 为基准：车机横屏也联动，用户 +/- 改过的手动值优先
        let degree: Float = cameraTilt - Float(v / 120) * 8
        let zoom: Float = baseZoom - Float(v / 120) * 2.0
        let dRound = round(degree)
        let zRound = round(zoom * 2) / 2   // zoom 0.5 步进，减少写入次数
        if c.lastDynDegree != dRound || c.lastDynZoom != zRound {
            c.lastDynDegree = dRound
            c.lastDynZoom = zRound
            // 【v2.18.60】车机横屏也联动俯角（以 cameraTilt 为基准），手动 +/- 的值优先
            c.appliedTilt = dRound
            setNumber(obj, "cameraDegree", dRound)
            // 【v2.18.59】车速驱动的缩放缓动过渡（每 0.5 级才触发一次，动画不互相打架）
            setZoom(obj, zRound, animated: true)
        }
    }

    /// 【v2.18.59】带过渡动画设置缩放：优先走高德 setZoomLevel:animated:，方法不存在时安全回退为直接赋值
    private func setZoom(_ obj: NSObject, _ z: Float, animated: Bool) {
        if animated, AMapBridge.callInstanceDoubleBool(obj, "setZoomLevel:animated:", Double(z), true) {
            return
        }
        setNumber(obj, "zoomLevel", z)
    }

    private func setNumber(_ obj: NSObject, _ key: String, _ value: Float) {
        obj.setValue(NSNumber(value: value), forKey: key)
    }

    private func floatNumber(_ obj: NSObject, _ key: String) -> Float? {
        (obj.value(forKey: key) as? NSNumber)?.floatValue
    }

    final class Coordinator: NSObject {
        var lastTick = 0
        var appliedBuildings = true
        var appliedTraffic = false
        var lastNight: Bool? = nil
        var lastMapType: MapTypeMode? = nil
        var lastDynDegree: Float = 0  // 动态视角上次写入，去抖动
        var lastDynZoom: Float = 0
        var cameraApplied = false     // cameraDegree/zoomLevel 是否已延后设置
        var skipCamera = false        // 降级创建时跳过 cameraDegree（避免裸对象 weak 崩溃）
        var appliedAnchor: CGPoint? = nil  // v2.18.38 高德蓝点当前锚点
        var appliedTilt: Float = -1        // v2.18.38 上次写入的俯角
        var lastManualTilt: Float = -1      // 【v2.18.60】上次用户手动设定的俯角（检测 +/- 变化）
        var userZoomLockSpeed: Double = -1  // 【v2.18.60】手动缩放接管时的车速（-1=未接管）
        var appliedScale: Bool? = nil      // v2.18.56 比例尺开关上次写入值
        var appliedPOI: Bool? = nil        // v2.18.56 POI 开关上次写入值
        var appliedBaseZoom: Float = -1    // v2.18.57 视野档位上次写入值
        // 跟随、车头朝上、坐标转换全部由 SDK 内部处理，不设 delegate，
        // 避免依赖不同 SDK 版本的方法签名。
    }
}
