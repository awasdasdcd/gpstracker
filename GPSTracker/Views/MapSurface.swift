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

/// 原版底部的方位尺：5° 一格，45° 一个方位名，中间红线 + "272°西"
struct MapHeadingBar: View {

    var heading: Double

    /// 防御：heading 可能是 NaN/Inf（定位未就绪时），必须先过滤再做取模，
    /// 否则 Int(nan) 会触发 Swift 运行时陷阱。
    private var shownHeading: Double {
        guard heading.isFinite else { return 0 }
        let h = heading.truncatingRemainder(dividingBy: 360)
        return h < 0 ? h + 360 : h
    }

    /// 刻度偏移与原来完全一致：-45°~45°，每 5° 一格，共 19 格。
    private let ticks: [Double] = [-45, -40, -35, -30, -25, -20, -15, -10, -5,
                                   0, 5, 10, 15, 20, 25, 30, 35, 40, 45]

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let w = max(geo.size.width, 1)
                let mid = w / 2
                ZStack(alignment: .topLeading) {
                    // 不再使用 Canvas：iOS 16.3 上 Canvas 的 ShapeStyle 闭包
                    // 会走 swift_dynamicCast，nil 时 fatalError 导致首帧闪退。
                    // 改用纯 Rectangle 绘制刻度，视觉一致且零运行时强转。
                    ZStack(alignment: .topLeading) {
                        ForEach(0..<ticks.count, id: \.self) { i in
                            let d = ticks[i]
                            let major = i % 3 == 0
                            let tickH: CGFloat = major ? 11 : 6
                            let x = w / 2 + CGFloat(d / 45.0) * (w / 2)
                            Rectangle()
                                .fill(Color.white.opacity(major ? 0.85 : 0.55))
                                .frame(width: major ? 1.7 : 1, height: tickH)
                                .position(x: x, y: tickH / 2)
                        }
                    }
                    .frame(width: w, height: 12)

                    Rectangle()
                        .fill(Theme.dialHand)
                        .frame(width: 2.2, height: 17)
                        .position(x: mid, y: 8)

                    // 三个方位文字改为显式视图，避免 Array(enumerated()) 元组 KeyPath。
                    headingLabel(cardinal(shownHeading - 45), x: 26)
                    headingLabel(cardinal(shownHeading), x: mid)
                    headingLabel(cardinal(shownHeading + 45), x: w - 26)
                }
            }
            .frame(height: 30)

            Text("\(Int(shownHeading.rounded()))°\(cardinal(shownHeading))")
                .font(.system(size: 13, weight: .bold))
                .monospacedDigit()
                .foregroundColor(Color.white)
                .shadow(color: Color.black.opacity(0.55), radius: 3, y: 1)
                .padding(.top, 1)
        }
        .frame(width: 300)
    }

    private func headingLabel(_ text: String, x: CGFloat) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .medium))
            .foregroundColor(Color.white.opacity(0.9))
            .position(x: x, y: 22)
    }

    private func cardinal(_ deg: Double) -> String {
        let names = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        guard deg.isFinite else { return "北" }
        var v = deg.truncatingRemainder(dividingBy: 360)
        if v < 0 { v += 360 }
        let idx = Int((v / 45).rounded()) % 8
        return names[idx]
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
