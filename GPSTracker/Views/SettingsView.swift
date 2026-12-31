import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {

    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var cruise: CruiseService
    @EnvironmentObject var weather: WeatherService
    @ObservedObject private var music = NowPlayingService.shared
    @ObservedObject private var road = RoadService.shared
    @ObservedObject private var wallpaper = WallpaperManager.shared
    // 【v2.11.8】订阅皮肤管理器，导入/删除皮肤后"已导入"分区即时刷新
    @ObservedObject private var skinMgr = CustomSkinManager.shared
    // 【v2.18.43】六时段天空主题（手动预览选中态）
    @ObservedObject private var sky = SkyThemeService.shared
    @State private var logText: String = ""
    @State private var showWallpaperPicker = false
    @State private var pickedWallpaper: UIImage? = nil
    // 【v2.15.0】定位点图标：玩家上传自定义贴图
    @ObservedObject private var puck = PuckIconManager.shared
    // 【v2.18.22】超速提醒配置
    @ObservedObject private var overSpeed = OverSpeedAlertService.shared
    @State private var showPuckPicker = false
    @State private var pickedPuck: UIImage? = nil
    @State private var puckMessage: String = ""
    // 【v2.18.25】速度校准向导
    @State private var showCalGuide = false
    @State private var calGuideCarSpeed: String = ""
    @State private var calGuideCapturedGPS: Double = 0
    @State private var calGuideMessage: String = ""
    // 网址换肤
    @State private var skinURLText: String = ""
    @State private var skinLoading = false
    @State private var skinMessage: String = ""
    @State private var skinVersion: Int = 0  // 选皮肤后强制刷新选中态
    /// 【v2.18.59】「皮肤与主题」折叠抽屉：默认收起，减少设置页杂乱
    @State private var skinFoldExpanded = false
    /// 【v2.18.60】「高级与诊断」折叠抽屉：高德数据采集 + 诊断日志收起，减少界面杂乱
    @State private var advancedFoldExpanded = false
    /// 【v2.18.61】iOS 15 避开 withAnimation/transition，规避底层 swift_dynamicCast 崩溃
    private var foldTransition: AnyTransition {
        if #available(iOS 16, *) { return .opacity.combined(with: .move(edge: .top)) }
        return .identity
    }
    /// 【v2.18.61】分享诊断日志
    @State private var showLogShare = false
    @State private var showSkinFileImporter = false  // v2.1.9：从文件导入换肤源码
    // 【v2.2.9】链接生成皮肤选项
    @State private var generatingOptions = false
    // v2.1.5：长按删除皮肤
    @State private var deleteTarget: SkinPreset? = nil
    @State private var showDeleteConfirm = false
    // 【v2.11.8】长按删除"已导入"皮肤
    @State private var deleteImportedTarget: CustomSkinManager.ImportedSkin? = nil
    @State private var showDeleteImportedConfirm = false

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
    private var calGuideSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "wand.and.stars").foregroundColor(Theme.cyan)
                Text("速度校准向导").font(.system(size: 17, weight: .bold))
                Spacer()
                Button("关闭") { showCalGuide = false }.foregroundColor(Theme.cyan)
            }
            Text("在平直路上保持匀速，按下面步骤操作，App 会自动算好倍率。")
                .font(.system(size: 12)).foregroundColor(Theme.textDim)

            // 实时 GPS 速度（校准前）
            VStack(alignment: .leading, spacing: 4) {
                Text("当前 GPS 速度（校准前）")
                    .font(.system(size: 11)).foregroundColor(Theme.textDim)
                HStack {
                    Text(String(format: "%.1f km/h", loc.uncalibratedSpeedKmh))
                        .font(.system(size: 26, weight: .bold, design: .monospaced))
                        .foregroundColor(loc.signalLevel == .good ? Theme.cyan : Theme.orange)
                    Spacer()
                    Button {
                        calGuideCapturedGPS = loc.uncalibratedSpeedKmh
                        calGuideMessage = calGuideCapturedGPS >= 20
                            ? "已记录 \(String(format: "%.1f", calGuideCapturedGPS)) km/h，请填车机速度"
                            : "速度偏低或信号弱，请在匀速 40km/h 以上时再记录"
                    } label: {
                        Text("记录当前速度")
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(Theme.cyan.opacity(0.18)))
                    }
                    .buttonStyle(.plain)
                }
                Text("信号：\(loc.signalLevel.label)")
                    .font(.system(size: 10)).foregroundColor(Theme.textFaint)
            }
            .padding(12).background(RoundedRectangle(cornerRadius: 12).fill(Theme.cardBg))

            // 车机速度输入
            HStack {
                Text("车机显示").font(.system(size: 12)).foregroundColor(Theme.textDim)
                TextField("例如 95", text: $calGuideCarSpeed)
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                Text("km/h").font(.system(size: 12)).foregroundColor(Theme.textDim)
            }

            if !calGuideMessage.isEmpty {
                Text(calGuideMessage).font(.system(size: 11)).foregroundColor(Theme.textDim)
            }

            // 应用
            Button {
                applyCalibrationGuide()
            } label: {
                HStack {
                    Spacer()
                    Text("计算并应用").font(.system(size: 14, weight: .semibold))
                    Spacer()
                }
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.cyan.opacity(0.85)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .disabled(calGuideCapturedGPS < 20)

            Text("原理：倍率 = 车机速度 ÷ 记录时的 GPS 速度。校准后表盘/超速提醒/行程统计同步生效；可再用下方滑杆微调。")
                .font(.system(size: 10)).foregroundColor(Theme.textFaint)

            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Theme.bg)
    }

    /// 执行向导计算：倍率 = 车机 / GPS，限制在 0.90~1.10
    private func applyCalibrationGuide() {
        guard let car = Double(calGuideCarSpeed), car > 0, calGuideCapturedGPS >= 20 else {
            calGuideMessage = "请先记录 GPS 速度并填写有效的车机速度"
            return
        }
        var factor = car / calGuideCapturedGPS
        factor = min(1.10, max(0.90, factor))
        settings.speedCalCurveEnabled = false   // 向导用线性倍率，关掉分段避免冲突
        settings.speedCalFactor = factor
        settings.speedCalOffset = 0
        settings.speedCalEnabled = true
        calGuideMessage = String(format: "已应用倍率 %+.1f%%（%.1f→%.1f）。如仍有偏差可用滑杆微调。",
                                 (factor - 1) * 100, calGuideCapturedGPS, car)
    }

    @ViewBuilder
    private var settingsFooter: some View {
                Text("仪表盘 + 高德地图 + 高德智能巡航，无导航、无广告。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textFaint)
                    .padding(.top, 4)
    }

    /// 皮肤缩略图（v2.1.0）：优先显示真实壁纸，无壁纸则用 wash 渐变色块
    @ViewBuilder
    private func presetSwatch(_ p: SkinPreset) -> some View {
        let wp = SkinWallpaper.image(named: p.wallpaper)
        ZStack {
            if let img = wp {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .clipped()
            } else {
                LinearGradient(colors: [SafeColor.make(p.washTop, fallback: .black),
                                        SafeColor.make(p.washBottom, fallback: .black)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .overlay(
            Group {
                if p.shape == .squircle {
                    RoundedRectangle(cornerRadius: 8).stroke(SafeColor.make(p.accent, fallback: Theme.cyan), lineWidth: 2)
                } else {
                    Circle().stroke(SafeColor.make(p.accent, fallback: Theme.cyan), lineWidth: 2)
                }
            }
        )
    }

    /// 【v2.2.9】链接皮肤选项单元格：壁纸缩略图 + 名称，点选即套用
    @ViewBuilder
    private func linkedSkinCell(_ opt: CustomSkin.LinkedSkin) -> some View {
        let s = opt.skin
        let selected = CustomSkinManager.shared.sourceURL == "链接·\(opt.key)"
        VStack(spacing: 5) {
            // 遵循 presetSwatch 的 Group 分支模式（iOS15 不用 AnyShape）
            Group {
                if s.skinShape == .squircle {
                    linkedThumb(s)
                        .frame(width: 50, height: 50)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    linkedThumb(s)
                        .frame(width: 50, height: 50)
                        .clipShape(Circle())
                }
            }
            .overlay(
                Group {
                    if selected {
                        if s.skinShape == .squircle {
                            RoundedRectangle(cornerRadius: 11).stroke(Color.white, lineWidth: 2.5)
                        } else {
                            Circle().stroke(Color.white, lineWidth: 2.5)
                        }
                    }
                }
                .frame(width: 54, height: 54)
            )

            Text(opt.name)
                .font(.system(size: 9, weight: selected ? .bold : .medium))
                .foregroundColor(selected ? .white : Theme.textDim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10)
            .fill(selected ? Theme.cyan.opacity(0.16) : Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(selected ? Theme.cyan.opacity(0.6) : Color.clear, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture {
            CustomSkinManager.shared.apply(linked: opt)
            skinVersion += 1
            skinMessage = "已套用「\(opt.name)」，重启应用后完全生效"
        }
    }

    /// 链接皮肤缩略图内容（壁纸或 wash 渐变 + 主题色描边）
    @ViewBuilder
    private func linkedThumb(_ s: CustomSkin) -> some View {
        let wp = SkinWallpaper.image(named: s.wallpaper)
        ZStack {
            if let img = wp {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                LinearGradient(
                    colors: [SafeColor.make(s.wash.first, fallback: .black),
                             SafeColor.make(s.wash.last, fallback: Theme.cyan)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            Group {
                if s.skinShape == .squircle {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(SafeColor.make(s.accent, fallback: Theme.cyan), lineWidth: 2)
                } else {
                    Circle().stroke(SafeColor.make(s.accent, fallback: Theme.cyan), lineWidth: 2)
                }
            }
        }
    }

    /// 【v2.18.61】清理 v2.7.0 已废弃的网页皮肤分区（保留网址换肤导入，见 webSkinImportSection）

    private var skinLibrarySection: some View {
        // 【v2.17.0 精简】官方皮肤库网格（47 套预设）已移除；
        // 保留：已导入皮肤分区 + 表盘大小/精细调节/开窗形状/指针样式等全部 tuneRow。
        return subGroup("square.stack.3d.up.fill", "皮肤包与表盘调节") {
            VStack(alignment: .leading, spacing: 10) {
                let cols = [GridItem(.adaptive(minimum: 96), spacing: 10)]
                // 【v2.11.8】已导入皮肤分区（zip 丢进"皮肤包"文件夹后自动注册到这里）
                let imported = CustomSkinManager.shared.importedSkins
                if !imported.isEmpty {
                    Divider().background(Theme.stroke)
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.down.on.square.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.cyan)
                        Text("已导入皮肤 · \(imported.count) 套 · 点选切换，长按移除")
                            .font(.system(size: 11))
                            .foregroundColor(Theme.textDim)
                    }
                    LazyVGrid(columns: cols, spacing: 10) {
                        ForEach(imported.sorted { $0.importedAt > $1.importedAt }) { entry in
                            let selected = CustomSkinManager.shared.sourceURL == entry.source
                            let importedSkin = entry.skin
                            VStack(spacing: 5) {
                                ZStack {
                                    Circle()
                                        .fill(LinearGradient(
                                            colors: [CustomSkin.color(importedSkin.accent, fallback: Theme.cyan),
                                                     CustomSkin.color(importedSkin.wash.first, fallback: .black)],
                                            startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 54, height: 54)
                                    if selected {
                                        Circle().stroke(Color.white, lineWidth: 2.5).frame(width: 58, height: 58)
                                    }
                                }
                                Text(entry.name)
                                    .font(.system(size: 9.5, weight: selected ? .bold : .medium))
                                    .foregroundColor(selected ? .white : Theme.textDim)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                Text("已导入")
                                    .font(.system(size: 8))
                                    .foregroundColor(Theme.textFaint)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 10)
                                .fill(selected ? Theme.cyan.opacity(0.16) : Color.white.opacity(0.04)))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .stroke(selected ? Theme.cyan.opacity(0.6) : Color.clear, lineWidth: 1))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                CustomSkinManager.shared.applyImported(entry)
                                skinVersion += 1
                                skinMessage = "已套用「\(entry.name)」"
                            }
                            .onLongPressGesture(minimumDuration: 0.5) {
                                deleteImportedTarget = entry
                                showDeleteImportedConfirm = true
                            }
                            .id("\(entry.key)-\(skinVersion)")
                        }
                    }
                }

                Divider().background(Theme.stroke)

                // 表盘大小：盘上双指捏合缩放、单指拖动（左右盘可分别拖动定位）
                HStack(spacing: 8) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.cyan)
                    Text("表盘 \(Int(settings.dialScale * 100))% · 捏合缩放 / 左右盘分别拖动")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textDim)
                    Spacer()
                    Button {
                        settings.dialScale = 1.0
                        settings.dialOffsetY = 0
                        settings.dialOffsetX = 0
                        settings.dialRightOffsetY = 0
                        settings.dialRightOffsetX = 0
                    } label: {
                        Text("复位")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Theme.blue))
                    }
                    .buttonStyle(.plain)
                }

                Divider().background(Theme.stroke)

                // v2.1.7：贴盘精细调节（来自换肤台 SLIDER_GROUPS）
                dialFineTuneSection

                Divider().background(Theme.stroke)

                // v2.1.2 / v2.17.2：开窗形状（自绘分段，修复点不动）
                tuneRow(icon: "square.dashed", title: "开窗形状") {
                    SegmentedTune(options: WindowShape.allCases.map { ($0.label, $0) },
                                  selection: Binding(
                                    get: { settings.effectiveWindowShape },
                                    set: { settings.windowShapeOverride = $0 }), width: 200)
                }

                // v2.1.2 / v2.17.2：开窗大小档位（自绘分段，修复点不动）
                tuneRow(icon: "aspectratio", title: "开窗大小") {
                    SegmentedTune(options: MapWindowSize.allCases.map { ($0.label, $0) },
                                  selection: $settings.mapWindowSize, width: 170)
                }

                // v2.1.5：开窗大小微调滑块（0.6~1.4，叠加在档位之上）
                tuneRow(icon: "plus.magnifyingglass", title: "开窗微调") {
                    HStack(spacing: 6) {
                        Slider(value: $settings.windowScale, in: 0.6...1.4, step: 0.05)
                            .frame(width: 140)
                        Text("\(Int(settings.windowScale * 100))%")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(Theme.textDim)
                            .frame(width: 38, alignment: .trailing)
                    }
                }

                // v2.18.39：律动感选项已移除，固定静止（off），由 init 统一写入

                // v2.1.2：沉浸透明（来自换肤台 IMMERSIVE.flush）
                tuneRow(icon: "square.transparent", title: "沉浸透明") {
                    Toggle("", isOn: $settings.immersiveTransparent)
                        .labelsHidden().tint(Theme.cyan)
                }

                // v2.18.39：深色游戏氛围选项已移除，固定关闭，由 init 统一写入
                // 【v2.8.1】强制夜间地图底图：默认关闭→白天浅色地图，红蓝掌机 wash 自动调亮
                tuneRow(icon: "moon.fill", title: "夜间地图") {
                    Toggle("", isOn: $settings.forceNightMap)
                        .labelsHidden().tint(Theme.cyan)
                }
                // v2.1.4：表盘外装饰框（参考图那圈彩色描边+控制点）
                tuneRow(icon: "square.dashed", title: "表盘装饰框") {
                    Toggle("", isOn: $settings.dialFrameEnabled)
                        .labelsHidden().tint(Theme.cyan)
                }

                // 【v2.2.9 / v2.18.62】音乐盘边框样式：无 / 经典描边
                tuneRow(icon: "waveform", title: "音乐边框") {
                    SegmentedTune(options: [
                        ("无", 0), ("经典", 1)
                    ], selection: $settings.musicFrameStyle, width: 200)
                }

                Divider().background(Theme.stroke)

                // v2.1.2 / v2.17.2：指针样式（自绘分段，修复点不动）
                tuneRow(icon: "clock", title: "指针样式") {
                    SegmentedTune(options: NeedleStyle.allCases.map { ($0.label, $0) },
                                  selection: $settings.needleStyle, width: 230)
                }

                // v2.1.2 / v2.17.2：指针特效（自绘分段，修复点不动）
                tuneRow(icon: "bolt", title: "指针光效") {
                    SegmentedTune(options: NeedleFx.allCases.map { ($0.label, $0) },
                                  selection: $settings.needleFx, width: 230)
                }

                // 【v2.11.10 / v2.17.2】盘面透明模块（自绘分段，修复点不动）
                tuneRow(icon: "circle.lefthalf.filled", title: "盘面透明") {
                    SegmentedTune(options: DialTransparency.allCases.map { ($0.label, $0) },
                                  selection: $settings.dialTransparency, width: 230)
                }

                // v2.1.2：边框辉光增强（来自换肤台 BEZEL_STYLES.glow）
                tuneRow(icon: "sparkles", title: "边框辉光") {
                    Toggle("", isOn: $settings.bezelGlowBoost)
                        .labelsHidden().tint(Theme.cyan)
                }
            }
        }
    }

    /// v2.1.7：贴盘精细调节（对应换肤台 SLIDER_GROUPS 的外/内半径滑块）
    private var dialFineTuneSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "circle.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.cyan)
                Text("贴盘精细调节")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.text)
            }
            HStack(spacing: 6) {
                Text("外圈").font(.system(size: 10)).foregroundColor(Theme.textDim).frame(width: 30)
                Slider(value: $settings.dialOuterScale, in: 0.5...1.5, step: 0.05)
                    .tint(Theme.cyan)
                Text(String(format: "%.0f%%", settings.dialOuterScale * 100))
                    .font(.system(size: 10, design: .monospaced)).foregroundColor(Theme.textDim).frame(width: 38)
            }
            HStack(spacing: 6) {
                Text("盘面").font(.system(size: 10)).foregroundColor(Theme.textDim).frame(width: 30)
                Slider(value: $settings.dialFaceScale, in: 0.5...1.5, step: 0.05)
                    .tint(Theme.cyan)
                Text(String(format: "%.0f%%", settings.dialFaceScale * 100))
                    .font(.system(size: 10, design: .monospaced)).foregroundColor(Theme.textDim).frame(width: 38)
            }
            Text("精确调表盘外圈与盘面大小；常规缩放请用上方表盘百分比")
                .font(.system(size: 10)).foregroundColor(Theme.textFaint)
        }
    }

    /// v2.1.2：皮肤微调通用行（图标 + 标题 + 右侧控件）
    @ViewBuilder
    private func tuneRow<C: View>(icon: String, title: String, @ViewBuilder control: () -> C) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.cyan)
                .frame(width: 18)
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(Theme.text)
            Spacer(minLength: 4)
            control()
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var settingsDisplay: some View {
                section("显示") {
                    HStack {
                        label("arrow.left.arrow.right", "速度单位")
                        Spacer()
                        Picker("", selection: $settings.unit) {
                            ForEach(SpeedUnit.allCases) { u in
                                Text(u.short).tag(u)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 150)
                    }

                    Divider().background(Theme.stroke)

                    // v2.18.39：桌面宠物选项已移除，固定关闭，由 init 统一写入

                    Divider().background(Theme.stroke)

                    // 【v2.18.31】苹果车机风主题：一键切换浅色盘 + 车机状态栏 + 氛围光随封面变色
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            label("car.fill", "苹果车机风")
                            Spacer()
                            Toggle("", isOn: $settings.carMachineEnabled)
                                .labelsHidden()
                                .tint(Theme.cyan)
                        }
                        Text("参考坦克车机仪表：浅灰盘面 + 冰蓝氛围环，顶部时间温度、底部里程挡位油量；氛围光自动随音乐封面主色变化。开启后皮肤配色统一切换（纯视觉，不影响测速）")
                            .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                    }

                    Divider().background(Theme.stroke)

                    // 【v2.18.5】速度校准：补偿 GPS 地速与车机轮速的系统性偏差
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            label("speedometer", "速度校准")
                            Spacer()
                            Toggle("", isOn: $settings.speedCalEnabled)
                                .labelsHidden()
                                .tint(Theme.cyan)
                        }
                        // 【v2.18.25】傻瓜式校准向导：对照车机一键算倍率
                        Button {
                            showCalGuide = true
                            calGuideCarSpeed = ""
                            calGuideCapturedGPS = 0
                            calGuideMessage = ""
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "wand.and.stars")
                                Text("校准向导（对照车机一键校准）")
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 11))
                            }
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Theme.cyan)
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                        if settings.speedCalEnabled {
                            // 【v2.18.20 优化③】分段校准开关：修"低速准高速偏"的非线性偏差
                            HStack {
                                Text("分段曲线校准")
                                    .font(.system(size: 11)).foregroundColor(Theme.textDim)
                                Spacer()
                                Toggle("", isOn: $settings.speedCalCurveEnabled)
                                    .labelsHidden()
                                    .tint(Theme.cyan)
                            }
                            if settings.speedCalCurveEnabled {
                                HStack(spacing: 8) {
                                    Text("40 时")
                                        .font(.system(size: 11)).foregroundColor(Theme.textDim)
                                        .frame(width: 38, alignment: .leading)
                                    Slider(value: $settings.speedCalLowReal, in: 30...50, step: 0.5)
                                    Text(String(format: "%.1f", settings.speedCalLowReal))
                                        .font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.cyan)
                                        .frame(width: 34, alignment: .trailing)
                                }
                                HStack(spacing: 8) {
                                    Text("100 时")
                                        .font(.system(size: 11)).foregroundColor(Theme.textDim)
                                        .frame(width: 38, alignment: .leading)
                                    Slider(value: $settings.speedCalHighReal, in: 80...120, step: 0.5)
                                    Text(String(format: "%.1f", settings.speedCalHighReal))
                                        .font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.cyan)
                                        .frame(width: 34, alignment: .trailing)
                                }
                                Text("例：表盘 40 时车机 38、表盘 100 时车机 94 → 设 40 时=38、100 时=94，中间自动插值")
                                    .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                            } else {
                                HStack(spacing: 8) {
                                    Text("倍率")
                                        .font(.system(size: 11)).foregroundColor(Theme.textDim)
                                    Slider(value: $settings.speedCalFactor, in: 0.90...1.10, step: 0.01)
                                    Text(String(format: "%+.0f%%", (settings.speedCalFactor - 1) * 100))
                                        .font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.cyan)
                                        .frame(width: 44, alignment: .trailing)
                                }
                                HStack(spacing: 8) {
                                    Text("偏移")
                                        .font(.system(size: 11)).foregroundColor(Theme.textDim)
                                    Slider(value: $settings.speedCalOffset, in: -10...10, step: 1)
                                    Text(String(format: "%+.0f", settings.speedCalOffset))
                                        .font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.cyan)
                                        .frame(width: 44, alignment: .trailing)
                                }
                                Text("例：表盘 100、车机 95，设倍率 −5% 或偏移 −5 即可对齐；表盘/超速提醒/行程统计同步生效")
                                    .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                            }
                        }
                    }

                    Divider().background(Theme.stroke)

                    HStack {
                        label("sun.max.fill", "屏幕常亮")
                        Spacer()
                        Toggle("", isOn: $settings.keepAwake)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }

                    Divider().background(Theme.stroke)

                    // v2.1.6：诗词开屏画面
                    HStack {
                        label("text.book.closed.fill", "开屏画面")
                        Spacer()
                        Toggle("", isOn: $settings.splashEnabled)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }
                    Text("每次打开 App 展示诗词开屏，3 秒后进入或点击跳过，可朗读")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                }

                // 【v2.17.0 精简】移除「仪表盘皮肤」配色卡（象牙白/科技风/极光/动漫风）——
                // 配色统一跟随当前皮肤，不再单独选；保留表盘形态与导航开关。
                section("仪表盘设置") {
                    // 表盘形态：同一配色可切换刻度盘 / 雷达 / 数字屏 / 光环
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "square.on.circle")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(Theme.cyan)
                            Text("表盘形态")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(Theme.textDim)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(DialStyle.allCases) { s in
                                    styleCard(s)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .frame(height: 68)
                    }

                    Divider().background(Theme.stroke)

                    // v2.1.7：表盘内嵌导航引导
                    HStack {
                        label("navigation.circle", "盘内导航引导")
                        Spacer()
                        Toggle("", isOn: $settings.naviInDialEnabled)
                            .labelsHidden().tint(Theme.cyan)
                    }
                    Text("导航时在车速盘上方显示转向箭头与距离")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)

                    // 【v2.11.11】导航全屏专注：地图铺满 + 双盘缩小到两下角悬浮
                    HStack {
                        label("map.fill", "导航全屏专注")
                        Spacer()
                        Toggle("", isOn: $settings.naviFullscreenFocus)
                            .labelsHidden().tint(Theme.cyan)
                    }
                    Text("开启后导航时地图铺满全屏，车速盘/音乐盘缩到左下/右下角；结束自动恢复")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)

                    // 【v2.18.63】导航态融合收敛：隐藏自建天空/装饰/特效层，让高德导航专注呈现
                    HStack {
                        label("arrow.triangle.turn.up.right.diamond.fill", "导航融合收敛")
                        Spacer()
                        Toggle("", isOn: $settings.navConvergeEnabled)
                            .labelsHidden().tint(Theme.cyan)
                    }
                    Text("导航时自动收敛自建装饰/天空/特效，只留车速、限速、车道与里程；退出自动恢复")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)

                    // 【v2.12.1】导航界面布局 C（可回退）
                    HStack {
                        label("rectangle.split.3x1", "导航布局C·避让开窗")
                        Spacer()
                        Toggle("", isOn: $settings.naviLayoutC)
                            .labelsHidden().tint(Theme.cyan)
                    }
                    Text("转向卡/车道条收拢顶部、ETA 条居中底部，避开悬浮双盘；关闭回到旧全宽条")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)

                    // v2.1.7：车速表随手机方向旋转
                    HStack {
                        label("rotate.3d", "车速表随方向转")
                        Spacer()
                        Toggle("", isOn: $settings.dialRotateWithHeading)
                            .labelsHidden().tint(Theme.cyan)
                    }
                    Text("表盘随手机朝向旋转（数字也转动）")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                }

                // 【v2.7.0】网页皮肤已取消：横竖屏统一使用原生表盘（真实地图 + 双盘 + 图标）
                // 保留"网址换肤"导入：粘贴 ?skin= 链接即可把红蓝掌机等套系套到原生表盘。

                // 【v2.18.59】皮肤相关全部收进默认折叠的「皮肤与主题」抽屉
                skinFoldSection

                // 音乐盘风格：原生封面 / 黑胶唱片 / 全息声波
    }

    /// 【v2.18.59】「皮肤与主题」折叠抽屉
    /// 【v2.18.60】入口改为独立高亮卡片（图标 + 标题 + 摘要 + 展开胶囊），默认收起也一眼可见
    private var skinFoldSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                // 【v2.18.61】iOS 15 上直接切换，不做动画，规避视图树重算崩溃
                if #available(iOS 16, *) {
                    withAnimation(.easeInOut(duration: 0.22)) { skinFoldExpanded.toggle() }
                } else {
                    skinFoldExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "paintpalette.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.cyan)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Theme.cyan.opacity(0.14)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("皮肤与主题")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Theme.text)
                        Text(skinFoldSummary)
                            .font(.system(size: 10))
                            .foregroundColor(Theme.textDim)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        Text(skinFoldExpanded ? "收起" : "展开")
                            .font(.system(size: 11, weight: .semibold))
                        Image(systemName: skinFoldExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundColor(Theme.cyan)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.cyan.opacity(0.14)))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.055)))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.cyan.opacity(0.26), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)

            if skinFoldExpanded {
                VStack(alignment: .leading, spacing: 12) {
                    focusDriveCard
                    Divider().background(Theme.stroke)
                    driveAssistCard
                    Divider().background(Theme.stroke)
                    cuteSkinBlock
                    Divider().background(Theme.stroke)
                    skyThemeBlock
                    Divider().background(Theme.stroke)
                    skinLibrarySection
                    Divider().background(Theme.stroke)
                    webSkinImportSection
                }
                .padding(14)
                .panel(radius: 16)
                .transition(foldTransition)
            }
        }
    }

    /// 【v2.18.63】信息优先驾驶布局一键卡片（放在皮肤抽屉顶部，方便开车前快速切）
    private var focusDriveCard: some View {
        Button {
            settings.focusDriveEnabled.toggle()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "speedometer")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(SafeColor.make("#3ee0c8", fallback: Theme.cyan))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(SafeColor.make("#3ee0c8", fallback: Theme.cyan).opacity(0.14)))
                VStack(alignment: .leading, spacing: 3) {
                    Text("信息优先 · 驾驶专用")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Text("全屏地图 · 大字车速 · 限速环 · 收敛装饰特效")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                Text(settings.focusDriveEnabled ? "已启用" : "启用")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(settings.focusDriveEnabled ? Color.white : Theme.cyan)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(
                        settings.focusDriveEnabled
                            ? SafeColor.make("#3ee0c8", fallback: Theme.cyan)
                            : Theme.cyan.opacity(0.14)))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.055)))
            .overlay(RoundedRectangle(cornerRadius: 14)
                .stroke(SafeColor.make("#3ee0c8", fallback: Theme.cyan).opacity(settings.focusDriveEnabled ? 0.6 : 0.24),
                        lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    /// 【v2.18.65 / v2.18.68】特效总静默 + 挡风玻璃 HUD + 速度自适应信息密度
    private var driveAssistCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                label("sparkles.rectangle.stack", "特效总静默（旧机省电）")
                Spacer()
                Toggle("", isOn: $settings.effectsMuted)
                    .labelsHidden().tint(Theme.cyan)
            }
            Text("一键关闭四季粒子、动态光效、装饰律动与天气特效，只留车速、限速环与地图；开启「流畅模式」时装饰动画自动降到 12fps、粒子减半，高速只收敛特效而不再让底衬突然消失")
                .font(.system(size: 10)).foregroundColor(Theme.textFaint)

            Divider().background(Theme.stroke)

            HStack {
                label("arrow.left.and.right", "挡风玻璃 HUD（镜像大字）")
                Spacer()
                Toggle("", isOn: $settings.hudMirrorEnabled)
                    .labelsHidden().tint(Theme.cyan)
            }
            Text("纯黑底 + 单个大字，放仪表台经前挡玻璃反射读数；进入自动常亮并拉满亮度，退出恢复原值。车速表页右上角「HUD」一键进入，HUD 顶部可直接切镜像/配色/字号")
                .font(.system(size: 10)).foregroundColor(Theme.textFaint)

            if settings.hudMirrorEnabled {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        label("arrow.left.and.right", "镜像大字（反射式）")
                        Spacer()
                        Toggle("", isOn: $settings.hudMirrorText)
                            .labelsHidden().tint(Theme.cyan)
                    }
                    Text("手机平放仪表台靠前挡反射时开；支架竖立直视时关，避免字反了")
                        .font(.system(size: 9.5)).foregroundColor(Theme.textFaint)

                    HStack(spacing: 6) {
                        Text("大字配色").font(.system(size: 11)).foregroundColor(Theme.textDim)
                        Spacer()
                        ForEach(["纯白", "琥珀", "冷绿"], id: \.self) { c in
                            let idx = ["纯白", "琥珀", "冷绿"].firstIndex(of: c) ?? 0
                            let selected = settings.hudColorMode == idx
                            Button {
                                settings.hudColorMode = idx
                            } label: {
                                Text(c)
                                    .font(.system(size: 10, weight: selected ? .bold : .medium))
                                    .foregroundColor(selected ? .black : Theme.text)
                                    .padding(.horizontal, 9).padding(.vertical, 5)
                                    .background(RoundedRectangle(cornerRadius: 7)
                                        .fill(selected ? Theme.cyan : Color.white.opacity(0.07)))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 6) {
                        Text("字号").font(.system(size: 11)).foregroundColor(Theme.textDim)
                        Spacer()
                        ForEach(["标准", "大", "特大"], id: \.self) { c in
                            let idx = ["标准", "大", "特大"].firstIndex(of: c) ?? 0
                            let selected = settings.hudSizeStep == idx
                            Button {
                                settings.hudSizeStep = idx
                            } label: {
                                Text(c)
                                    .font(.system(size: 10, weight: selected ? .bold : .medium))
                                    .foregroundColor(selected ? .black : Theme.text)
                                    .padding(.horizontal, 9).padding(.vertical, 5)
                                    .background(RoundedRectangle(cornerRadius: 7)
                                        .fill(selected ? Theme.cyan : Color.white.opacity(0.07)))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("大字上下位置").font(.system(size: 11)).foregroundColor(Theme.textDim)
                            Spacer()
                            Text(String(format: "%+.0f%%", settings.hudVerticalOffset * 100))
                                .font(.system(size: 10, design: .monospaced)).foregroundColor(Theme.textFaint)
                        }
                        Slider(value: $settings.hudVerticalOffset, in: -0.15...0.15, step: 0.01)
                            .tint(Theme.cyan)
                    }

                    HStack {
                        label("speedometer", "显示限速小角标")
                        Spacer()
                        Toggle("", isOn: $settings.hudShowLimit)
                            .labelsHidden().tint(Theme.cyan)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.04)))

                Divider().background(Theme.stroke)
            }

            Divider().background(Theme.stroke)

            HStack {
                label("speedometer", "速度自适应信息密度")
                Spacer()
                Toggle("", isOn: $settings.adaptiveDensityEnabled)
                    .labelsHidden().tint(Theme.cyan)
            }
            Text("≥80 km/h 自动收敛装饰/音乐/天气，底衬与开窗保持不跳变；<20 km/h 或停车展开行车电脑摘要；弱信号与超速始终前置。换肤/换盘面请点车速表页右上角「皮肤」，左右快滑与点边缘轮播已取消，避免误触")
                .font(.system(size: 10)).foregroundColor(Theme.textFaint)
        }
    }

    /// 折叠标题右侧的状态摘要，不用展开也知道当前皮肤开关
    private var skinFoldSummary: String {
        var parts: [String] = []
        if settings.focusDriveEnabled { parts.append("信息优先 开") }
        if settings.hudMirrorEnabled { parts.append("HUD 开") }
        parts.append(settings.cuteSkinEnabled ? "可爱皮肤 开" : "可爱皮肤 关")
        parts.append(settings.skyThemeEnabled ? "六时段天空 开" : "六时段天空 关")
        let imported = CustomSkinManager.shared.importedSkins.count
        if imported > 0 { parts.append("已导入 \(imported) 套") }
        if CustomSkinManager.shared.isActive { parts.append("外链皮肤") }
        return parts.joined(separator: " · ")
    }

    /// 【v2.18.59】卡通可爱皮肤设置块（折叠进「皮肤与主题」）
    private var cuteSkinBlock: some View {
                    // 【v2.18.50】原创卡通可爱皮肤（独立生效）：3 套主题 + 车标 + 卡通云天
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            label("pawprint.fill", "卡通可爱皮肤")
                            Spacer()
                            Toggle("", isOn: $settings.cuteSkinEnabled)
                                .labelsHidden()
                                .tint(Theme.cyan)
                        }
                        .onChange(of: settings.cuteSkinEnabled) { _ in NavigationService.shared.refreshCuteCarImage() }
                        Text("原创卡通主题：动物车标 + 卡通云天 + 配套仪表配色，仿全景地图可爱观感（原创形象，非官方 IP）。独立生效，无需开启「苹果车机风」，横屏时速表页即可看到；导航时自车图标也同步换为主题车标。纯视觉不影响测速")
                            .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                        if settings.cuteSkinEnabled {
                            // 3 套主题选择
                            HStack(spacing: 8) {
                                ForEach(CuteSkinStyle.allCases) { st in
                                    Button {
                                        settings.cuteSkinStyle = st
                                        NavigationService.shared.refreshCuteCarImage()
                                    } label: {
                                        VStack(spacing: 4) {
                                            Text(st.emoji).font(.system(size: 24))
                                            Text(st.name)
                                                .font(.system(size: 10, weight: settings.cuteSkinStyle == st ? .bold : .regular))
                                                .foregroundColor(settings.cuteSkinStyle == st ? Theme.cyan : Theme.textDim)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10)
                                                .fill(settings.cuteSkinStyle == st ? Theme.cyan.opacity(0.16) : Color.white.opacity(0.06))
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .stroke(settings.cuteSkinStyle == st ? Theme.cyan.opacity(0.7) : Color.clear, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Text(settings.cuteSkinStyle.desc)
                                .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                            // 当前主题预览：车标 + 卡通云天
                            HStack(spacing: 10) {
                                if let puck = settings.cuteSkinStyle.puckImage {
                                    Image(uiImage: puck).resizable().scaledToFit()
                                        .frame(width: 54, height: 54)
                                        .background(Color.white.opacity(0.9)).cornerRadius(10)
                                }
                                if let skyDay = SkyThemeService.cuteImage(for: .daytime) {
                                    Image(uiImage: skyDay).resizable().scaledToFill()
                                        .frame(width: 100, height: 54).clipped().cornerRadius(10)
                                        .colorMultiply(settings.cuteSkinStyle.skyTint)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("主题车标").font(.system(size: 11, weight: .medium)).foregroundColor(Theme.textDim)
                                    Text("卡通云天").font(.system(size: 11, weight: .medium)).foregroundColor(Theme.textDim)
                                }
                            }
                        }
                    }
    }

    /// 【v2.18.59】六时段天空设置块（折叠进「皮肤与主题」）
    private var skyThemeBlock: some View {
                    // 【v2.18.43】六时段山水天空主题（车机风下生效）
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            label("sunrise.fill", "六时段天空")
                            Spacer()
                            Toggle("", isOn: $settings.skyThemeEnabled)
                                .labelsHidden()
                                .tint(Theme.cyan)
                        }
                        Text("车机地图顶部叠加原创水墨山水，随本地时间自动切换早晨/日出/白昼/落日/黄昏/夜间。下方点选可手动预览，选「自动」恢复跟随时间")
                            .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                        if settings.skyThemeEnabled {
                            // 【v2.18.45】天空强度：淡雅(默认,不挡地图)/标准/浓郁
                            HStack {
                                label("slider.horizontal.3", "天空强度")
                                Spacer()
                                SegmentedTune(options: [("淡雅", 0), ("标准", 1), ("浓郁", 2)],
                                              selection: $settings.skyThemeIntensity, width: 200)
                            }
                            Text("淡雅只在顶部露一条窄带、POI 清晰；浓郁接近整片山水（可能压住地图标签）")
                                .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                            skyThemePicker
                        }
                    }
    }

    /// 【v2.18.59】网址换肤 / 相册壁纸 / 皮肤包导入（折叠进「皮肤与主题」）
    private var webSkinImportSection: some View {
        subGroup("link.badge.plus", "网址换肤 / 壁纸 / 皮肤包导入") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "link.badge.plus")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(Theme.cyan)
                            Text("三种来源：①粘贴 ?skin= 链接换配色/动效；②「相册壁纸」选背景图；③zip 皮肤包——在「文件」App→我的 iPhone→车速表→「皮肤包」文件夹，把 zip 放进去，回到 App 自动注入，或点「扫描包」立即导入")
                                .font(.system(size: 11))
                                .foregroundColor(Theme.textDim)
                        }

                        TextField("https://… 或 <html>… 源码", text: $skinURLText)
                            .textFieldStyle(.roundedBorder)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .font(.system(size: 12))
                            .onAppear {
                                if skinURLText.isEmpty { skinURLText = CustomSkinManager.shared.sourceURL }
                            }

                        HStack(spacing: 10) {
                            // 【v2.2.9】改为"生成皮肤选项"：解析链接里全部套系，点选套用，
                            // 不再覆盖式导入单个还不生效。
                            Button {
                                generatingOptions = true
                                skinMessage = ""
                                CustomSkinManager.shared.generateOptions(from: skinURLText) { ok, msg in
                                    generatingOptions = false
                                    skinMessage = msg
                                    skinVersion += 1
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    if generatingOptions {
                                        ProgressView().scaleEffect(0.8)
                                    }
                                    Text(generatingOptions ? "导入中…" : "导入 / 套用皮肤")
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 32)
                                .background(Capsule().fill(Theme.blue))
                            }
                            .buttonStyle(.plain)
                            .disabled(generatingOptions || skinURLText.trimmingCharacters(in: .whitespaces).isEmpty)

                            // 【v2.11.2】相册壁纸：直接从相册选图，最可靠（不依赖 zip/分享/文件选择器）
                            Button {
                                showWallpaperPicker = true
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "photo.on.rectangle.angled")
                                    Text("相册壁纸")
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 76, height: 32)
                                .background(Capsule().fill(Theme.cyan.opacity(0.85)))
                            }
                            .buttonStyle(.plain)

                            // 【v2.11.3】扫描包：把 zip 丢进 App 文档目录后，点它立即注入
                            Button {
                                skinMessage = "已扫描文档目录（若放入了 zip 皮肤包会自动注入，结果见顶部提示）"
                                CustomSkinManager.shared.scanInboxForSkinPacks()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.down.doc.fill")
                                    Text("扫描包")
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 72, height: 32)
                                .background(Capsule().fill(Theme.blue.opacity(0.85)))
                            }
                            .buttonStyle(.plain)

                            if CustomSkinManager.shared.isActive {
                                Button {
                                    CustomSkinManager.shared.clear()
                                    skinURLText = ""
                                    skinMessage = "已恢复内置皮肤，重启应用后生效"
                                } label: {
                                    Text("清除")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.white)
                                        .frame(width: 52, height: 32)
                                        .background(Capsule().fill(Theme.red.opacity(0.8)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .fileImporter(isPresented: $showSkinFileImporter,
                                      allowedContentTypes: [.zip, .folder, .plainText, .html]) { result in
                            switch result {
                            case .success(let fileURL):
                                let ok = fileURL.startAccessingSecurityScopedResource()
                                skinLoading = true
                                skinMessage = ""
                                // 【v2.11.1】zip / 已解压文件夹走解压注入；txt/html 走原源码解析
                                var isDir: ObjCBool = false
                                let isFolder = FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDir) && isDir.boolValue
                                if fileURL.pathExtension.lowercased() == "zip" || isFolder {
                                    CustomSkinManager.shared.importSkinPackage(from: fileURL) { success, msg in
                                        skinLoading = false
                                        skinMessage = msg
                                        if success { skinVersion += 1 }
                                        if ok { fileURL.stopAccessingSecurityScopedResource() }
                                    }
                                } else {
                                    CustomSkinManager.shared.load(from: fileURL.absoluteString) { success, msg in
                                        skinLoading = false
                                        skinMessage = msg
                                        if success { skinVersion += 1 }
                                        if ok { fileURL.stopAccessingSecurityScopedResource() }
                                    }
                                }
                            case .failure(let err):
                                skinMessage = "选文件失败：\(err.localizedDescription)"
                            }
                        }

                        if !skinMessage.isEmpty {
                            Text(skinMessage)
                                .font(.system(size: 11))
                                .foregroundColor(skinMessage.contains("失败") || skinMessage.contains("未") ? Theme.red : Theme.green)
                        }
                        if let active = CustomSkinManager.shared.skin {
                            HStack(spacing: 6) {
                                Circle().fill(CustomSkin.color(active.accent.isEmpty ? nil : active.accent, fallback: Theme.cyan))
                                    .frame(width: 12, height: 12)
                                Text("当前：\(active.displayName)（重启后完全生效）")
                                    .font(.system(size: 11))
                                    .foregroundColor(Theme.textDim)
                            }
                        }

                        // 【v2.2.9】链接生成的皮肤选项网格：点选即套用，不再覆盖式导入单个
                        let options = CustomSkinManager.shared.linkedSkins
                        if !options.isEmpty {
                            Divider().background(Theme.stroke).padding(.top, 4)
                            HStack(spacing: 6) {
                                Image(systemName: "square.grid.3x3.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(Theme.cyan)
                                Text("链接皮肤 · \(options.count) 套（点选套用）")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(Theme.textDim)
                            }
                            let cols = [GridItem(.adaptive(minimum: 88), spacing: 10)]
                            LazyVGrid(columns: cols, spacing: 10) {
                                ForEach(options) { opt in
                                    linkedSkinCell(opt)
                                        .id("\(opt.key)-\(skinVersion)")
                                }
                            }
                        }
                    }
                }
    }

    /// 【v2.18.59】折叠面板内的轻量分组：小标题 + 淡底圆角，避免嵌套多层大卡片
    private func subGroup<Content: View>(_ icon: String, _ title: String, @ViewBuilder content: () -> Content) -> some View {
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
    private var skyThemePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                // 自动
                Button {
                    sky.useAuto()
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.white.opacity(0.08))
                                .frame(width: 84, height: 48)
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 22))
                                .foregroundColor(sky.isAuto ? Theme.cyan : Theme.textDim)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .stroke(sky.isAuto ? Theme.cyan : Color.clear, lineWidth: 2))
                        Text("自动").font(.system(size: 10))
                            .foregroundColor(sky.isAuto ? Theme.cyan : Theme.textDim)
                    }
                }
                .buttonStyle(.plain)

                // 六个时段
                ForEach(SkyPeriod.allCases) { p in
                    Button {
                        sky.manualPeriod = p
                    } label: {
                        VStack(spacing: 4) {
                            if let img = SkyThemeService.image(for: p) {
                                Image(uiImage: img)
                                    .resizable().scaledToFill()
                                    .frame(width: 84, height: 48)
                                    .clipped()
                                    .cornerRadius(8)
                            } else {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(p.tint.opacity(0.3))
                                    .frame(width: 84, height: 48)
                            }
                            Text(p.title).font(.system(size: 10))
                                .foregroundColor(!sky.isAuto && sky.manualPeriod == p ? Theme.cyan : Theme.textDim)
                        }
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .stroke(!sky.isAuto && sky.manualPeriod == p ? Theme.cyan : Color.clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }

    /// 【v2.18.42】地图类型说明文案
    private var mapTypeHint: String {
        switch settings.mapTypeMode {
        case .satellite3D:
            return "卫星实景 + 3D 立体楼，纵深最强（高德有效）"
        case .satellite:
            return "卫星实景图（高德有效；无高德时降级为标准图）"
        case .auto:
            return "自动=白天浅色/夜间暗色随时间切换"
        case .night:
            return "夜间暗色底图，楼宇对比更强"
        case .standard:
            return "标准浅色底图，路网最清晰"
        }
    }

    @ViewBuilder
    private var settingsStyleMap: some View {
        section("音乐盘风格") {
                    HStack(spacing: 10) {
                        ForEach(MusicFace.allCases) { face in
                            musicFaceCard(face)
                        }
                    }
                }

                section("地图") {
                    // 【v2.18.18】地图恢复原状；行车电脑已移到「时速表」tab（原指南针位），此开关废弃。
                    HStack {
                        label("building.2", "3D 建筑（高楼）")
                        Spacer()
                        Toggle("", isOn: $settings.show3DBuildings)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }

                    Divider().background(Theme.stroke)

                    HStack {
                        label("road.lanes", "实时路况")
                        Spacer()
                        Toggle("", isOn: $settings.showTraffic)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }

                    Divider().background(Theme.stroke)

                    HStack {
                        label("ruler", "比例尺")
                        Spacer()
                        Toggle("", isOn: $settings.showScale)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }

                    Divider().background(Theme.stroke)

                    // 【v2.18.56】POI 兴趣点标注：关闭后只留路网，驾驶视野更清爽
                    HStack {
                        label("mappin.circle", "POI 标注")
                        Spacer()
                        Toggle("", isOn: $settings.showPOI)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }

                    Divider().background(Theme.stroke)

                    // 【v2.18.6】地图类型：自动/标准/卫星/夜间 【v2.18.42】新增卫星3D
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            label("map", "地图类型")
                            Spacer()
                            SegmentedTune(options: MapTypeMode.allCases.map { ($0.title, $0) },
                                          selection: $settings.mapTypeMode, width: 280)
                        }
                        Text(mapTypeHint)
                            .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                    }

                    Divider().background(Theme.stroke)

                    // 【v2.18.57】地图视野远近：真正写入高德 zoomLevel，即时生效
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            label("arrow.up.left.and.arrow.down.right", "地图视野")
                            Spacer()
                            SegmentedTune(options: [("近", 0), ("标准", 1), ("远", 2)],
                                          selection: $settings.mapViewRange, width: 200)
                        }
                        Text("标准档默认看前方约 500 米，远档适合高速巡航提前预判路口；开启动态跟车后车速越高会继续拉远")
                            .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                    }

                    Divider().background(Theme.stroke)

                    // 【v2.18.6】动态跟车视角
                    HStack {
                        label("arrow.up.right.and.arrow.down.left", "动态跟车视角")
                        Spacer()
                        Toggle("", isOn: $settings.dynamicFollowView)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }
                    Text("开启后车速越高镜头越拉远，低速拉近看细节")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)

                    Divider().background(Theme.stroke)

                    // 天气滤镜：按实时天气自动切换雨雪雾沙尘
                    HStack {
                        label(weather.kind.icon, "天气滤镜")
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(weather.kind.title +
                                 (weather.temperature.map { " \($0)°" } ?? ""))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(Theme.textDim)
                            if let at = weather.updatedAt {
                                Text("更新于 " + Self.timeText(at))
                                    .font(.system(size: 9))
                                    .foregroundColor(Theme.textFaint)
                            }
                        }
                        Toggle("", isOn: $settings.weatherFilterEnabled)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }

                    // 【v2.18.0】四季场景特效：落雪堆积融化 / 落雨顺盘滑落 / 落叶 / 飞花
                    Divider().background(Theme.stroke)

                    HStack(spacing: 8) {
                        label("sparkles", "四季特效")
                        Spacer()
                        Toggle("", isOn: $settings.seasonEffectEnabled)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }

                    HStack {
                        SegmentedTune(options: SeasonEffect.seasonCases.map { ($0.label, $0) },
                                      selection: $settings.seasonEffect, width: 240)
                            .disabled(!settings.seasonEffectEnabled)
                        Spacer()
                    }

                    HStack {
                        Text(settings.seasonEffect == .auto
                             ? "默认 · 按当前皮肤自动匹配（当前：\(settings.effectiveSeasonName)）"
                             : (settings.seasonEffect == .off ? "已关闭四季特效" : "手动指定：\(settings.seasonEffect.label)"))
                            .font(.system(size: 9.5))
                            .foregroundColor(Theme.textFaint)
                            .lineLimit(2)
                        Spacer()
                    }

                    HStack {
                        Button {
                            if loc.hasFix {
                                weather.refreshNow(latitude: loc.latitude, longitude: loc.longitude)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.clockwise")
                                Text("立即刷新天气")
                            }
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Theme.cyan)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }

                    Divider().background(Theme.stroke)

                    // 【v2.15.0】定位点图标：内置火箭 / 玩家上传贴图
                    puckIconSection
                }
    }

    /// 【v2.15.0】定位点图标配置：预览、上传、切回内置火箭、随方向旋转开关
    @ViewBuilder
    private var puckIconSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "location.fill.viewfinder")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.cyan)
                Text("定位点图标")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.text)
            }

            HStack(spacing: 12) {
                // 当前图标预览
                ZStack {
                    Circle().fill(Color.white.opacity(0.06))
                    if let img = puck.currentImage {
                        Image(uiImage: img).resizable().scaledToFit()
                            .frame(width: 40, height: 40)
                    } else {
                        Image(systemName: "rocket.fill")
                            .font(.system(size: 20)).foregroundColor(Theme.cyan)
                    }
                }
                .frame(width: 48, height: 48)
                .overlay(Circle().stroke(Theme.cyan.opacity(0.6), lineWidth: 1.5))

                VStack(alignment: .leading, spacing: 4) {
                    Text(puck.useCustom ? "自定义贴图" : "内置火箭")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.text)
                    Text("开窗中心的定位点，可换成你自己的图片")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textFaint)
                }
                Spacer()

                // 上传图片按钮
                Button {
                    showPuckPicker = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "photo.on.rectangle.angled")
                        Text("上传")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.cyan.opacity(0.85)))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                // 切回内置火箭
                Button {
                    puck.useBuiltin()
                    puckMessage = "已切回内置火箭图标"
                } label: {
                    Text("用内置火箭")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(puck.useCustom ? Theme.cyan : Theme.textDim)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 8)
                            .fill(Color.white.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .disabled(!puck.hasCustom)

                // 删除自定义图
                if puck.hasCustom {
                    Button {
                        puck.clear()
                        puckMessage = "已删除自定义贴图，回到内置火箭"
                    } label: {
                        Text("删除贴图")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Theme.red)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 8)
                                .fill(Theme.red.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                }
            }

            // 随方向旋转开关：火箭默认开（指向行进方向），自定义头像默认关
            tuneRow(icon: "rotate.3d", title: "图标随方向转") {
                Toggle("", isOn: Binding(
                    get: { puck.rotateWithHeading },
                    set: { puck.rotateWithHeading = $0 }))
                    .labelsHidden().tint(Theme.cyan)
            }
            Text("火箭会指向车头方向；自定义头像建议关闭，避免图标跟着转")
                .font(.system(size: 10)).foregroundColor(Theme.textFaint)

            if !puckMessage.isEmpty {
                Text(puckMessage)
                    .font(.system(size: 11))
                    .foregroundColor(Theme.green)
            }
        }
    }

    @ViewBuilder
    private var settingsCruise: some View {
                section("巡航电子狗") {
                    HStack {
                        label("car.fill", "巡航开关")
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { cruise.active },
                            set: { newValue in
                                if newValue { cruise.start() } else { cruise.stop() }
                            }
                        ))
                        .labelsHidden()
                        .tint(Theme.green)
                    }

                    Divider().background(Theme.stroke)

                    HStack {
                        label("antenna.radiowaves.left.and.right", "高德 SDK")
                        Spacer()
                        Text(cruise.sdkAvailable ? "已加载" : "未加载")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(cruise.sdkAvailable ? Theme.green : Theme.orange)
                    }

                    Divider().background(Theme.stroke)

                    HStack {
                        label("key.fill", "API Key")
                        Spacer()
                        Text(maskedKey)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(Theme.textDim)
                    }

                    Divider().background(Theme.stroke)

                    // 【v2.18.6】导航图面开关（可回退）
                    HStack {
                        label("arrow.triangle.turn.up.right.diamond.fill", "路口放大图")
                        Spacer()
                        Toggle("", isOn: $settings.showCrossView)
                            .labelsHidden()
                            .tint(Theme.cyan)
                            .onChange(of: settings.showCrossView) { _ in NavigationService.shared.applyMapFigureToggles() }
                    }
                    HStack {
                        label("speedometer", "原生速度浮层")
                        Spacer()
                        Toggle("", isOn: $settings.showNativeSpeedView)
                            .labelsHidden()
                            .tint(Theme.cyan)
                            .onChange(of: settings.showNativeSpeedView) { _ in NavigationService.shared.applyMapFigureToggles() }
                    }
                    Text("关闭原生速度浮层时用自绘表盘显示车速；路口放大图可看复杂路口特写")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)

                    Divider().background(Theme.stroke)

                    // 【v2.18.22】超速声光震动提醒
                    HStack {
                        label("bell.badge.fill", "超速提醒")
                        Spacer()
                        Toggle("", isOn: $overSpeed.enabled)
                            .labelsHidden()
                            .tint(Theme.red)
                    }
                    if overSpeed.enabled {
                        HStack {
                            label("speaker.wave.2.fill", "语音播报")
                            Spacer()
                            Toggle("", isOn: $overSpeed.voiceEnabled)
                                .labelsHidden()
                                .tint(Theme.cyan)
                        }
                        HStack {
                            label("waveform.path.ecg", "震动提醒")
                            Spacer()
                            Toggle("", isOn: $overSpeed.vibrateEnabled)
                                .labelsHidden()
                                .tint(Theme.cyan)
                        }
                        // 【v2.18.60】手动限速兜底：无摄像头/巡航未识别到时按此限速判断超速
                        HStack {
                            label("speedometer", "手动限速")
                            Spacer()
                            Toggle("", isOn: $settings.manualSpeedLimitEnabled)
                                .labelsHidden()
                                .tint(Theme.cyan)
                        }
                        // 【v2.18.61】补齐国内常见限速档位（30–130），改菜单避免横排拥挤
                        if settings.manualSpeedLimitEnabled {
                            HStack(spacing: 8) {
                                Text("限速值")
                                    .font(.system(size: 11)).foregroundColor(Theme.textDim)
                                Picker("限速值", selection: $settings.manualSpeedLimit) {
                                    ForEach([30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130], id: \.self) { v in
                                        Text("\(v) km/h").tag(v)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(Theme.cyan)
                                Spacer()
                            }
                        }
                        HStack(spacing: 8) {
                            Text("提醒间隔")
                                .font(.system(size: 11)).foregroundColor(Theme.textDim)
                            Slider(value: $overSpeed.cooldown, in: 10...60, step: 5)
                            Text("\(Int(overSpeed.cooldown))秒")
                                .font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.cyan)
                                .frame(width: 42, alignment: .trailing)
                        }
                        Button {
                            overSpeed.testAlert()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "speaker.wave.3.fill")
                                Text("测试提醒")
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.cyan)
                        }
                        .buttonStyle(.plain)
                    }
                    Text("超速（限速+5）持续约 1.5 秒后播报「超速请减速」并震动；间隔内不重复。优先用巡航识别的限速，没有时用「手动限速」兜底。导航播报期间只震动不播语音，避免打断导航")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                }
    }

    /// 【v2.18.60】「高级与诊断」折叠抽屉：默认收起，收纳高德采集与诊断信息
    private var advancedFoldSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                if #available(iOS 16, *) {
                    withAnimation(.easeInOut(duration: 0.22)) { advancedFoldExpanded.toggle() }
                } else {
                    advancedFoldExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "wrench.and.screwdriver.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.textDim)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color.white.opacity(0.07)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("高级与诊断")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.text)
                        Text("高德数据采集 · 启动日志与安全模式")
                            .font(.system(size: 10))
                            .foregroundColor(Theme.textDim)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        Text(advancedFoldExpanded ? "收起" : "展开")
                            .font(.system(size: 11, weight: .semibold))
                        Image(systemName: advancedFoldExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundColor(Theme.textDim)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.04)))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.09), lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)

            if advancedFoldExpanded {
                VStack(alignment: .leading, spacing: 14) {
                    gaoDeDataSection
                    diagnosticsSection
                }
                .transition(foldTransition)
            }
        }
    }

    /// 【v2.18.60】高德数据采集（折叠进「高级与诊断」，原「巡航电子狗」分区末尾）
    private var gaoDeDataSection: some View {
    section("高德数据采集") {
        HStack {
            label("antenna.radiowaves.left.and.right", "已采集设施")
            Spacer()
            Text("\(cruise.facilityCount) 条")
            .font(.system(size: 13, weight: .semibold, design: .monospaced))
            .foregroundColor(Theme.cyan)
        }
        Divider().background(Theme.stroke)
        HStack {
            label("location.north.line", "当前道路")
            Spacer()
            Text(Self.roadText(cruise: cruise, road: road))
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(Theme.textDim)
            .lineLimit(1)
        }
        Divider().background(Theme.stroke)
        HStack {
            label("square.on.circle", "车道建议")
            Spacer()
            Text(cruise.laneText ?? "巡航模式不提供")
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(Theme.textDim)
            .lineLimit(1)
        }
        Divider().background(Theme.stroke)
        HStack {
            label("text.bubble", "最近设施")
            Spacer()
            Text(cruise.records.first.map { "\($0.title) \($0.distance)m" } ?? "暂无")
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(Theme.textDim)
            .lineLimit(1)
        }
    }
    }

    /// 【v2.18.60】诊断（折叠进「高级与诊断」）
    private var diagnosticsSection: some View {
    section("诊断") {
        HStack {
            label("waveform.path.ecg", "上次启动")
            Spacer()
            Text(Diagnostics.shared.lastLaunchCrashed ? "崩溃过（已自动降级）" : "正常")
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(Diagnostics.shared.lastLaunchCrashed ? Theme.orange : Theme.green)
        }
        Divider().background(Theme.stroke)
        HStack {
            label("shield.lefthalf.fill", "安全模式")
            Spacer()
            Text(Diagnostics.shared.safeMode ? "开启（私有接口已停用）" : "关闭")
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(Diagnostics.shared.safeMode ? Theme.orange : Theme.green)
        }
        Divider().background(Theme.stroke)
        HStack(spacing: 16) {
            Button {
                logText = Diagnostics.shared.text()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "doc.text.magnifyingglass")
                    Text("查看启动日志").font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(Theme.cyan)
            }
            .buttonStyle(.plain)
            Button {
                logText = Diagnostics.shared.text()
                UIPasteboard.general.string = logText
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "doc.on.doc")
                    Text("复制").font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(Theme.cyan)
            }
            .buttonStyle(.plain)
            // 【v2.18.61】分享日志，便于反馈定位/崩溃问题
            Button {
                logText = Diagnostics.shared.text()
                showLogShare = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up")
                    Text("分享").font(.system(size: 13, weight: .semibold))
                }
                .foregroundColor(Theme.cyan)
            }
            .buttonStyle(.plain)
        }
        // 【v2.18.61】安全模式需用户显式解除，避免音乐开关等路径自破崩溃自愈
        if Diagnostics.shared.safeMode {
            Divider().background(Theme.stroke)
            Button {
                Diagnostics.shared.clearSafeMode()
                logText = Diagnostics.shared.text()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield")
                    Text("确认已修复，解除安全模式").font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(Theme.orange)
            }
            .buttonStyle(.plain)
        }
        if !logText.isEmpty {
            Divider().background(Theme.stroke)
            ScrollView {
                Text(logText)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(Theme.textDim)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 170)
        }
    }
    }

    /// 【v2.18.62】权限与后台续航自检：全部读取系统真实状态，缺项可一键跳系统设置
    private var permissionDiagnosticsSection: some View {
        section("定位与后台续航自检") {
            HStack {
                label("hand.raised.fill", "定位权限")
                Spacer()
                Text(loc.authorizationTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(loc.authorized ? Theme.green : Theme.orange)
            }
            Divider().background(Theme.stroke)
            HStack {
                label("scope", "精确位置")
                Spacer()
                Text(loc.isFullAccuracy ? "已开启" : "已关闭（车速会失真）")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(loc.isFullAccuracy ? Theme.green : Theme.orange)
            }
            Divider().background(Theme.stroke)
            HStack {
                label("arrow.clockwise.icloud", "后台 App 刷新")
                Spacer()
                Text(loc.isBackgroundRefreshAvailable ? "可用" : "已关闭（后台可能中断）")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(loc.isBackgroundRefreshAvailable ? Theme.green : Theme.orange)
            }
            Divider().background(Theme.stroke)
            HStack {
                label("waveform.path.ecg", "弱信号补里程")
                Spacer()
                Text(loc.compensationCount > 0
                     ? "触发 \(loc.compensationCount) 次 · 最长 \(Int(loc.lastCompensationSeconds)) 秒"
                     : "未触发")
                    .font(.system(size: 11)).foregroundColor(Theme.textDim)
            }
            if loc.denied || !loc.isFullAccuracy || !loc.isBackgroundRefreshAvailable
                || (settings.backgroundLocationEnabled && !loc.isAlwaysAuthorized) {
                Button {
                    loc.openSystemSettings()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 12))
                        Text("去系统设置修正")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(Theme.cyan)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 2)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var settingsSystem: some View {
                permissionDiagnosticsSection
                section("后台音乐") {
                    HStack {
                        label("dot.radiowaves.left.and.right", "读取播放信息")
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { music.enabled },
                            set: { music.setEnabled($0) }
                        ))
                        .labelsHidden()
                        .tint(Theme.cyan)
                    }

                    Divider().background(Theme.stroke)

                    HStack {
                        label("music.note", "状态")
                        Spacer()
                        Text(music.available ? "已获取" : "未获取")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(music.available ? Theme.green : Theme.orange)
                    }

                    Divider().background(Theme.stroke)

                    HStack {
                        label("waveform", "曲目")
                        Spacer()
                        Text(music.available
                             ? (music.artist.isEmpty ? music.title : music.title + " · " + music.artist)
                             : "播放后自动出现")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Theme.textDim)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }

                    Divider().background(Theme.stroke)

                    HStack {
                        label("antenna.radiowaves.left.and.right", "接口")
                        Spacer()
                        Text(music.source)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(Theme.textDim)
                    }

                    // 【v2.18.64】安全模式会停用 MediaRemote，导致读不到其它 App 的后台曲目；
                    // 在音乐面板就近给出说明与一键恢复，不必翻到「高级与诊断」
                    if Diagnostics.shared.safeMode {
                        Divider().background(Theme.stroke)
                        Button {
                            Diagnostics.shared.clearSafeMode()
                            logText = Diagnostics.shared.text()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.shield")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(Theme.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("安全模式已停用音乐接口 · 点此恢复")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(Theme.orange)
                                    Text("上次启动曾崩溃，解除后自动重新抓取曲目")
                                        .font(.system(size: 10))
                                        .foregroundColor(Theme.textDim)
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    Divider().background(Theme.stroke)

                    // 【v2.1.3】歌词字号档位
                    tuneRow(icon: "textformat.size", title: "歌词字号") {
                        Picker("", selection: $settings.lyricSizeStep) {
                            Text("标准").tag(0)
                            Text("大").tag(1)
                            Text("特大").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 190)
                    }

                    // 【v2.1.3】歌词彩色字
                    tuneRow(icon: "paintbrush.fill", title: "彩色歌词") {
                        Toggle("", isOn: $settings.lyricRainbow)
                            .labelsHidden().tint(Theme.cyan)
                    }

                    // 【v2.1.3】歌词跑马灯（长句滚动）—— v2.2.9 默认关闭，保留开关供老用户
                    tuneRow(icon: "arrow.left.and.right", title: "歌词跑马灯") {
                        Toggle("", isOn: $settings.lyricMarquee)
                            .labelsHidden().tint(Theme.cyan)
                    }

                    // 【v2.2.9】歌词延迟：让歌词比音乐稍晚切换，避免抢拍/重复闪跳
                    tuneRow(icon: "clock", title: "歌词延迟") {
                        Picker("", selection: $settings.lyricDelayStep) {
                            Text("准时").tag(0)
                            Text("略迟").tag(1)
                            Text("更迟").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 190)
                    }
                }
                section("行程") {
                    HStack {
                        label("flag.fill", "本次行程")
                        Spacer()
                        Text("\(settings.distanceText(stats.distanceKm)) \(settings.unit.distanceUnit) · 最高 \(settings.speedText(stats.maxSpeed)) \(settings.unit.short)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(Theme.textDim)
                    }

                    Divider().background(Theme.stroke)

                    Button {
                        stats.reset()
                    } label: {
                        HStack {
                            Image(systemName: "arrow.counterclockwise")
                            Text("重置行程数据")
                                .font(.system(size: 14, weight: .semibold))
                            Spacer()
                        }
                        .foregroundColor(Theme.red)
                    }
                    .buttonStyle(.plain)

                    Divider().background(Theme.stroke)

                    // 【v2.18.24】后台定位续里程
                    HStack {
                        label("location.fill", "后台定位续里程")
                        Spacer()
                        Toggle("", isOn: $settings.backgroundLocationEnabled)
                            .labelsHidden()
                            .tint(Theme.cyan)
                            .onChange(of: settings.backgroundLocationEnabled) { _ in
                                loc.refreshBackgroundLocation()
                            }
                    }
                    Text("开启：锁屏/切 App 后继续记录里程（会弹出「始终允许」定位授权，更耗电）；关闭：仅前台记录，省电")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)

                    Divider().background(Theme.stroke)

                    // 【v2.18.25 省电】静止时降功耗
                    HStack {
                        label("battery.charge", "静止省电")
                        Spacer()
                        Toggle("", isOn: $settings.lowPowerWhenStill)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }
                    Text("停车约20秒后自动降低定位精度、关闭罗盘；起步/移动立即恢复全速。不影响测速与静止判定（默认开）")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)

                    Divider().background(Theme.stroke)

                    // 【v2.18.52 旧系统流畅】旧设备流畅模式
                    HStack {
                        label("speedometer", "旧设备流畅模式")
                        Spacer()
                        Toggle("", isOn: $settings.smoothPerformanceEnabled)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }
                    Text("合并定位/航向高频刷新、动画限帧、去毛玻璃，明显改善 iOS 15/16 旧系统卡顿。iOS 15/16 默认开、新系统默认关；若仍觉卡顿可再手动关闭「3D 建筑」")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)

                    Divider().background(Theme.stroke)

                    // 【v2.18.25】GPS 信号弱提示
                    HStack {
                        label("location.slash", "信号弱提示")
                        Spacer()
                        Toggle("", isOn: $settings.signalWarnEnabled)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }
                    Text("GPS 信号差导致速度卡住/归零时，表盘顶部主动提示信号弱，不再让你猜是不是坏了（默认开）")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)

                    Divider().background(Theme.stroke)

                    // 【v2.18.24】油耗估算
                    HStack {
                        label("fuelpump.fill", "油耗估算")
                        Spacer()
                        Toggle("", isOn: $settings.fuelCalcEnabled)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }
                    if settings.fuelCalcEnabled {
                        HStack(spacing: 8) {
                            Text("油耗").font(.system(size: 11)).foregroundColor(Theme.textDim)
                            Slider(value: $settings.fuelConsumption, in: 3...20, step: 0.1)
                            Text(String(format: "%.1f L", settings.fuelConsumption))
                                .font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.cyan)
                                .frame(width: 52, alignment: .trailing)
                        }
                        HStack(spacing: 8) {
                            Text("油价").font(.system(size: 11)).foregroundColor(Theme.textDim)
                            Slider(value: $settings.fuelPrice, in: 5...12, step: 0.05)
                            Text(String(format: "¥%.2f", settings.fuelPrice))
                                .font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.cyan)
                                .frame(width: 52, alignment: .trailing)
                        }
                        if let cost = settings.fuelCost(forKm: stats.distanceKm) {
                            Text("本次行程约 \(String(format: "%.2f", settings.fuelLiters(forKm: stats.distanceKm) ?? 0)) L · ¥\(String(format: "%.2f", cost))")
                                .font(.system(size: 10.5, weight: .medium)).foregroundColor(Theme.cyan)
                        } else {
                            Text("请调整油耗与油价（当前值未生效）")
                                .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                        }
                    }
                    Text("按行驶里程 × 百公里油耗 × 油价估算，油费显示在本页与「行程」tab")
                        .font(.system(size: 10)).foregroundColor(Theme.textFaint)
                }

                section("关于") {
                    HStack {
                        label("info.circle.fill", "版本")
                        Spacer()
                        Text(AppConfig.appVersion)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Theme.textDim)
                    }

                    Divider().background(Theme.stroke)

                    HStack {
                        label("location.fill", "定位状态")
                        Spacer()
                        Text(loc.hasFix ? "已定位" : "等待定位")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(loc.hasFix ? Theme.green : Theme.orange)
                    }
                }
    }

    private var maskedKey: String {
        let k = AppConfig.amapKey
        guard k.count > 10 else { return k }
        return String(k.prefix(6)) + "…" + String(k.suffix(4))
    }

    /// 道路名：优先高德 SDK 匹配结果，其次系统地理编码反查（巡航模式未必回调道路名）
    private static func roadText(cruise: CruiseService, road: RoadService) -> String {
        if !cruise.currentRoad.isEmpty { return cruise.currentRoad }
        if !road.roadName.isEmpty { return road.roadName }
        return "等待定位"
    }

    /// 天气更新时间（本地时区 HH:mm）
    private static func timeText(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    /// 氛围皮肤预览卡
    private func atmoCard(_ atmo: AtmosphereSkin) -> some View {
        let p = atmo.palette
        let selected = settings.atmosphere == atmo
        return Button { settings.atmosphere = atmo } label: {
            VStack(spacing: 4) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(LinearGradient(colors: p.wash.isEmpty ? [Color(white: 0.15)] : p.wash,
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 40, height: 34)
                    if atmo != .none {
                        Circle()
                            .stroke(p.glow.opacity(p.glowOpacity > 0 ? 1 : 0.5),
                                    lineWidth: 2)
                            .frame(width: 16, height: 16)
                    } else {
                        Image(systemName: "circle.slash")
                            .font(.system(size: 13))
                            .foregroundColor(.white.opacity(0.7))
                    }
                }
                Text(atmo.name)
                    .font(.system(size: 9, weight: selected ? .bold : .medium))
                    .foregroundColor(selected ? Theme.cyan : Theme.textDim)
                    .lineLimit(1)
            }
            .frame(width: 54)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 10).fill(selected ? Theme.cyan.opacity(0.14) : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(selected ? Theme.cyan.opacity(0.7) : Theme.stroke, lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    /// 音乐盘风格卡
    private func musicFaceCard(_ face: MusicFace) -> some View {
        let selected = settings.musicFace == face
        let accent = settings.effectivePalette.accent
        return Button { settings.musicFace = face } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.06))
                        .frame(width: 36, height: 36)
                    switch face {
                    case .cover:
                        Image(systemName: "photo").font(.system(size: 15)).foregroundColor(accent)
                    case .vinyl:
                        ZStack {
                            Circle().stroke(accent.opacity(0.7), lineWidth: 1.5).frame(width: 24, height: 24)
                            Circle().stroke(accent.opacity(0.4), lineWidth: 1).frame(width: 17, height: 17)
                            Circle().fill(accent).frame(width: 5, height: 5)
                        }
                    case .wave:
                        HStack(spacing: 1.5) {
                            ForEach(0..<5, id: \.self) { i in
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(accent)
                                    .frame(width: 2, height: i % 2 == 0 ? 16 : 9)
                            }
                        }
                    }
                }
                Text(face.name)
                    .font(.system(size: 10, weight: selected ? .bold : .medium))
                    .foregroundColor(selected ? Theme.cyan : Theme.textDim)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Theme.cyan.opacity(0.14) : Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Theme.cyan.opacity(0.7) : Theme.stroke, lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }

    /// 皮肤预览卡
    private func skinCard(_ skin: DialSkin) -> some View {
        let p = skin.palette
        let selected = settings.skin == skin
        return Button {
            settings.skin = skin
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    // AI 盘面皮肤显示真实纹理缩略图，纯色皮肤显示底色
                    if let img = skin.faceImage {
                        Image(img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 54, height: 54)
                            .clipShape(Circle())
                    } else {
                        Circle()
                            .fill(skin.faceColor)
                            .frame(width: 54, height: 54)
                    }
                    Circle()
                        .stroke(p.bezel, lineWidth: 4)
                        .frame(width: 54, height: 54)
                    // 模拟指针
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(p.needle)
                        .frame(width: 2.5, height: 17)
                        .offset(y: -8)
                        .rotationEffect(.degrees(45))
                    Circle()
                        .fill(p.accent)
                        .frame(width: 5, height: 5)
                }
                Text(skin.name)
                    .font(.system(size: 10, weight: selected ? .bold : .medium))
                    .foregroundColor(selected ? Theme.cyan : Theme.textDim)
            }
            .frame(width: 72)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? Theme.cyan.opacity(0.14) : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? Theme.cyan.opacity(0.7) : Theme.stroke, lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    /// 表盘形态预览卡
    private func styleCard(_ style: DialStyle) -> some View {
        let selected = settings.dialStyle == style
        let p = settings.effectivePalette
        return Button {
            settings.dialStyle = style
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(settings.skin.faceColor)
                        .frame(width: 34, height: 34)
                    styleGlyph(style, color: p.accent)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(style.name)
                        .font(.system(size: 11, weight: selected ? .bold : .medium))
                        .foregroundColor(selected ? Theme.cyan : Theme.text)
                    Text(style.desc)
                        .font(.system(size: 8))
                        .foregroundColor(Theme.textFaint)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? Theme.cyan.opacity(0.14) : Color.white.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? Theme.cyan.opacity(0.7) : Theme.stroke, lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func styleGlyph(_ style: DialStyle, color: Color) -> some View {
        switch style {
        case .classic:
            Image(systemName: "speedometer")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(color)
        case .radar:
            ZStack {
                Circle().stroke(color.opacity(0.55), lineWidth: 1).frame(width: 22, height: 22)
                Circle().stroke(color.opacity(0.35), lineWidth: 1).frame(width: 13, height: 13)
                Rectangle().fill(color).frame(width: 1, height: 11).offset(y: -5)
            }
        case .hud:
            VStack(spacing: 2) {
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(i < 3 ? color : color.opacity(0.2))
                            .frame(width: 3, height: 4)
                    }
                }
                RoundedRectangle(cornerRadius: 1).fill(color.opacity(0.5)).frame(width: 20, height: 2)
            }
        case .ring:
            ZStack {
                Circle().stroke(color.opacity(0.22), lineWidth: 3).frame(width: 22, height: 22)
                Circle()
                    .trim(from: 0, to: 0.62)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 22, height: 22)
                    .rotationEffect(.degrees(-90))
            }
        case .arc:
            ZStack {
                Circle()
                    .trim(from: 0.125, to: 0.875)
                    .stroke(color.opacity(0.25), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
                    .frame(width: 22, height: 22)
                    .rotationEffect(.degrees(90))
                Circle()
                    .trim(from: 0.125, to: 0.52)
                    .stroke(color, style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
                    .frame(width: 22, height: 22)
                    .rotationEffect(.degrees(90))
            }
        case .wave:
            HStack(alignment: .center, spacing: 1.6) {
                ForEach(0..<7, id: \.self) { i in
                    let tall = i % 2 == 0
                    RoundedRectangle(cornerRadius: 1)
                        .fill(color.opacity(tall ? 0.95 : 0.45))
                        .frame(width: 2.2, height: tall ? 18 : 10)
                }
            }
            .frame(height: 22)
        case .polar:
            ZStack {
                ForEach(0..<8, id: \.self) { i in
                    Circle()
                        .fill(color.opacity(i < 5 ? 0.95 : 0.20))
                        .frame(width: 3, height: 3)
                        .offset(y: -10)
                        .rotationEffect(.degrees(Double(i) * 45))
                }
                Circle()
                    .stroke(color.opacity(0.18), lineWidth: 1)
                    .frame(width: 14, height: 14)
            }
            .frame(width: 24, height: 24)
        case .seg:
            Text("8")
                .font(.system(size: 17, weight: .bold, design: .monospaced))
                .foregroundColor(color)
        case .dual:
            ZStack {
                Circle()
                    .trim(from: 0.125, to: 0.875)
                    .stroke(color.opacity(0.22), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 22, height: 22).rotationEffect(.degrees(90))
                Circle()
                    .trim(from: 0.125, to: 0.6)
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 22, height: 22).rotationEffect(.degrees(90))
                Circle()
                    .trim(from: 0.125, to: 0.72)
                    .stroke(color.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .frame(width: 14, height: 14).rotationEffect(.degrees(90))
            }
        }
    }

    private func label(_ icon: String, _ title: String) -> some View {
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

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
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
