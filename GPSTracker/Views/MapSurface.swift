import SwiftUI
import CoreLocation

/// 【v2.18.38】车机横屏车标锚点：SwiftUI 火箭与高德原生蓝点共用同一个屏幕比例坐标，
/// 让两者严格重合（此前火箭按像素算、蓝点用高德默认锚点，两个标记分开显示）。
enum CarPuckAnchor {
    /// 返回归一化的屏幕比例坐标（0~1）。与 AppleCarDashboardView 里车标位置公式保持一致。
    static func point(width W: CGFloat, height H: CGFloat) -> CGPoint {
        let base = min(min(W, H), 620)
        let discR = base * 0.255
        let botH = base * 0.105
        let leftEdge = W * 0.098 + base * 0.135
        let rightEdge = W - discR * 1.18
        let puckX = (leftEdge + rightEdge) * 0.5
        let puckY = (H - botH) * 0.475
        return CGPoint(x: W > 0 ? puckX / W : 0.5,
                       y: H > 0 ? puckY / H : 0.475)
    }

    /// 【v2.18.49】EVA01 仪表：地图蓝点钉到右侧 NAVI 开窗中心，
    /// 让地图焦点从屏幕中间移到右栏透明窗（左 28.5% + 中 43% → 右栏起点 71.5%，中心约 86%）。
    static func eva01Point(width W: CGFloat, height H: CGFloat) -> CGPoint {
        let x = W > 0 ? 0.855 : 0.855
        let y = H > 0 ? 0.47 : 0.47
        return CGPoint(x: x, y: y)
    }
}

/// 底图 + 原版那种"中间开窗、四周雾化"的边缘处理 + 底部的方位尺
struct MapSurface: View {

    var bottomInset: CGFloat = 0
    var showsZoomControls: Bool = false
    var show3DBuildings: Bool = true
    var showTraffic: Bool = false
    var showScale: Bool = false
    /// 【v2.18.6】地图类型 + 动态跟车视角
    var mapTypeMode: MapTypeMode = .auto
    var dynamicFollowView: Bool = false
    /// true=地图 tab：全屏纯地图、不雾化开窗；false=车速表/指南针页：中间开窗、四周雾化
    var mapMode: Bool = false
    /// 【v2.18.37】车机风横屏：强制地图车头朝上（静止也保持跟随）
    var forceHeadingUp: Bool = false
    /// 【v2.18.38】高德原生蓝点的屏幕锚点（归一化比例），与 SwiftUI 火箭重合
    var puckAnchor: CGPoint? = nil
    /// 【v2.18.38】地图俯角（用户手动调节）【v2.18.42】默认 58→62
    var cameraTilt: Float = 62

    @EnvironmentObject private var loc: LocationService
    @ObservedObject private var mapCtl = MapController.shared

    /// 【v2.0.4】高德地图已恢复。v2.0.3 诊断版确认：关闭地图+皮肤配色后首帧不再崩溃，
    /// 而 v1.9.9（有高德、无自定义皮肤注入）本就稳定，故根因为自定义皮肤 Color(.sRGB,..)
    /// 构造，已在本版改为 SafeColor(deviceRGB)。地图用 v1.9.9 验证过的正规 init 恢复。
    var body: some View {
        GeometryReader { geo in
            ZStack {
                if AMapBridge.hasClass("MAMapView") {
                    // 高德底图：车标由 SDK 原生绘制（贴路、车头朝上、缩放不飘）
                    AMapMapRepresentable(command: mapCtl.command, speedKmh: loc.speedKmh,
                                         heading: loc.heading,
                                         show3DBuildings: show3DBuildings,
                                         showTraffic: showTraffic,
                                         showScale: showScale,
                                         mapTypeMode: mapTypeMode,
                                         dynamicFollowView: dynamicFollowView,
                                         autoFollow: !mapMode,
                                         forceHeadingUp: forceHeadingUp,
                                         puckAnchor: puckAnchor,
                                         cameraTilt: cameraTilt)
                } else {
                    // Apple 地图降级时才用 SwiftUI 固定车标
                    mapKitLayer
                    VehiclePuck()
                        .frame(width: 44, height: 44)
                        .position(x: geo.size.width / 2,
                                  y: geo.size.height * MapRepresentable.anchorY)
                        .shadow(color: .black.opacity(0.6), radius: 6)
                }

                // 车速表/指南针页才雾化开窗；地图 tab 保持全屏清晰地图
                if !mapMode {
                    vignette(geo.size)
                }

                MapHeadingBar(heading: loc.heading)
                    .padding(.bottom, bottomInset + 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)

                if showsZoomControls {
                    MapZoomControls(compact: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                        .padding(.trailing, 14)
                        .padding(.bottom, bottomInset + 56)
                }
            }
            .clipped()
        }
    }

    /// Apple 地图降级层（高德 SDK 不可用时）
    private var mapKitLayer: some View {
        MapRepresentable(command: mapCtl.command, speedKmh: loc.speedKmh,
                         heading: loc.heading,
                         show3DBuildings: show3DBuildings,
                         showTraffic: showTraffic,
                         showScale: showScale,
                         mapTypeMode: mapTypeMode)
    }

    /// 四周压暗：v2.1.1 起开窗雾化主要由 AtmosphereLayer 的壁纸遮罩负责，
    /// 这里只保留顶部状态栏/底部 tab 区域极轻压暗，不再盖住圆角窗内地图。
    private func vignette(_ s: CGSize) -> some View {
        // v2.1.5：减弱暗角，让窗内地图路网更清晰可见
        ZStack {
            LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0),
                                   .init(color: .black.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: s.height * 0.10)
                .frame(maxHeight: .infinity, alignment: .top)

            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0),
                                   .init(color: .black.opacity(0.35), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: s.height * 0.12)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .allowsHitTesting(false)
    }
}

/// 底部方位读数（极简版）。
///
/// ⚠️ 崩溃教训（v2.0.2）：这个视图的 body 曾是 `GeometryReader + Canvas/ForEach`
/// 的嵌套闭包，iOS 16.3 首帧渲染时在 SwiftUI AttributeGraph 求值阶段触发
/// `swift_dynamicCast → getNonNullSrcObject → fatalError` 必崩。改绘制方式无效
/// （崩溃栈 SwiftUI 内部偏移完全不变），根因是那些嵌套闭包本身。
/// 现在只保留一个纯 Text，零闭包、零 GeometryReader、零 ForEach、零 position，
/// 彻底消除强转触发面。方位刻度不再绘制，但角度+方位名读数完整保留。
struct MapHeadingBar: View {

    var heading: Double

    private var shownHeading: Double {
        guard heading.isFinite else { return 0 }
        let h = heading.truncatingRemainder(dividingBy: 360)
        return h < 0 ? h + 360 : h
    }

    private func cardinal(_ deg: Double) -> String {
        let names = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        guard deg.isFinite else { return "北" }
        var v = deg.truncatingRemainder(dividingBy: 360)
        if v < 0 { v += 360 }
        let idx = Int((v / 45).rounded()) % 8
        return names[idx]
    }

    var body: some View {
        Text("\(Int(shownHeading.rounded()))° \(cardinal(shownHeading))")
            .font(.system(size: 13, weight: .bold))
            .monospacedDigit()
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.55), radius: 3, y: 1)
    }
}

/// 固定在屏幕上的车头箭头。车头朝上模式下永远指向上方，地图在它下面旋转移动。
struct VehiclePuck: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.34))
                .frame(width: 40, height: 40)
            // 箭头（尖端朝上）
            Path { p in
                p.move(to: CGPoint(x: 22, y: 4))
                p.addLine(to: CGPoint(x: 33, y: 38))
                p.addLine(to: CGPoint(x: 22, y: 30))
                p.addLine(to: CGPoint(x: 11, y: 38))
                p.closeSubpath()
            }
            .fill(Color(red: 0.17, green: 0.48, blue: 0.96))
            .overlay(
                Path { p in
                    p.move(to: CGPoint(x: 22, y: 4))
                    p.addLine(to: CGPoint(x: 33, y: 38))
                    p.addLine(to: CGPoint(x: 22, y: 30))
                    p.addLine(to: CGPoint(x: 11, y: 38))
                    p.closeSubpath()
                }
                .stroke(Color.white, lineWidth: 2)
            )
        }
    }
}
