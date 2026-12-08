import SwiftUI
import CoreLocation

/// 底图 + 原版那种"中间开窗、四周雾化"的边缘处理 + 底部的方位尺
struct MapSurface: View {

    var bottomInset: CGFloat = 0
    var showsZoomControls: Bool = false
    var show3DBuildings: Bool = true
    var showTraffic: Bool = false
    var showScale: Bool = false
    /// true=地图 tab：全屏纯地图、不雾化开窗；false=车速表/指南针页：中间开窗、四周雾化
    var mapMode: Bool = false

    @EnvironmentObject private var loc: LocationService
    @ObservedObject private var mapCtl = MapController.shared

    /// 【v2.0.3 排除法诊断开关】true=首屏不创建任何 UIViewRepresentable 地图，
    /// 用纯 SwiftUI 色块占位。用于验证首帧 layoutSublayersOfLayer 强转崩溃是否来自高德地图。
    /// 定位、皮肤等其他功能完全不变。诊断确认后再决定高德的最终修法。
    private static let diagnosticDisableMap = true

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if Self.diagnosticDisableMap {
                    // 诊断占位：不创建任何 UIViewRepresentable（高德/Apple 都不建）
                    Color.black.opacity(0.25)
                } else if AMapBridge.hasClass("MAMapView") {
                    // 高德底图：车标由 SDK 原生绘制（贴路、车头朝上、缩放不飘）
                    AMapMapRepresentable(command: mapCtl.command, speedKmh: loc.speedKmh,
                                         heading: loc.heading,
                                         show3DBuildings: show3DBuildings,
                                         showTraffic: showTraffic,
                                         showScale: showScale,
                                         autoFollow: !mapMode)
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
                         showScale: showScale)
    }

    /// 四周压暗：上/下强、左右弱，让地图只从表盘之间的中间"开窗"透出来
    private func vignette(_ s: CGSize) -> some View {
        ZStack {
            LinearGradient(stops: [.init(color: .black, location: 0),
                                   .init(color: .black.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: s.height * 0.26)
                .frame(maxHeight: .infinity, alignment: .top)

            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0),
                                   .init(color: .black, location: 0.72),
                                   .init(color: .black, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: s.height * 0.55)
                .frame(maxHeight: .infinity, alignment: .bottom)

            LinearGradient(stops: [.init(color: .black, location: 0),
                                   .init(color: .black, location: 0.32),
                                   .init(color: .black.opacity(0), location: 1)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: s.width * 0.34)
                .frame(maxWidth: .infinity, alignment: .leading)

            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0),
                                   .init(color: .black, location: 0.68),
                                   .init(color: .black, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: s.width * 0.34)
                .frame(maxWidth: .infinity, alignment: .trailing)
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
