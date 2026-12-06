import SwiftUI

/// 车速表页：左右两块表盘浮在地图"开窗"上，顶部日期 + 行程数据
struct SpeedometerView: View {

    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var cruise: CruiseService

    @ObservedObject private var battery = BatteryMonitor.shared

    var body: some View {
        GeometryReader { geo in
            let faceR = min(geo.size.width * 0.130, geo.size.height * 0.272)
            let cy = geo.size.height * 0.425

            ZStack {
                SpeedDialView(speed: settings.unit.value(fromKmh: loc.speedKmh),
                              maxScale: settings.unit == .kmh ? 180 : 120,
                              unit: settings.unit.short,
                              altitude: loc.altitude,
                              gpsAccuracy: loc.accuracy,
                              hasFix: loc.hasFix,
                              size: faceR * 2)
                    .position(x: geo.size.width * 0.20, y: cy)

                MusicDialView(size: faceR * 2,
                              batteryLevel: battery.level,
                              charging: battery.charging)
                    .position(x: geo.size.width * 0.80, y: cy)

                TopStatusBar(duration: stats.duration,
                             distanceText: String(format: "%.3f公里", settings.unit.distance(fromKm: stats.distanceKm)),
                             avgText: String(format: "%.2f%@", settings.unit.value(fromKmh: stats.avgSpeed), settings.unit.short),
                             curText: String(format: "%.2f%@", settings.unit.value(fromKmh: loc.speedKmh), settings.unit.short),
                             altitude: loc.altitude)
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
    }
}

/// 顶部：日期 + 计时/里程/平均速度/当前速度，右侧海拔
struct TopStatusBar: View {

    var duration: TimeInterval
    var distanceText: String
    var avgText: String
    var curText: String
    var altitude: Double

    var body: some View {
        ZStack {
            VStack(spacing: 3) {
                Text(dateText)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)

                HStack(spacing: 14) {
                    item("clock", timeText)
                    item("point.topleft.down.curvedto.point.bottomright.up", distanceText)
                    item("speedometer", avgText)
                    item("speedometer", curText)
                }
            }
            .shadow(color: .black.opacity(0.6), radius: 4, y: 1)

            HStack(spacing: 5) {
                Image(systemName: "mountain.2.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text(String(format: "%.1fm", altitude))
                    .font(.system(size: 11.5, weight: .medium))
            }
            .foregroundColor(.white.opacity(0.92))
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Capsule().fill(Color.black.opacity(0.34)))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 18)
            .padding(.top, 2)
        }
    }

    private func item(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
        }
        .foregroundColor(.white.opacity(0.93))
    }

    private var timeText: String {
        let total = Int(max(0, duration))
        return String(format: "%02d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }

    private var dateText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日 EEEE HH:mm"
        return f.string(from: Date())
    }
}
