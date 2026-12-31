import SwiftUI

/// 【v2.18.66】主盘页快捷换肤面板（点按进入，替代 v2.18.65 误触频发的左右快滑换盘面）：
/// 精选 6 套驾驶友好内置皮肤 + 4 款常用盘面，点选立即生效；
/// 完整 47+ 套皮肤、zip 导入、自定义颜色仍在「设置 → 皮肤与主题」。
struct QuickSkinSheet: View {
    @EnvironmentObject var settings: AppSettings
    var onClose: () -> Void

    /// 驾驶场景最常用 6 套：驾驶专用三档 + 经典青蓝/暖金 + 赛道碳纤
    private let featuredKeys: [String] = [
        "info_first", "sunlight", "night", "cyber", "classic", "set_carbon"
    ]
    private let quickStyles: [DialStyle] = [.classic, .radar, .hud, .dual]

    private var featured: [SkinPreset] {
        featuredKeys.compactMap { SkinLibrary.preset(forKey: $0) }
    }

    var body: some View {
        GeometryReader { geo in
            let cardW = min(geo.size.width - 28, 430)
            ZStack {
                // 背景遮罩：点空白关闭，不拦截主盘交互之外的按钮
                Color.black.opacity(0.52)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onClose)

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "paintbrush.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Theme.cyan)
                        Text("快捷换肤")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                        Button(action: onClose) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 18))
                                .foregroundColor(.white.opacity(0.65))
                        }
                        .buttonStyle(.plain)
                    }

                    Text("点选立即生效 · 更多皮肤与自定义在设置 → 皮肤与主题")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.textDim)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                              spacing: 10) {
                        ForEach(featured) { p in
                            skinCell(p)
                        }
                    }

                    Divider().background(Theme.stroke)

                    Text("盘面形态")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.textDim)
                    HStack(spacing: 6) {
                        ForEach(quickStyles) { ds in
                            let selected = settings.dialStyle == ds
                            Button {
                                settings.dialStyle = ds
                            } label: {
                                Text(ds.name)
                                    .font(.system(size: 11, weight: selected ? .bold : .medium))
                                    .foregroundColor(selected ? .black : Theme.text)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 9)
                                        .fill(selected ? Theme.cyan : Color.white.opacity(0.07)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
                .frame(width: cardW)
                .background(RoundedRectangle(cornerRadius: 18)
                    .fill(Color(red: 0.07, green: 0.10, blue: 0.13).opacity(0.96)))
                .overlay(RoundedRectangle(cornerRadius: 18)
                    .stroke(Theme.cyan.opacity(0.28), lineWidth: 1))
                .shadow(color: .black.opacity(0.55), radius: 18, y: 6)
                .position(x: geo.size.width * 0.5,
                          y: min(geo.size.height * 0.5, max(220, geo.size.height - 260)))
            }
        }
    }

    private func skinCell(_ p: SkinPreset) -> some View {
        let selected = CustomSkinManager.shared.sourceURL == "内置·\(p.key)"
        return Button {
            CustomSkinManager.shared.apply(preset: p)
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [SafeColor.make(p.washTop, fallback: .black),
                                     SafeColor.make(p.washBottom, fallback: Theme.cyan)],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 50, height: 50)
                    Circle()
                        .stroke(SafeColor.make(p.accent, fallback: Theme.cyan), lineWidth: 2.5)
                        .frame(width: 42, height: 42)
                    Text("88")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundColor(SafeColor.make(p.bigNum, fallback: .white))
                }
                Text(p.name)
                    .font(.system(size: 9, weight: selected ? .bold : .medium))
                    .foregroundColor(selected ? Theme.cyan : Theme.textDim)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10)
                .fill(selected ? Theme.cyan.opacity(0.13) : Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .stroke(selected ? Theme.cyan.opacity(0.65) : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
