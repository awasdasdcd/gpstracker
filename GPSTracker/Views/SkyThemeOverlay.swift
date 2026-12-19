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
    /// 叠加层高度占屏幕比例（横屏车机建议 0.38~0.46）
    var heightRatio: CGFloat = 0.42
    /// 顶部起始偏移（避开状态栏区域）
    var topInset: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let bandH = H * heightRatio
            let period = sky.effectivePeriod

            VStack(spacing: 0) {
                if let img = SkyThemeService.image(for: period) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: W, height: bandH)
                        .clipped()
                        // 垂直渐变遮罩：顶部完全显示 → 下缘淡出，山峰自然融进路网
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .black.opacity(1.0), location: 0.0),
                                    .init(color: .black.opacity(0.95), location: 0.45),
                                    .init(color: .black.opacity(0.55), location: 0.72),
                                    .init(color: .black.opacity(0.0), location: 1.0)
                                ],
                                startPoint: .top, endPoint: .bottom
                            )
                        )
                        // 轻微降低不透明度，让底图路网隐约透出，不喧宾夺主
                        .opacity(0.88)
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
