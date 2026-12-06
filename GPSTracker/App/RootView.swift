import SwiftUI

enum MainTab: Int, CaseIterable, Identifiable {
    case compass, map, speedometer, settings
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .compass: return "指南针"
        case .map: return "地图"
        case .speedometer: return "车速表"
        case .settings: return "设置"
        }
    }

    var icon: String {
        switch self {
        case .compass: return "location.north.fill"
        case .map: return "map.fill"
        case .speedometer: return "speedometer"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {

    @EnvironmentObject var location: LocationService
    @EnvironmentObject var cruise: CruiseService
    @State private var tab: MainTab = .speedometer

    private let barHeight: CGFloat = 72

    var body: some View {
        ZStack {
            MapSurface(bottomInset: barHeight)
                .ignoresSafeArea()

            content
                .ignoresSafeArea()
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 0) {
                Spacer(minLength: 0)
                tabBar
            }

            if location.denied { permissionBanner }
        }
        .background(Color.black.ignoresSafeArea())
        .onAppear {
            location.start()
            cruise.configureIfNeeded()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .compass:     CompassView()
        case .map:         MapPageView()
        case .speedometer: SpeedometerView()
        case .settings:    SettingsView()
        }
    }

    private var tabBar: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0), .black.opacity(0.55), .black],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 10)

            HStack(spacing: 0) {
                ForEach(MainTab.allCases) { item in
                    Button {
                        tab = item
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: item.icon)
                                .font(.system(size: 16, weight: .semibold))
                            Text(item.title)
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundColor(tab == item ? Theme.tabActive : Theme.tabIdle)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: 40)
            .padding(.horizontal, 6)
        }
        .background(Color.black)
    }

    private var permissionBanner: some View {
        VStack {
            HStack(spacing: 10) {
                Image(systemName: "location.slash.fill")
                Text("定位权限被拒绝，请到 设置 → 隐私 → 定位服务 中允许本 App")
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Theme.red.opacity(0.9)))
            .padding(.top, 12)
            Spacer()
        }
    }
}
