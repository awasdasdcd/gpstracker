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

    /// 车道级默认缩放级别（高德 3~20，越大越近）
    static let defaultZoom: Float = 18.5
    /// MAUserTrackingModeFollowWithHeading = 2
    private static let trackingFollowHeading = 2

    func makeUIView(context: Context) -> UIView {
        ensureKey()

        guard let map = AMapBridge.makeInstance("MAMapView") as? UIView else {
            // 理论上不会发生（makeUIView 只在 hasClass 分支被调用），兜个底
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
        // 车头朝上 + 连续跟随：高德内部完成 GCJ-02 转换与旋转
        AMapBridge.setProperty(map, "userTrackingMode", Self.trackingFollowHeading)
        setNumber(map, "cameraDegree", 55)              // 俯角，和原版车道级构图一致
        setNumber(map, "zoomLevel", Self.defaultZoom)
        if #available(iOS 13.0, *) {
            map.overrideUserInterfaceStyle = .dark
        }

        Diagnostics.shared.write("map: AMap 底图就绪 (followHeading, traffic=\(showTraffic))")
        return map
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        let c = context.coordinator
        if c.appliedTraffic != showTraffic {
            c.appliedTraffic = showTraffic
            AMapBridge.setProperty(uiView, "showTraffic", showTraffic)
            Diagnostics.shared.write("map: showTraffic=\(showTraffic)")
        }
        if c.appliedBuildings != show3DBuildings {
            c.appliedBuildings = show3DBuildings
            AMapBridge.setProperty(uiView, "showsBuildings", show3DBuildings)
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
        // 跟随、车头朝上、坐标转换全部由 SDK 内部处理，不设 delegate，
        // 避免依赖不同 SDK 版本的方法签名。
    }
}
