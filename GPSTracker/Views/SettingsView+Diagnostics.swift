import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - v2.18.69 设置页按模块拆分（UI 与行为不变）
extension SettingsView {
    /// 【v2.18.60】「高级与诊断」折叠抽屉：默认收起，收纳高德采集与诊断信息
    var advancedFoldSection: some View {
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

    var gaoDeDataSection: some View {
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

    var diagnosticsSection: some View {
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

    var permissionDiagnosticsSection: some View {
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

    var maskedKey: String {
        let k = AppConfig.amapKey
        guard k.count > 10 else { return k }
        return String(k.prefix(6)) + "…" + String(k.suffix(4))
    }

    /// 道路名：优先高德 SDK 匹配结果，其次系统地理编码反查（巡航模式未必回调道路名）
    static func roadText(cruise: CruiseService, road: RoadService) -> String {
        if !cruise.currentRoad.isEmpty { return cruise.currentRoad }
        if !road.roadName.isEmpty { return road.roadName }
        return "等待定位"
    }

    /// 天气更新时间（本地时区 HH:mm）
    static func timeText(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    /// 氛围皮肤预览卡

    var settingsSystem: some View {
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

}
