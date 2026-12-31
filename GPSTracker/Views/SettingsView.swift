import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {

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
    /// 【v2.18.61】iOS 15 避开 withAnimation/transition，规避底层 swift_dynamicCast 崩溃
    var foldTransition: AnyTransition {
        if #available(iOS 16, *) { return .opacity.combined(with: .move(edge: .top)) }
        return .identity
    }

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
