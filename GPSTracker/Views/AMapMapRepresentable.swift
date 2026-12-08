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
    /// true=地图 tab（自由浏览，不自动抢回跟随）；false=车速表/指南针页（自动恢复车头跟随）
    var autoFollow: Bool = true

    /// 车道级默认缩放级别（高德 3~20，越大越近）
    static let defaultZoom: Float = 18.5
    /// MAUserTrackingModeFollowWithHeading = 2
    private static let trackingFollowHeading = 2

    func makeUIView(context: Context) -> UIView {
        ensureKey()

        // 【闪退修复 v1.9.4】必须用 initWithFrame: 正规初始化 MAMapView。
        // 旧的 makeInstance 是 class_createInstance + 裸调 init，对象内部的 delegate /
        // weak 引用相关 ivar 没初始化完整；紧接着 KVC 设 cameraDegree 触发高德
        // updateInternalMapStatus → objc_initWeak 对未初始化对象建 weak → _objc_fatal 崩溃。
        // 崩溃栈：MapHeadingBar.body → makeUIView → setValue:forKey → MAMapView → objc_initWeak。
        let map: UIView
        if let v = AMapBridge.makeView("MAMapView", frame: UIScreen.main.bounds) as? UIView {
            map = v
        } else if let v = AMapBridge.makeInstance("MAMapView") as? UIView {
            // 极端降级：makeView 不可用才退回旧方式（此时跳过会触发崩溃的 cameraDegree）
            map = v
            context.coordinator.skipCamera = true
        } else {
            let fallback = UIView()
            fallback.backgroundColor = .black
            return fallback
        }

        AMapBridge.setProperty(map, "showsUserLocation", true)
        AMapBridge.setProperty(map, "showTraffic", showTraffic)
        AMapBridge.setProperty(map, "showsBuildings", show3DBuildings)
        AMapBridge.setProperty(map, "isZoomEnabled", true)
        AMapBridge.setProperty(map, "isScrollEnabled", true)
        AMapBridge.setProperty(map, "isRotateEnabled", false)
        // userTrackingMode / cameraDegree / zoomLevel 都不在 makeUIView 里设：此时视图
        // 还没进层级、高德内部 delegate/weak 引用未就绪，KVC 会触发 objc_initWeak 崩溃。
        // 全部延后到 updateUIView 首次调用再设（车头朝上 + 俯角 + 车道级缩放）。
        AMapBridge.setProperty(map, "showsCompass", false) // 指南针交给底部方位尺，避免遮挡画面
        // 按本地时间切日夜间底图：白天 Standard(0) 浅色，夜间 StandardNight(2) 暗色
        let night = Self.isNighttime()
        applyMapStyle(map, night: night)
        context.coordinator.lastNight = night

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
            if !c.skipCamera {
                setNumber(uiView, "cameraDegree", 55)
            }
            setNumber(uiView, "zoomLevel", Self.defaultZoom)
        }
        // 时间跨越白天/夜晚时自动切换底图（例如 18:00 到点、清晨 6:00 到点）
        let night = Self.isNighttime()
        if c.lastNight != night {
            c.lastNight = night
            applyMapStyle(uiView, night: night)
            Diagnostics.shared.write("map: 日夜间切换 night=\(night)")
        }
        if c.appliedTraffic != showTraffic {
            c.appliedTraffic = showTraffic
            AMapBridge.setProperty(uiView, "showTraffic", showTraffic)
            Diagnostics.shared.write("map: showTraffic=\(showTraffic)")
        }
        if c.appliedBuildings != show3DBuildings {
            c.appliedBuildings = show3DBuildings
            AMapBridge.setProperty(uiView, "showsBuildings", show3DBuildings)
        }

        // 高德在用户手动拖动/缩放地图时会自动把 userTrackingMode 关掉，
        // 导致蓝色小三角不再跟随车头转动。这里在车速表/指南针页（非自由地图模式）
        // 且正在移动时自动恢复「车头朝上跟随」，让小三角持续跟随手机方向。
        if autoFollow, speedKmh > 1 {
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
            setNumber(uiView, "zoomLevel", Self.defaultZoom)
        case .zoomIn:
            let now = floatNumber(uiView, "zoomLevel") ?? Self.defaultZoom
            setNumber(uiView, "zoomLevel", min(now + 1, 20))
        case .zoomOut:
            let now = floatNumber(uiView, "zoomLevel") ?? Self.defaultZoom
            setNumber(uiView, "zoomLevel", max(now - 1, 3))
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

    /// 本地时间判断夜间：18:00–06:00 为暗色，其余为白天浅色
    static func isNighttime() -> Bool {
        let h = Calendar.current.component(.hour, from: Date())
        return h >= 18 || h < 6
    }

    /// 高德 mapType：0=MAMapTypeStandard(白天浅色)  2=MAMapTypeStandardNight(夜间暗色)
    private func applyMapStyle(_ obj: NSObject, night: Bool) {
        AMapBridge.setProperty(obj, "mapType", night ? 2 : 0)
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
        var cameraApplied = false     // cameraDegree/zoomLevel 是否已延后设置
        var skipCamera = false        // 降级创建时跳过 cameraDegree（避免裸对象 weak 崩溃）
        // 跟随、车头朝上、坐标转换全部由 SDK 内部处理，不设 delegate，
        // 避免依赖不同 SDK 版本的方法签名。
    }
}
