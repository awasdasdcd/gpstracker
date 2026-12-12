import SwiftUI

@main
struct GPSTrackerApp: App {

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var settings = AppSettings.shared
    @StateObject private var location = LocationService.shared
    @StateObject private var stats = MotionStats.shared
    @StateObject private var cruise = CruiseService.shared
    @StateObject private var weather = WeatherService.shared

    init() {
        // 第一行就装面包屑 + 崩溃自检，后面任何崩溃都能定位
        Diagnostics.shared.write("app: init")
        // 【v2.18.2】注册皮肤包自带的装饰字体（进程重启后 CoreText 注册失效，必须重来）
        let n = SkinFontManager.registerAllFonts()
        Diagnostics.shared.write("app: fonts registered \(n)")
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
                // 【v2.11.1】文件 App 长按 zip → 共享 → 用本 App 打开，直接注入皮肤包
                .onOpenURL { url in
                    CustomSkinManager.shared.importExternalFile(url)
                }
                // 【v2.11.3】每次回到前台扫描文档目录，自动注入丢进来的 zip 皮肤包
                .onChange(of: scenePhase) { phase in
                    if phase == .active {
                        CustomSkinManager.shared.scanInboxForSkinPacks()
                        // 【v2.18.2】回前台补注册字体（长时后台可能被系统回收注册）
                        _ = SkinFontManager.registerAllFonts()
                    }
                }
        }
    }
}
