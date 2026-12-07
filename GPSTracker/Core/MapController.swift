import Foundation
import Combine
import SwiftUI

/// 地图指令中心：缩放 / 回中。View 层点按钮，MapRepresentable 消费。
final class MapController: ObservableObject {

    static let shared = MapController()

    @Published private(set) var command = MapCommand()
    @Published private(set) var zoomLevel: Double = MapRepresentable.defaultDistance

    private var tick = 0

    private init() {}

    private func fire(_ action: MapAction) {
        tick += 1
        command = MapCommand.make(action, tick: tick)
    }

    func zoomIn()  { fire(.zoomIn) }
    func zoomOut() { fire(.zoomOut) }
    func recenter() { fire(.recenter) }

    /// 由地图回调：记录当前视距，供按钮显示
    func syncDistance(_ d: Double) {
        guard abs(d - zoomLevel) > 4 else { return }
        zoomLevel = d
    }
}

/// 悬浮缩放控件：＋ / － / 回中
struct MapZoomControls: View {

    @ObservedObject private var ctl = MapController.shared

    var compact: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            button("plus", size: compact ? 34 : 38) { ctl.zoomIn() }
            divider
            button("minus", size: compact ? 34 : 38) { ctl.zoomOut() }
            divider
            button("location.fill", size: compact ? 34 : 38, tint: Theme.cyan) { ctl.recenter() }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.10))
            .frame(height: 1)
            .padding(.horizontal, 6)
    }

    private func button(_ icon: String, size: CGFloat, tint: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.40, weight: .semibold))
                .foregroundColor(tint.opacity(0.92))
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
