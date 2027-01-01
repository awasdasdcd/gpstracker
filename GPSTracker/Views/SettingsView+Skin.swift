import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - v2.18.69 设置页按模块拆分（UI 与行为不变）
extension SettingsView {
    var calGuideSheet: some View {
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

    func applyCalibrationGuide() {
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

    func presetSwatch(_ p: SkinPreset) -> some View {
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

    func linkedSkinCell(_ opt: CustomSkin.LinkedSkin) -> some View {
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

    func linkedThumb(_ s: CustomSkin) -> some View {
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


    var skinLibrarySection: some View {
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
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer()
                        // 【v2.18.71】一键备份/恢复导入皮肤，防重装或换机丢失
                        Button { exportSkinBackup() } label: {
                            Text("备份")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Theme.cyan)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(Theme.cyan.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                        Button { showSkinBackupPicker = true } label: {
                            Text("恢复")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Theme.cyan)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(Theme.cyan.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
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
        // 【v2.18.71】备份包分享与恢复文件选择
        .sheet(isPresented: Binding(
            get: { skinBackupURL != nil },
            set: { if !$0 { skinBackupURL = nil } }
        )) {
            if let u = skinBackupURL { LogShareSheet(items: [u]) }
        }
        .fileImporter(isPresented: $showSkinBackupPicker,
                      allowedContentTypes: [.data, .json],
                      allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let u = urls.first else { return }
            let scoped = u.startAccessingSecurityScopedResource()
            switch SkinBackupService.restore(from: u) {
            case .success(let n):
                skinMessage = "已从备份恢复 \(n) 套已导入皮肤（含壁纸与盘面资源）"
                skinVersion += 1
            case .failure(let err):
                skinBackupAlert = err.localizedDescription
                showSkinBackupAlert = true
            }
            if scoped { u.stopAccessingSecurityScopedResource() }
        }
        .alert("皮肤备份", isPresented: $showSkinBackupAlert) {
            Button("好", role: .cancel) {}
        } message: {
            Text(skinBackupAlert)
        }
    }

    /// 【v2.18.71】导出已导入皮肤备份包，通过系统分享面板保存
    func exportSkinBackup() {
        switch SkinBackupService.exportBackup() {
        case .success(let r):
            skinBackupURL = r.url
            skinMessage = "已生成 \(r.skinCount) 套皮肤备份（\(r.sizeBytes / 1024) KB），请在分享面板选「存储到文件」"
        case .failure(let err):
            skinBackupAlert = err.localizedDescription
            showSkinBackupAlert = true
        }
    }

    /// v2.1.7：贴盘精细调节（对应换肤台 SLIDER_GROUPS 的外/内半径滑块）

    var dialFineTuneSection: some View {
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

    func tuneRow<C: View>(icon: String, title: String, @ViewBuilder control: () -> C) -> some View {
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

    var skinFoldSection: some View {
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

    var skinFoldSummary: String {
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

    var cuteSkinBlock: some View {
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

    var skyThemeBlock: some View {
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

    var webSkinImportSection: some View {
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

    var skyThemePicker: some View {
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

    func atmoCard(_ atmo: AtmosphereSkin) -> some View {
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

    func musicFaceCard(_ face: MusicFace) -> some View {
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

    func skinCard(_ skin: DialSkin) -> some View {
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

    func styleCard(_ style: DialStyle) -> some View {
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

    func styleGlyph(_ style: DialStyle, color: Color) -> some View {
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

}
