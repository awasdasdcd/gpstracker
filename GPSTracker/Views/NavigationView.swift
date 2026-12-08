import SwiftUI
import UIKit
import CoreLocation

/// 导航页：搜索目的地 -> 高德算路 -> 官方导航视图（自带红绿灯倒计时/车道级/路口放大）
struct NaviPageView: View {

    @EnvironmentObject var loc: LocationService
    @Environment(\.dismiss) private var dismiss

    @ObservedObject private var navi = NavigationService.shared
    @ObservedObject private var favorites = FavoritePlaces.shared
    @State private var keyword = ""
    @State private var toastText: String = ""

    var body: some View {
        ZStack {
            Theme.bgDeep.ignoresSafeArea()

            content

            if navi.phase == .navigating {
                // HUD 由 RootView 统一显示（导航画面已嵌入车速表界面）
                content
            } else {
                VStack(spacing: 0) {
                    topBar
                    Spacer(minLength: 0)
                }
            }

            // 操作提示（保存到家/公司/常用等）
            if !toastText.isEmpty {
                VStack {
                    Spacer()
                    Text(toastText)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Color.black.opacity(0.82)))
                        .padding(.bottom, 40)
                }
                .allowsHitTesting(false)
            }
        }
        .onAppear { navi.configure() }
    }

    // MARK: - 导航中 HUD（当前道路 + 剩余 + 车道条）

    private var naviOverlay: some View {
        VStack(spacing: 0) {
            // 顶部：当前道路 / 剩余里程 / 剩余红绿灯数
            HStack(alignment: .center, spacing: 11) {
                Button {
                    navi.stopNavi()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    Text(navi.currentRoad.isEmpty ? "行驶中" : navi.currentRoad)
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    HStack(spacing: 11) {
                        Label(navi.naviRemainText,
                              systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                        Label(navi.naviTimeText, systemImage: "clock")
                        if navi.remainLightCount > 0 {
                            Label("\(navi.remainLightCount)", systemImage: "trafficlight")
                        }
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(Theme.textDim)
                    .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.black.opacity(0.62))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    )
            )
            .padding(.horizontal, 16)
            .padding(.top, 10)

            Spacer(minLength: 0)

            // 车道级引导
            if navi.laneVisible, !navi.laneBack.isEmpty {
                LaneGuideBar(back: navi.laneBack, select: navi.laneSelect)
                    .padding(.bottom, 12)
            }

            // 结束导航
            HStack {
                Spacer()
                Button {
                    navi.stopNavi()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "xmark.octagon.fill")
                        Text("结束导航")
                            .font(.system(size: 14, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.red.opacity(0.92)))
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 26)
        }
    }

    // MARK: - 主体

    @ViewBuilder
    private var content: some View {
        if navi.phase == .navigating {
            // 导航视图现在由 RootView 承载（嵌在车速表界面里），
            // 这里只显示提示并自动收起，避免同一个 UIView 被两处承载导致冲突。
            VStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 40))
                    .foregroundColor(Theme.green)
                Text("导航已开始")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                Text("正在返回车速表界面…")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textDim)
            }
        } else {
            searchPanel
        }
    }

    private var searchPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            searchBar

            shortcutsBar

            if navi.phase == .ready {
                routeCard
            }

            if navi.phase == .calculating {
                HStack(spacing: 10) {
                    ProgressView().tint(Theme.cyan)
                    Text("正在规划路线…")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textDim)
                    Spacer()
                }
                .padding(.horizontal, 4)
            }

            if !navi.errorText.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(Theme.orange)
                        .font(.system(size: 13, weight: .bold))
                    Text(navi.errorText)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.orange.opacity(0.14)))
            }

            if !navi.results.isEmpty {
                resultList
            }

            Spacer(minLength: 0)

            Text("目的地搜索由天地图提供，导航与红绿灯由高德提供\n倒计时仅在支持的路口显示")
                .font(.system(size: 10.5))
                .foregroundColor(Theme.textFaint)
                .lineSpacing(3)
        }
        .padding(.horizontal, 18)
        .padding(.top, 76)
        .padding(.bottom, 24)
    }

    /// 常用地点快捷栏：家 / 公司 / 常用。点按直接算路，长按用当前搜索结果或定位重新设置。
    private var shortcutsBar: some View {
        HStack(spacing: 10) {
            ForEach(FavoritePlaces.Slot.allCases) { slot in
                let place = favorites.place(for: slot)
                Button {
                    routeToFavorite(slot)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: slot.icon)
                            .font(.system(size: 13, weight: .bold))
                        Text(place?.name ?? slot.title)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundColor(place == nil ? Theme.textDim : .white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 11)
                        .fill(place == nil ? Color.white.opacity(0.06) : Theme.cyan.opacity(0.16)))
                    .overlay(RoundedRectangle(cornerRadius: 11)
                        .stroke(place == nil ? Theme.stroke : Theme.cyan.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.6).onEnded { _ in
                        beginAssign(slot)
                    }
                )
            }
        }
    }

    /// 点快捷地点：有坐标直接算路；没设置则提示长按设置
    private func routeToFavorite(_ slot: FavoritePlaces.Slot) {
        guard let poi = favorites.poi(for: slot) else {
            showToast("长按「\(slot.title)」可设置为常用地点")
            return
        }
        guard loc.hasFix else {
            navi.errorText = "还没拿到定位，稍等几秒再试"
            return
        }
        let from = CLLocationCoordinate2D(latitude: loc.latitude, longitude: loc.longitude)
        navi.calculateRoute(from: from, to: poi)
    }

    /// 长按槽位：若已有搜索结果，把最近一个结果设为该地点；否则提示先搜索
    private func beginAssign(_ slot: FavoritePlaces.Slot) {
        if let poi = navi.results.first {
            favorites.set(poi, for: slot)
            showToast("已设为「\(slot.title)」：\(poi.name)")
        } else if loc.hasFix {
            // 没有搜索结果时，把当前定位设为该地点
            favorites.setCurrentLocation(lat: loc.latitude, lng: loc.longitude,
                                         address: "", for: slot)
            showToast("已把当前位置设为「\(slot.title)」")
        } else {
            showToast("先搜索地点，再长按「\(slot.title)」保存")
        }
    }

    private func showToast(_ text: String) {
        toastText = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            guard self?.toastText == text else { return }
            self?.toastText = ""
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Theme.textDim)

            TextField("输入目的地，如 天安门", text: $keyword)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.search)
                .onSubmit { doSearch() }

            if !keyword.isEmpty {
                Button {
                    keyword = ""
                    navi.clearResults()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Theme.textFaint)
                }
                .buttonStyle(.plain)
            }

            Button {
                doSearch()
            } label: {
                Text("搜索")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Theme.cyan))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.stroke, lineWidth: 1))
    }

    private var resultList: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(navi.results) { poi in
                    Button {
                        startRoute(to: poi)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.system(size: 20))
                                .foregroundColor(Theme.cyan)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(poi.name)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                if !poi.address.isEmpty {
                                    Text(poi.address)
                                        .font(.system(size: 11))
                                        .foregroundColor(Theme.textFaint)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Theme.textFaint)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.45)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxHeight: 340)
    }

    private var routeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "flag.checkered")
                    .foregroundColor(Theme.green)
                Text(navi.destName)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }

            HStack(spacing: 18) {
                Label(navi.routeDistanceText, systemImage: "road.lanes")
                Label(navi.routeTimeText, systemImage: "clock")
            }
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundColor(Theme.textDim)

            Button {
                navi.startNavi()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "location.north.fill")
                    Text("开始导航")
                        .font(.system(size: 15, weight: .heavy))
                }
                .foregroundColor(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(RoundedRectangle(cornerRadius: 13)
                    .fill(LinearGradient(colors: [Theme.cyan, Theme.blue],
                                         startPoint: .leading, endPoint: .trailing)))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.cyan.opacity(0.35), lineWidth: 1))
    }

    private var topBar: some View {
        HStack {
            Button {
                navi.reset()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.black.opacity(0.55)))
            }
            .buttonStyle(.plain)

            Spacer()

            Text(navi.phase == .navigating ? "导航中" : "驾车导航")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.9))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.black.opacity(0.55)))

            Spacer()

            Color.clear.frame(width: 34, height: 34)
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
    }

    // MARK: - 动作

    private func doSearch() {
        let center: CLLocationCoordinate2D? = loc.hasFix
            ? CLLocationCoordinate2D(latitude: loc.latitude, longitude: loc.longitude)
            : nil
        navi.search(keyword: keyword, near: center)
    }

    private func startRoute(to poi: POIItem) {
        guard loc.hasFix else {
            navi.errorText = "还没拿到定位，稍等几秒再试"
            return
        }
        let from = CLLocationCoordinate2D(latitude: loc.latitude, longitude: loc.longitude)
        navi.calculateRoute(from: from, to: poi)
    }
}

/// 承载高德官方导航视图
struct DriveHost: UIViewRepresentable {
    let view: UIView

    func makeUIView(context: Context) -> UIView {
        view.backgroundColor = .black
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if let superview = uiView.superview, uiView.frame != superview.bounds {
            uiView.frame = superview.bounds
        }
    }
}
