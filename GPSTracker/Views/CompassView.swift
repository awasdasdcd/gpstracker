import SwiftUI

struct CompassView: View {

    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var settings: AppSettings

    private var directionText: String {
        let names = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        let idx = Int((loc.heading / 45).rounded()) % 8
        return names[idx]
    }

    var body: some View {
        GeometryReader { geo in
            let dialSize = min(geo.size.height - 24, geo.size.width * 0.5)

            HStack(spacing: 18) {
                CompassDial(heading: loc.heading, degrees: loc.heading < 0 ? 0 : loc.heading)
                    .frame(width: dialSize, height: dialSize)

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        StatCard(icon: "mountain.2.fill",
                                 title: "海拔",
                                 value: String(format: "%.0f", loc.altitude),
                                 unit: "m",
                                 tint: Theme.purple)
                        StatCard(icon: "arrow.up.and.down.and.arrow.left.and.right",
                                 title: "定位精度",
                                 value: loc.hasFix ? String(format: "±%.0f", loc.accuracy) : "--",
                                 unit: "m",
                                 tint: loc.accuracy < 15 ? Theme.green : Theme.orange)
                    }

                    HStack(spacing: 10) {
                        StatCard(icon: "location.fill",
                                 title: "纬度",
                                 value: loc.hasFix ? String(format: "%.6f", loc.latitude) : "--",
                                 unit: "",
                                 tint: Theme.cyan)
                        StatCard(icon: "location.fill",
                                 title: "经度",
                                 value: loc.hasFix ? String(format: "%.6f", loc.longitude) : "--",
                                 tint: Theme.blue)
                    }

                    StatCard(icon: "gauge",
                             title: "当前速度",
                             value: settings.speedText(loc.speedKmh),
                             unit: settings.unit.short,
                             tint: Theme.red)

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
    }
}

/// 指南针表盘：整张刻度盘随方向反向旋转，顶部有固定基准线
struct CompassDial: View {

    var heading: Double
    var degrees: Double

    private let cardinals: [(String, Double)] = [
        ("北", 0), ("东", 90), ("南", 180), ("西", 270)
    ]

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2 - 6

            ZStack {
                // 外圈
                Circle()
                    .stroke(Color.white.opacity(0.07), lineWidth: 1)
                    .frame(width: radius * 2, height: radius * 2)

                // 刻度盘（整体反向旋转）
                ZStack {
                    ForEach(0..<72, id: \.self) { i in
                        let major = i % 9 == 0
                        Rectangle()
                            .fill(Color.white.opacity(major ? 0.55 : 0.16))
                            .frame(width: major ? 2.4 : 1.2, height: major ? size * 0.055 : size * 0.03)
                            .offset(y: -(radius - (major ? size * 0.035 : size * 0.02)))
                            .rotationEffect(.degrees(Double(i) * 5))
                    }

                    ForEach(0..<cardinals.count, id: \.self) { i in
                        Text(cardinals[i].0)
                            .font(.system(size: size * 0.085, weight: .bold, design: .rounded))
                            .foregroundColor(cardinals[i].0 == "北" ? Theme.red : Theme.text.opacity(0.75))
                            .offset(y: -(radius - size * 0.13))
                            .rotationEffect(.degrees(cardinals[i].1))
                    }
                }
                .rotationEffect(.degrees(-heading))

                // 顶部基准指针
                Triangle()
                    .fill(Theme.cyan)
                    .frame(width: size * 0.05, height: size * 0.055)
                    .offset(y: -(radius + size * 0.012))

                // 中心读数
                VStack(spacing: -size * 0.01) {
                    Text(String(format: "%.0f", degrees))
                        .font(.system(size: size * 0.20, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Theme.text)
                    Text("度")
                        .font(.system(size: size * 0.05, weight: .semibold))
                        .foregroundColor(Theme.textFaint)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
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
