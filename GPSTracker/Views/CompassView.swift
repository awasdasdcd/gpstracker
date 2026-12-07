import SwiftUI

/// 指南针页：一块大罗盘浮在地图开窗上
struct CompassView: View {

    @EnvironmentObject var loc: LocationService

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            // 横屏高度只有 500 左右，原来按宽度算会让罗盘撑到 560+，顶到状态栏和底栏。
            // 改为以「高度」为主约束，横竖屏分开取系数。
            let size = landscape
                ? min(geo.size.width * 0.34, geo.size.height * 0.60)
                : min(geo.size.width * 0.56, geo.size.height * 0.34)

            ZStack {
                CompassDialView(heading: loc.heading, size: size)
                    .position(x: geo.size.width / 2,
                              y: geo.size.height * (landscape ? 0.50 : 0.46))

                VStack(spacing: 4) {
                    Text(directionText)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                    Text(String(format: "海拔 %.0f 米 · 定位精度 ±%.0f 米",
                                loc.altitude, loc.accuracy))
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.7))
                }
                .padding(.top, 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private var directionText: String {
        let names = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        let idx = Int((loc.heading / 45).rounded()) % 8
        return "\(names[idx]) \(Int(loc.heading))°"
    }
}

/// 罗盘：刻度盘随方向反向旋转，顶部固定基准线
struct CompassDialView: View {

    var heading: Double
    var size: CGFloat

    private let cardinals: [(String, Double)] = [("北", 0), ("东", 90), ("南", 180), ("西", 270)]

    var body: some View {
        let radius = size / 2

        ZStack {
            DialBackdrop(size: size)

            ZStack {
                ForEach(0..<72, id: \.self) { i in
                    let major = i % 9 == 0
                    Rectangle()
                        .fill(Color.white.opacity(major ? 0.6 : 0.18))
                        .frame(width: major ? 2 : 1.2, height: major ? radius * 0.09 : radius * 0.045)
                        .offset(y: -(radius * 0.82))
                        .rotationEffect(.degrees(Double(i) * 5))
                }

                ForEach(0..<cardinals.count, id: \.self) { i in
                    Text(cardinals[i].0)
                        .font(.system(size: radius * 0.16, weight: .bold))
                        .foregroundColor(cardinals[i].0 == "北" ? Theme.dialHand : Color.white.opacity(0.8))
                        .offset(y: -(radius * 0.60))
                        .rotationEffect(.degrees(cardinals[i].1))
                }
            }
            .rotationEffect(.degrees(-heading))

            Triangle()
                .fill(Theme.dialHand)
                .frame(width: radius * 0.09, height: radius * 0.10)
                .offset(y: -(radius * 1.02))

            VStack(spacing: -radius * 0.03) {
                Text(String(format: "%.0f", heading))
                    .font(.system(size: radius * 0.34, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(.white)
                Text("度")
                    .font(.system(size: radius * 0.10))
                    .foregroundColor(Theme.dialTop)
            }
        }
        .frame(width: size * 1.32, height: size * 1.32)
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}
