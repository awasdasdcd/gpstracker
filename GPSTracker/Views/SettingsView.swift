import SwiftUI

struct SettingsView: View {

    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var loc: LocationService
    @EnvironmentObject var stats: MotionStats
    @EnvironmentObject var cruise: CruiseService
    @ObservedObject private var music = NowPlayingService.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {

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

                    HStack {
                        label("sun.max.fill", "屏幕常亮")
                        Spacer()
                        Toggle("", isOn: $settings.keepAwake)
                            .labelsHidden()
                            .tint(Theme.cyan)
                    }
                }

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
                }

                section("后台音乐") {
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

                Text("仪表盘 + 系统地图 + 高德智能巡航，无导航、无广告。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textFaint)
                    .padding(.top, 4)
            }
            .padding(18)
            .padding(.bottom, 74)
            .frame(maxWidth: 620)
        }
        .background(Color.black.opacity(0.55).ignoresSafeArea())
    }

    private var maskedKey: String {
        let k = AppConfig.amapKey
        guard k.count > 10 else { return k }
        return String(k.prefix(6)) + "…" + String(k.suffix(4))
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
