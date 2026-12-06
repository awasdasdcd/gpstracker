import SwiftUI

@main
struct GPSTrackerApp: App {

    @StateObject private var settings = AppSettings.shared
    @StateObject private var location = LocationService.shared
    @StateObject private var stats = MotionStats.shared
    @StateObject private var cruise = CruiseService.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(location)
                .environmentObject(stats)
                .environmentObject(cruise)
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
        }
    }
}
