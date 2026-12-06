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
        case .speedometer: return "gauge"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {

    @EnvironmentObject var location: LocationService
    @State private var tab: MainTab = .speedometer

    var body: some View {
        ZStack {
            Theme.bgDeep.ignoresSafeArea()

            VStack(spacing: 0) {
                ZStack {
                    switch tab {
                    case .compass:     CompassView()
                    case .map:         MapPageView()
                    case .speedometer: SpeedometerView()
                    case .settings:    SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                tabBar
            }

            if location.denied {
                permissionBanner
            }
        }
        .onAppear {
            location.start()
        }
    }

    private var tabBar: some View {
        HStack(spacing: 8) {
            ForEach(MainTab.allCases) { item in
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { tab = item }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: item.icon)
                            .font(.system(size: 16, weight: .semibold))
                        Text(item.title)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(tab == item ? Theme.bgDeep : Theme.textDim)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(
                        Capsule().fill(tab == item ? Theme.cyan : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(
            Theme.bg.opacity(0.95)
                .overlay(Rectangle().fill(Theme.stroke).frame(height: 1), alignment: .top)
        )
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
