import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - v2.18.69 设置页按模块拆分（UI 与行为不变）
extension SettingsView {
    @ViewBuilder
    var settingsDisplay: some View {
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

    var focusDriveCard: some View {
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

    var driveAssistCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            // 【v2.18.70】原「特效总静默」升级为三档，简洁档即原静默；布局与仪表读数不受影响
            HStack {
                label("sparkles.rectangle.stack", "特效档位")
                Spacer()
                Text(["简洁", "标准", "全开"][min(max(settings.effectLevel, 0), 2)])
                    .font(.system(size: 10, weight: .semibold)).foregroundColor(Theme.cyan)
            }
            HStack(spacing: 6) {
                ForEach(["简洁", "标准", "全开"], id: \.self) { name in
                    let idx = ["简洁", "标准", "全开"].firstIndex(of: name) ?? 1
                    let selected = settings.effectLevel == idx
                    Button {
                        settings.effectLevel = idx
                    } label: {
                        Text(name)
                            .font(.system(size: 11, weight: selected ? .bold : .medium))
                            .foregroundColor(selected ? .black : Theme.text)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 8)
                                .fill(selected ? Theme.cyan : Color.white.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
                }
            }
            Text("简洁：关闭全部动态特效，只留静态皮肤与读数（原「特效总静默」）。标准（默认）：保留装饰、去重后的雨雪/天气、光环与起步/急刹/超速反馈，去掉与光环重复的车速流光和泛光。全开：恢复流光与满密度粒子。开启「流畅模式」时标准档自动降到 12fps、粒子减半")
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

    @ViewBuilder
    var settingsStyleMap: some View {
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

    var mapTypeHint: String {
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
    var puckIconSection: some View {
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
    var settingsCruise: some View {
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
}
