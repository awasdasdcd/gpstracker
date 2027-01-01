import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {

    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var cruise: CruiseService
    @EnvironmentObject var weather: WeatherService
    @ObservedObject var music = NowPlayingService.shared
    @ObservedObject var road = RoadService.shared
    @ObservedObject var wallpaper = WallpaperManager.shared
    // 【v2.11.8】订阅皮肤管理器，导入/删除皮肤后"已导入"分区即时刷新
    @ObservedObject var skinMgr = CustomSkinManager.shared
    // 【v2.18.43】六时段天空主题（手动预览选中态）
    @ObservedObject var sky = SkyThemeService.shared
    @State var logText: String = ""
    @State var showWallpaperPicker = false
    @State var pickedWallpaper: UIImage? = nil
    // 【v2.15.0】定位点图标：玩家上传自定义贴图
    @ObservedObject var puck = PuckIconManager.shared
    // 【v2.18.22】超速提醒配置
    @ObservedObject var overSpeed = OverSpeedAlertService.shared
    @State var showPuckPicker = false
    @State var pickedPuck: UIImage? = nil
    @State var puckMessage: String = ""
    // 【v2.18.25】速度校准向导
    @State var showCalGuide = false
    @State var calGuideCarSpeed: String = ""
    @State var calGuideCapturedGPS: Double = 0
    @State var calGuideMessage: String = ""
    // 网址换肤
    @State var skinURLText: String = ""
    @State var skinLoading = false
    @State var skinMessage: String = ""
    @State var skinVersion: Int = 0  // 选皮肤后强制刷新选中态
    /// 【v2.18.59】「皮肤与主题」折叠抽屉：默认收起，减少设置页杂乱
    @State var skinFoldExpanded = false
    /// 【v2.18.60】「高级与诊断」折叠抽屉：高德数据采集 + 诊断日志收起，减少界面杂乱
    @State var advancedFoldExpanded = false
    /// 【v2.18.61】iOS 15 避开 withAnimation/transition，规避底层 swift_dynamicCast 崩溃

    var foldTransition: AnyTransition {
        if #available(iOS 16, *) { return .opacity.combined(with: .move(edge: .top)) }
        return .identity
    }
    /// 【v2.18.61】分享诊断日志
    @State var showLogShare = false
    @State var showSkinFileImporter = false  // v2.1.9：从文件导入换肤源码
    // 【v2.2.9】链接生成皮肤选项
    @State var generatingOptions = false
    // v2.1.5：长按删除皮肤
    @State var deleteTarget: SkinPreset? = nil
    @State var showDeleteConfirm = false
    // 【v2.11.8】长按删除"已导入"皮肤
    @State var deleteImportedTarget: CustomSkinManager.ImportedSkin? = nil
    @State var showDeleteImportedConfirm = false
    // 【v2.18.71】已导入皮肤备份 / 恢复
    @State var skinBackupURL: URL? = nil
    @State var showSkinBackupPicker = false
    @State var skinBackupAlert: String = ""
    @State var showSkinBackupAlert = false


    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                settingsDisplay
                settingsStyleMap
                settingsCruise
                settingsSystem
                advancedFoldSection
                settingsFooter
            }
            .padding(18)
            .padding(.bottom, 74)
            .frame(maxWidth: 620)
        }
        .background(Color.black.opacity(0.55).ignoresSafeArea())
        // v2.1.5：长按删除皮肤确认弹窗
        .alert("删除皮肤「\(deleteTarget?.name ?? "")」？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) {
                if let p = deleteTarget {
                    settings.deletedSkinKeys.append(p.key)
                    // 如果正在用这套皮肤，清除
                    if CustomSkinManager.shared.sourceURL == "内置·\(p.key)" {
                        CustomSkinManager.shared.clear()
                    }
                }
                deleteTarget = nil
            }
            Button("取消", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("删除后将从皮肤库隐藏，可随时恢复。")
        }
        // 【v2.11.8】删除"已导入"皮肤确认弹窗（仅从库移除，重新把 zip 放进文件夹仍可再导入）
        .alert("移除已导入皮肤「\(deleteImportedTarget?.name ?? "")」？", isPresented: $showDeleteImportedConfirm) {
            Button("移除", role: .destructive) {
                if let e = deleteImportedTarget {
                    CustomSkinManager.shared.deleteImported(e)
                }
                deleteImportedTarget = nil
            }
            Button("取消", role: .cancel) { deleteImportedTarget = nil }
        } message: {
            Text("只从皮肤库移除，不影响当前正在使用的皮肤；把 zip 重新放进「皮肤包」文件夹可再次导入。")
        }
        // 【v2.11.2】相册选壁纸：选完立即落盘 + 清缓存，即时生效
        .sheet(isPresented: $showWallpaperPicker) {
            WallpaperPicker(pickedImage: $pickedWallpaper) { img in
                wallpaper.save(img)
                SkinWallpaper.clearCache()
                skinMessage = "相册壁纸已设置，立即生效"
                skinVersion += 1
            }
        }
        // 【v2.15.0】定位点图标：玩家上传图片后立即落盘生效
        .sheet(isPresented: $showPuckPicker) {
            PuckImagePicker(pickedImage: $pickedPuck) { img in
                puck.save(img)
                puckMessage = "定位点贴图已设置，立即生效"
            }
        }
        // 【v2.18.25】速度校准向导：对照车机一键算倍率
        .sheet(isPresented: $showCalGuide) {
            calGuideSheet
        }
        // 【v2.18.61】分享诊断日志
        .sheet(isPresented: $showLogShare) {
            LogShareSheet(items: [Diagnostics.shared.text()])
        }
    }

    /// 【v2.18.25】校准向导：匀速时记录 GPS 速度 → 对照车机实际值 → 自动算倍率

    @ViewBuilder
    var settingsFooter: some View {
                Text("仪表盘 + 高德地图 + 高德智能巡航，无导航、无广告。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textFaint)
                    .padding(.top, 4)
    }

    /// 皮肤缩略图（v2.1.0）：优先显示真实壁纸，无壁纸则用 wash 渐变色块
    @ViewBuilder

    func label(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Theme.cyan)
                .frame(width: 20)
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Theme.text)
        }
    }


    func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Theme.textFaint)
                .padding(.leading, 4)
            VStack(spacing: 12) {
                content()
            }
            .padding(14)
            .panel(radius: 16)
        }
    }

    func subGroup<Content: View>(_ icon: String, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.cyan)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.text)
            }
            VStack(spacing: 12) {
                content()
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.035)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.06), lineWidth: 0.8))
        }
    }

    /// 【v2.18.43】六时段天空主题选择器：自动 + 六个时段缩略图
}


/// 【v2.18.61】诊断日志系统分享面板
struct LogShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        vc.popoverPresentationController?.sourceView = UIView()
        return vc
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
