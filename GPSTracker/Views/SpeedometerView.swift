import SwiftUI

struct SpeedometerView: View {

    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var cruise: CruiseService

    @ObservedObject private var battery = BatteryMonitor.shared

    /// 表盘量程随速度自适应，避免高速时指针打满
    private var scaleKmh: Double {
        let needed = max(loc.speedKmh * 1.25, 40)
        for candidate in [40.0, 80, 120, 160, 200, 240, 300] where candidate >= needed {
            return candidate
        }
        return 300
    }

    var body: some View {
        GeometryReader { geo in
            let gaugeSize = min(geo.size.height - 24, geo.size.width * 0.52)

            HStack(spacing: 18) {
                SpeedGauge(
                    speed: settings.unit.value(fromKmh: loc.speedKmh),
                    maxScale: settings.unit.value(fromKmh: scaleKmh),
                    unitText: settings.unit.short
                )
                .frame(width: gaugeSize, height: gaugeSize)

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        StatCard(icon: "gauge",
                                 title: "最高速度",
                                 value: settings.speedText(stats.maxSpeed),
                                 unit: settings.unit.short,
                                 tint: Theme.red)
                        StatCard(icon: "chart.line.uptrend.xyaxis",
                                 title: "平均速度",
                                 value: settings.speedText(stats.avgSpeed),
                                 unit: settings.unit.short,
                                 tint: Theme.blue)
                    }

                    HStack(spacing: 10) {
                        StatCard(icon: "map.fill",
                                 title: "里程",
                                 value: settings.distanceText(stats.distanceKm),
                                 unit: settings.unit.distanceUnit,
                                 tint: Theme.purple)
                        StatCard(icon: "clock",
                                 title: "用时",
                                 value: timeText(stats.duration),
                                 unit: "",
                                 tint: Theme.green)
                    }

                    HStack(spacing: 10) {
                        StatCard(icon: "battery.75",
                                 title: "电量",
                                 value: battery.level >= 0 ? "\(battery.level)" : "--",
                                 unit: "%",
                                 tint: battery.level <= 20 ? Theme.red : Theme.green)

                        cruiseCard
                    }

                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
    }

    private var detailText: String {
        if cruise.active { return cruise.statusText }
        if !cruise.lastError.isEmpty { return cruise.lastError }
        return cruise.statusText
    }

    private var cruiseCard: some View {
        Button {
            cruise.toggle()
        } label: {
            HStack(spacing: 10) {
                Circle()
                    .fill(cruise.active ? Theme.green : Theme.textFaint)
                    .frame(width: 8, height: 8)
                    .overlay(
                        Circle().stroke((cruise.active ? Theme.green : Theme.textFaint).opacity(0.35), lineWidth: 4)
                            .scaleEffect(cruise.active ? 1.6 : 1.0)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("巡航电子狗")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Theme.textFaint)
                    Text(detailText)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(cruise.active ? Theme.green : Theme.textDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
                Image(systemName: cruise.active ? "pause.fill" : "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Theme.textDim)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel(radius: 14)
        }
        .buttonStyle(.plain)
    }

    private func timeText(_ t: TimeInterval) -> String {
        let total = Int(t)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d", h, m) : String(format: "%d:%02d", m, s)
    }
}
