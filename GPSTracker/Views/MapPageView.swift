import SwiftUI

/// 地图页：底图由 RootView 统一提供，这里只叠巡航信息
struct MapPageView: View {

    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var cruise: CruiseService
    @ObservedObject private var road = RoadService.shared
    @State private var showNavi = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            if cruise.isOverSpeed { overSpeedBanner }
            Spacer(minLength: 0)
            if let lane = cruise.laneText, !lane.isEmpty { laneHint(lane) }
            cruiseStats
            bottomBar
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 50)
        .overlay(alignment: .bottomTrailing) {
            VStack(spacing: 12) {
                // 醒目导航入口：常驻右下，确保任何屏幕/旧布局下都能一眼看到并点进导航页
                Button { showNavi = true } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "location.north.fill")
                            .font(.system(size: 14, weight: .bold))
                        Text("导航")
                            .font(.system(size: 14, weight: .heavy))
                    }
                    .foregroundColor(.black)
                    .padding(.horizontal, 17)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Theme.cyan))
                    .shadow(color: Theme.cyan.opacity(0.5), radius: 10, y: 3)
                }
                .buttonStyle(.plain)

                MapZoomControls(compact: true)
            }
            .padding(.trailing, 6)
            .padding(.bottom, 104)
        }
        .onAppear {
            cruise.configureIfNeeded()
            if !cruise.active { cruise.start() }
            cruise.currentSpeedKmh = loc.speedKmh
        }
        .onChange(of: loc.speedKmh) { newValue in
            cruise.currentSpeedKmh = newValue
        }
        .fullScreenCover(isPresented: $showNavi) {
            NaviPageView()
                .environmentObject(loc)
                .environmentObject(settings)
        }
    }

    /// 超速警告：贴在地图顶部，限速圈下方
    private var overSpeedBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 15, weight: .bold))
            Text("超速 \(Int(loc.speedKmh)) · 限速 \(cruise.speedLimit ?? 0)")
                .font(.system(size: 15, weight: .heavy))
                .monospacedDigit()
        }
        .foregroundColor(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Capsule().fill(Theme.red.opacity(0.92)))
        .shadow(color: .black.opacity(0.4), radius: 6, y: 2)
        .padding(.top, 8)
        .transition(.opacity)
    }

    /// 巡航里程 / 时长：常驻在电子眼提示上方，让巡航数据一直可见
    private var cruiseStats: some View {
        HStack(spacing: 14) {
            Label(String(format: "%.1f km", cruise.cruiseKm), systemImage: "road.lanes")
            Label("\(cruise.cruiseMinutes) 分钟", systemImage: "clock")
            if let limit = cruise.speedLimit {
                Label("限速 \(limit)", systemImage: "speedometer")
            }
            if !cruise.currentRoad.isEmpty {
                Label(cruise.currentRoad, systemImage: "location.north.line")
                    .lineLimit(1)
            } else if !road.roadName.isEmpty {
                Label(road.roadName, systemImage: "location.north.line")
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 11.5, weight: .semibold))
        .foregroundColor(.white.opacity(0.82))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.black.opacity(0.42)))
        .padding(.bottom, 4)
        .opacity(cruise.active ? 1 : 0)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(settings.speedText(loc.speedKmh))
                    .font(.system(size: 30, weight: .heavy))
                    .monospacedDigit()
                    .foregroundColor(.white)
                Text(settings.unit.short)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.cyan)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.black.opacity(0.45)))

            if let limit = cruise.speedLimit {
                ZStack {
                    Circle().fill(Color.white)
                    Circle().stroke(Theme.red, lineWidth: 4)
                    Text("\(limit)")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundColor(.black)
                }
                .frame(width: 46, height: 46)
            }

            Spacer(minLength: 0)

            Button { showNavi = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "location.north.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text("导航")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundColor(.black)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background(Capsule().fill(Theme.cyan))
            }
            .buttonStyle(.plain)

            Button { cruise.toggle() } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(cruise.active ? Theme.green : Color.white.opacity(0.45))
                        .frame(width: 7, height: 7)
                    Text(cruise.active ? "巡航中" : cruise.statusText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(cruise.active ? Theme.green : .white.opacity(0.85))
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.black.opacity(0.45)))
            }
            .buttonStyle(.plain)
        }
    }

    /// 高德采集到的车道建议（巡航模式多数版本不回调，有值时才出现）
    private func laneHint(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.turn.up.forward")
                .font(.system(size: 11, weight: .bold))
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundColor(Theme.cyan)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.55)))
        .padding(.bottom, 4)
    }

    private var bottomBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            if let cam = cruise.camera {
                HStack(spacing: 12) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(Theme.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("前方 \(distanceText(cam.distance))")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.75))
                        Text(cam.title)
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundColor(.white)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.62)))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.orange.opacity(0.45), lineWidth: 1))
            } else if let congestion = cruise.congestionText {
                HStack(spacing: 9) {
                    Image(systemName: "car.fill").foregroundColor(Theme.blue)
                    Text(congestion)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.62)))
            } else if !cruise.active, !cruise.lastError.isEmpty {
                HStack(spacing: 9) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(Theme.orange)
                    Text(cruise.lastError)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.62)))
            }

            Spacer(minLength: 0)
        }
    }

    private func distanceText(_ meters: Int) -> String {
        meters < 1000 ? "\(meters) 米" : String(format: "%.1f 公里", Double(meters) / 1000.0)
    }
}
