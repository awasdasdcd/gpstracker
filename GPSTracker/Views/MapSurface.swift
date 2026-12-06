import SwiftUI
import CoreLocation

/// 底图 + 原版那种"中间开窗、四周雾化"的边缘处理 + 底部的方位尺 / 缩放按钮
struct MapSurface: View {

    var bottomInset: CGFloat = 0

    @EnvironmentObject private var loc: LocationService
    @State private var command = MapCommand()
    @State private var tick = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                MapRepresentable(command: command)

                vignette(geo.size)

                VStack(spacing: 4) {
                    panControls
                    MapHeadingBar(heading: loc.heading)
                }
                .padding(.bottom, bottomInset + 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            .clipped()
        }
    }

    /// 四周压暗：上/下强、左右弱，让地图只从表盘之间的中间"开窗"透出来
    private func vignette(_ s: CGSize) -> some View {
        ZStack {
            LinearGradient(stops: [.init(color: .black, location: 0),
                                   .init(color: .black.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: s.height * 0.32)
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

    private var panControls: some View {
        HStack(spacing: 6) {
            panButton("arrow.up", highlighted: false) { send(.zoomOut) }
            panButton("arrow.up", highlighted: true) { send(.recenter) }
            panButton("arrow.up", highlighted: false) { send(.zoomIn) }
        }
    }

    private func panButton(_ icon: String, highlighted: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .heavy))
                .foregroundColor(.white.opacity(0.92))
                .frame(width: 46, height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(highlighted ? Color(red: 0.20, green: 0.55, blue: 0.62).opacity(0.55)
                                          : Color.white.opacity(0.10))
                )
        }
        .buttonStyle(.plain)
    }

    private func send(_ action: MapAction) {
        tick += 1
        command = MapCommand.make(action, tick: tick)
    }
}

/// 原版底部的方位尺：5° 一格，45° 一个方位名，中间红线 + "272°西"
struct MapHeadingBar: View {

    var heading: Double

    private var shownHeading: Double { heading < 0 ? 0 : heading.truncatingRemainder(dividingBy: 360) }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let w = geo.size.width
                let mid = w / 2
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, size in
                        var d = -45.0
                        while d <= 45.0001 {
                            let x = size.width / 2 + CGFloat(d / 45.0) * (size.width / 2)
                            let major = abs(d.truncatingRemainder(dividingBy: 15)) < 0.01
                            var p = Path()
                            p.move(to: CGPoint(x: x, y: 0))
                            p.addLine(to: CGPoint(x: x, y: major ? 11 : 6))
                            ctx.stroke(p,
                                       with: .color(.white.opacity(major ? 0.85 : 0.55)),
                                       style: StrokeStyle(lineWidth: major ? 1.7 : 1, lineCap: .butt))
                            d += 5
                        }
                    }
                    .frame(width: w, height: 12)

                    Rectangle()
                        .fill(Theme.dialHand)
                        .frame(width: 2.2, height: 17)
                        .position(x: mid, y: 8)

                    ForEach(Array([-45.0, 0.0, 45.0].enumerated()), id: \.offset) { _, d in
                        Text(cardinal(shownHeading + d))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.9))
                            .position(x: mid + CGFloat(d / 45.0) * (w / 2 - 26), y: 22)
                    }
                }
            }
            .frame(height: 30)

            Text("\(Int(shownHeading.rounded()))°\(cardinal(shownHeading))")
                .font(.system(size: 13.5, weight: .bold))
                .monospacedDigit()
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.55), radius: 3, y: 1)
                .padding(.top, 1)
        }
        .frame(width: 300)
    }

    private func cardinal(_ deg: Double) -> String {
        let names = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        var v = deg.truncatingRemainder(dividingBy: 360)
        if v < 0 { v += 360 }
        let idx = Int((v / 45).rounded()) % 8
        return names[idx]
    }
}
