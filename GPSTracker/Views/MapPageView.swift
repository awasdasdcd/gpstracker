import SwiftUI

struct MapPageView: View {

    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var cruise: CruiseService

    @State private var recenterTick = 0

    var body: some View {
        ZStack {
            MapRepresentable(recenterTick: recenterTick)
                .ignoresSafeArea(edges: .top)

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
                bottomBar
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 8)
        }
        .onAppear {
            cruise.configureIfNeeded()
            if !cruise.active { cruise.start() }
        }
    }

    // MARK: - 顶部

    private var topBar: some View {
        HStack(alignment: .top, spacing: 10) {
            // 速度
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(settings.speedText(loc.speedKmh))
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Theme.text)
                Text(settings.unit.short)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.cyan)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(Theme.bgDeep.opacity(0.78))
            )
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))

            Spacer(minLength: 0)

            // 限速牌
            if let limit = cruise.speedLimit {
                ZStack {
                    Circle().fill(Color.white)
                    Circle().stroke(Theme.red, lineWidth: 5)
                    Text("\(limit)")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundColor(.black)
                }
                .frame(width: 52, height: 52)
                .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
            }

            // 巡航状态
            Button {
                cruise.toggle()
            } label: {
                HStack(spacing: 7) {
                    Circle()
                        .fill(cruise.active ? Theme.green : Theme.textFaint)
                        .frame(width: 7, height: 7)
                    Text(cruise.active ? "巡航中" : cruise.statusText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(cruise.active ? Theme.green : Theme.textDim)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(Theme.bgDeep.opacity(0.78)))
                .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 底部

    private var bottomBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            if let cam = cruise.camera {
                HStack(spacing: 12) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Theme.orange)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("前方 \(distanceText(cam.distance))")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.textDim)
                        Text(cam.title)
                            .font(.system(size: 19, weight: .heavy, design: .rounded))
                            .foregroundColor(Theme.text)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.bgDeep.opacity(0.86))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.orange.opacity(0.45), lineWidth: 1)
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let congestion = cruise.congestionText {
                HStack(spacing: 10) {
                    Image(systemName: "car.fill")
                        .foregroundColor(Theme.blue)
                    Text(congestion)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.bgDeep.opacity(0.86)))
            } else if !cruise.active, !cruise.lastError.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(Theme.orange)
                    Text(cruise.lastError)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.textDim)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.bgDeep.opacity(0.86)))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.orange.opacity(0.35), lineWidth: 1))
            }

            Spacer(minLength: 0)

            // 回到车位
            Button {
                recenterTick += 1
            } label: {
                Image(systemName: "location.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Theme.cyan)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.bgDeep.opacity(0.85)))
                    .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .animation(.easeOut(duration: 0.2), value: cruise.camera?.distance)
    }

    private func distanceText(_ meters: Int) -> String {
        if meters < 1000 { return "\(meters) 米" }
        return String(format: "%.1f 公里", Double(meters) / 1000.0)
    }
}
