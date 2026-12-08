import SwiftUI

@main
struct GPSTrackerApp: App {

    @StateObject private var settings = AppSettings.shared
    @StateObject private var location = LocationService.shared
    @StateObject private var stats = MotionStats.shared
    @StateObject private var cruise = CruiseService.shared
    @StateObject private var weather = WeatherService.shared

    init() {
        // 第一行就装面包屑 + 崩溃自检，后面任何崩溃都能定位
        Diagnostics.shared.write("app: init")
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(location)
                .environmentObject(stats)
                .environmentObject(cruise)
                .environmentObject(weather)
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
        }
    }
}
