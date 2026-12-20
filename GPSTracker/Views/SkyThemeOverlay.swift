//
//  SkyThemeOverlay.swift
//  GPSTracker
//
//  【v2.18.43】六时段山水天空叠加层：
//  在地图顶部渲染一条水墨山水横幅（天空+山顶），向下用渐变淡出，
//  让下半屏路网清晰透出，观感接近高德车机导航的时段天空盒。
//  纯视觉层，allowsHitTesting(false)，不遮挡车标/速度卡/音乐盘任何交互。
//

import SwiftUI

struct SkyThemeOverlay: View {
    @ObservedObject private var sky = SkyThemeService.shared
    /// 【v2.18.45】天空强度：0=淡雅(默认,不挡POI) 1=标准 2=浓郁
    @ObservedObject private var settings = AppSettings.shared
    /// 顶部起始偏移（避开状态栏区域）
    var topInset: CGFloat = 0

    /// 强度对应的带高比例 / 遮罩淡出曲线 / 整体不透明度
    /// 淡雅档：只占顶部约 26%，48% 处就降到 20%、68% 归零——中部 POI 完全清晰。
    private var bandRatio: CGFloat {
        switch settings.skyThemeIntensity {
        case 2: return 0.42        // 浓郁：接近原效果
        case 1: return 0.32        // 标准
        default: return 0.26       // 淡雅（默认）
        }
    }
    private var imageOpacity: Double {
        switch settings.skyThemeIntensity {
        case 2: return 0.85
        case 1: return 0.74
        default: return 0.66
        }
    }
    /// 【v2.18.46】卡通天空专用：云朵集中在顶部，40% 处降到 0.35、65% 归零，仍不压 POI
    private var cuteMaskStops: [Gradient.Stop] {
        [
            .init(color: .black.opacity(1.0), location: 0.0),
            .init(color: .black.opacity(0.85), location: 0.28),
            .init(color: .black.opacity(0.35), location: 0.48),
            .init(color: .black.opacity(0.0),  location: 0.68)
        ]
    }
    private var cuteOpacity: Double { 0.82 }

    private var maskStops: [Gradient.Stop] {
        switch settings.skyThemeIntensity {
        case 2:  // 浓郁：顶部满 → 45% 仍 0.85 → 72% 0.5 → 底 0
            return [
                .init(color: .black.opacity(1.0), location: 0.0),
                .init(color: .black.opacity(0.85), location: 0.45),
                .init(color: .black.opacity(0.5),  location: 0.72),
                .init(color: .black.opacity(0.0),  location: 1.0)
            ]
        case 1:  // 标准：顶部满 → 35% 0.8 → 58% 0.32 → 80% 0
            return [
                .init(color: .black.opacity(1.0), location: 0.0),
                .init(color: .black.opacity(0.8),  location: 0.35),
                .init(color: .black.opacity(0.32), location: 0.58),
                .init(color: .black.opacity(0.0),  location: 0.80)
            ]
        default: // 淡雅：顶部 0.92 → 25% 0.6 → 48% 0.18 → 68% 0（快速淡出，不压 POI）
            return [
                .init(color: .black.opacity(0.92), location: 0.0),
                .init(color: .black.opacity(0.6),  location: 0.25),
                .init(color: .black.opacity(0.18), location: 0.48),
                .init(color: .black.opacity(0.0),  location: 0.68)
            ]
        }
    }

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let bandH = H * bandRatio
            let period = sky.effectivePeriod

            // 【v2.18.50】卡通皮肤：用原创卡通云图（白天/夜间）+ 主题色调，其余用六时段山水
            let cuteOn = settings.cuteSkinEnabled
            let img = cuteOn ? SkyThemeService.cuteImage(for: period) : SkyThemeService.image(for: period)
            let skyTint = cuteOn ? settings.cuteSkinStyle.skyTint : Color.white

            VStack(spacing: 0) {
                if let img = img {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: W, height: bandH)
                        .clipped()
                        .colorMultiply(skyTint)
                        // 垂直渐变遮罩：顶部显示 → 快速淡出，山峰/云朵自然融进路网、不挡 POI
                        .mask(
                            LinearGradient(stops: cuteOn ? cuteMaskStops : maskStops,
                                           startPoint: .top, endPoint: .bottom)
                        )
                        .opacity(cuteOn ? cuteOpacity : imageOpacity)
                }
                Spacer(minLength: 0)
            }
            .frame(width: W, height: H, alignment: .top)
            .padding(.top, topInset)
        }
        .allowsHitTesting(false)
        .onAppear { sky.startTicking() }
    }
}
