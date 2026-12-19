import Foundation
import Combine
import SwiftUI

/// 地图指令中心：缩放 / 回中。View 层点按钮，MapRepresentable 消费。
final class MapController: ObservableObject {

    static let shared = MapController()

    @Published private(set) var command = MapCommand()
    @Published private(set) var zoomLevel: Double = MapRepresentable.defaultDistance
    /// 【v2.18.38】地图俯角（cameraDegree，0~70）。车机风下由 +/− 按钮调节，持久化。
    /// 【v2.18.42】默认俯角 58→62：3D 立体楼更贴地、更有纵深感。
    @Published private(set) var cameraTilt: Float = 62 {
        didSet { UserDefaults.standard.set(cameraTilt, forKey: "carv2.map.tilt") }
    }

    private var tick = 0

    private init() {
        let ud = UserDefaults.standard
        if ud.object(forKey: "carv2.map.tilt") != nil {
            let v = ud.float(forKey: "carv2.map.tilt")
            cameraTilt = min(70, max(0, v))
        }
        // 【v2.18.42】仅把"从未手动调过、仍是出厂默认 58"的老用户提升到新默认 62；
        // 用户手动调过的值（≠58）保留，尊重个性化。
        if cameraTilt == 58 { cameraTilt = 62 }
    }

    /// 调节俯角，步长 5°，钳制到 0~70
    func adjustTilt(_ delta: Float) {
        let v = (cameraTilt + delta).rounded()
        cameraTilt = min(70, max(0, v))
    }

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
///
/// 注意：以前这里是一个 VStack + 一块通栏背景，里面的分隔线用了不限宽的 `Rectangle()`，
/// 结果 VStack 被撑到满屏宽，背景 RoundedRectangle 也跟着拉成一条横跨全屏的横幅。
/// 现在改成三个独立的圆形玻璃钮，容器本身没有背景，宽度只由按钮决定。
struct MapZoomControls: View {

    @ObservedObject private var ctl = MapController.shared

    var compact: Bool = false

    private var d: CGFloat { compact ? 32 : 36 }

    var body: some View {
        VStack(spacing: compact ? 7 : 9) {
            circleButton("plus", tint: .white) { ctl.zoomIn() }
            circleButton("minus", tint: .white) { ctl.zoomOut() }
            circleButton("location.fill", tint: Theme.cyan) { ctl.recenter() }
        }
        .fixedSize()
    }

    private func circleButton(_ icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Color.black.opacity(0.50))
                Circle()
                    .stroke(Color.white.opacity(0.15), lineWidth: 0.8)
                Image(systemName: icon)
                    .font(.system(size: d * 0.42, weight: .semibold))
                    .foregroundColor(tint.opacity(0.92))
            }
            .frame(width: d, height: d)
            .shadow(color: .black.opacity(0.45), radius: 5, y: 2)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}
