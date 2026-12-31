import SwiftUI

/// 【v2.18.66 / v2.18.67】主盘页快捷换肤面板（点按进入，替代 v2.18.65 误触频发的左右快滑换盘面）：
/// 优先展示用户已导入的 zip 皮肤包（按导入时间倒序、横向滑动选择、长按删除），
/// 再给 6 套内置驾驶精选与 4 款常用盘面；点选立即生效。
/// 完整 47+ 套皮肤库、zip 导入、自定义颜色仍在「设置 → 皮肤与主题」。
struct QuickSkinSheet: View {
    @EnvironmentObject var settings: AppSettings
    @ObservedObject private var skinMgr = CustomSkinManager.shared
    @State private var deleteTarget: CustomSkinManager.ImportedSkin? = nil
    var onClose: () -> Void

    /// 驾驶场景最常用 6 套内置：驾驶专用三档 + 经典青蓝/暖金 + 赛道碳纤
    private let featuredKeys: [String] = [
        "info_first", "sunlight", "night", "cyber", "classic", "set_carbon"
    ]
    private let quickStyles: [DialStyle] = [.classic, .radar, .hud, .dual]

    private var featured: [SkinPreset] {
        featuredKeys.compactMap { SkinLibrary.preset(forKey: $0) }
    }
    /// 按导入时间降序，最新导入排最前
    private var sortedImported: [CustomSkinManager.ImportedSkin] {
        skinMgr.importedSkins.sorted { $0.importedAt > $1.importedAt }
    }

    var body: some View {
        GeometryReader { geo in
            let cardW = min(geo.size.width - 28, 440)
            let maxH = min(geo.size.height - 44, 560)

            ZStack {
                // 背景遮罩：点空白关闭
                Color.black.opacity(0.52)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onClose)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 11) {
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

                        // MARK: 已导入皮肤（横向滑动选择，长按删除）
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.down.on.square.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(Theme.cyan)
                            Text("已导入皮肤 · \(sortedImported.count) 套")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                            Spacer()
                            if !sortedImported.isEmpty {
                                Text("左右滑动 · 长按删除")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(Theme.textFaint)
                            }
                        }

                        if sortedImported.isEmpty {
                            Text("还没有导入的皮肤 · 把 zip 皮肤包放进「皮肤包」文件夹，或到设置 → 皮肤与主题导入，这里会自动出现")
                                .font(.system(size: 10))
                                .foregroundColor(Theme.textFaint)
                                .padding(.vertical, 6)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(sortedImported) { entry in
                                        importedCell(entry)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }

                        Divider().background(Theme.stroke)

                        // MARK: 内置精选
                        Text("内置精选")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Theme.textDim)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                                  spacing: 9) {
                            ForEach(featured) { p in
                                skinCell(p)
                            }
                        }

                        Divider().background(Theme.stroke)

                        // MARK: 盘面形态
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
                }
                .frame(width: cardW, maxHeight: maxH)
                .background(RoundedRectangle(cornerRadius: 18)
                    .fill(Color(red: 0.07, green: 0.10, blue: 0.13).opacity(0.96)))
                .overlay(RoundedRectangle(cornerRadius: 18)
                    .stroke(Theme.cyan.opacity(0.28), lineWidth: 1))
                .shadow(color: .black.opacity(0.55), radius: 18, y: 6)
                .position(x: geo.size.width * 0.5, y: geo.size.height * 0.5)
            }
        }
        .alert(item: $deleteTarget) { entry in
            Alert(
                title: Text("删除已导入皮肤"),
                message: Text("「\(entry.name)」将从快捷换肤与皮肤库移除，不影响当前正在使用的皮肤"),
                primaryButton: .destructive(Text("删除")) {
                    skinMgr.deleteImported(entry)
                },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    /// 已导入皮肤卡片：点选立即套用，长按 0.5 秒弹出删除确认
    private func importedCell(_ entry: CustomSkinManager.ImportedSkin) -> some View {
        let s = entry.skin
        let selected = skinMgr.sourceURL == entry.source
        return VStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(LinearGradient(
                        colors: [SafeColor.make(s.wash.first, fallback: .black),
                                 SafeColor.make(s.wash.last, fallback: Theme.cyan)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 48, height: 48)
                if let wp = SkinWallpaper.image(named: s.wallpaper) {
                    Image(uiImage: wp)
                        .resizable().scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(Circle())
                }
                Circle()
                    .stroke(SafeColor.make(s.accent, fallback: Theme.cyan), lineWidth: 2.2)
                    .frame(width: 42, height: 42)
                Text("88")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(SafeColor.make(s.dialBig, fallback: .white))
            }
            Text(entry.name)
                .font(.system(size: 9, weight: selected ? .bold : .medium))
                .foregroundColor(selected ? Theme.cyan : Theme.textDim)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 72)
        }
        .padding(.vertical, 6)
        .frame(width: 78)
        .background(RoundedRectangle(cornerRadius: 10)
            .fill(selected ? Theme.cyan.opacity(0.13) : Color.white.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(selected ? Theme.cyan.opacity(0.65) : Color.clear, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onTapGesture {
            skinMgr.applyImported(entry)
        }
        .onLongPressGesture(minimumDuration: 0.5) {
            deleteTarget = entry
        }
    }

    /// 内置精选卡片
    private func skinCell(_ p: SkinPreset) -> some View {
        let selected = skinMgr.sourceURL == "内置·\(p.key)"
        return Button {
            skinMgr.apply(preset: p)
        } label: {
            VStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(
                            colors: [SafeColor.make(p.washTop, fallback: .black),
                                     SafeColor.make(p.washBottom, fallback: Theme.cyan)],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 48, height: 48)
                    if let wp = SkinWallpaper.image(named: p.wallpaper) {
                        Image(uiImage: wp)
                            .resizable().scaledToFill()
                            .frame(width: 48, height: 48)
                            .clipShape(Circle())
                    }
                    Circle()
                        .stroke(SafeColor.make(p.accent, fallback: Theme.cyan), lineWidth: 2.2)
                        .frame(width: 42, height: 42)
                    Text("88")
                        .font(.system(size: 14, weight: .heavy))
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
