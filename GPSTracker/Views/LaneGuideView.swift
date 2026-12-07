import SwiftUI

/// 车道级引导条
///
/// 数据来自高德 `showLaneBackInfo:laneSelectInfo:`：
/// - laneBack  "1|0|0|4"   → 每个车道的转向类型
/// - laneSelect "255|0|0|0" → 255 表示该车道不可走，其它值表示可走
///
/// 这里不用 `CreateLaneInfoImageWithLaneInfo()`（C 函数，符号不存在时无法降级），
/// 而是自己解析字符串绘制，保证任何情况下都能显示或安全隐藏。
struct LaneGuideBar: View {

    let back: String
    let select: String

    private struct LaneItem: Identifiable {
        let id: Int
        let type: Int
        let usable: Bool
    }

    private var lanes: [LaneItem] {
        let b = back.split(separator: "|").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard !b.isEmpty else { return [] }
        let s = select.split(separator: "|").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        return b.enumerated().map { idx, type in
            // laneSelect 缺失时默认视为可走，避免整条车道被误判成灰色
            let usable = idx < s.count ? (s[idx] != 255) : true
            return LaneItem(id: idx, type: type, usable: usable)
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(lanes) { lane in
                LaneCell(type: lane.type, usable: lane.usable)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.62))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }
}

// MARK: - 单个车道格

private struct LaneCell: View {
    let type: Int
    let usable: Bool

    private var dirs: [LaneDir] { LaneDir.parse(type) }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(usable ? Theme.cyan.opacity(0.16) : Color.white.opacity(0.05))
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(usable ? Theme.cyan.opacity(0.62) : Color.white.opacity(0.12),
                        lineWidth: 1)

            HStack(spacing: 0.5) {
                ForEach(dirs.indices, id: \.self) { i in
                    Image(systemName: dirs[i].symbol)
                        .font(.system(size: dirs.count > 1 ? 8.5 : 14,
                                      weight: .bold))
                        .foregroundColor(usable ? Theme.cyan : Color.white.opacity(0.34))
                }
            }
        }
        .frame(width: 26, height: 40)
    }
}

// MARK: - 车道方向

private enum LaneDir: Hashable {
    case up
    case left
    case right
    case uturnLeft
    case uturnRight
    case bus
    case variable

    var symbol: String {
        switch self {
        case .up:         return "arrow.up"
        case .left:       return "arrow.turn.up.left"
        case .right:      return "arrow.turn.up.right"
        case .uturnLeft:  return "arrow.uturn.left"
        case .uturnRight: return "arrow.uturn.right"
        case .bus:        return "bus.fill"
        case .variable:   return "arrow.left.arrow.right"
        }
    }

    /// 高德车道类型码 → 方向组合
    static func parse(_ type: Int) -> [LaneDir] {
        switch type {
        case 0:  return [.up]
        case 1:  return [.left]
        case 2:  return [.left, .up]
        case 3:  return [.right]
        case 4:  return [.up, .right]
        case 5:  return [.uturnLeft]
        case 6:  return [.left, .right]
        case 7:  return [.left, .up, .right]
        case 8:  return [.uturnRight]
        case 9:  return [.up, .uturnLeft]
        case 10: return [.up, .uturnRight]
        case 11: return [.left, .uturnLeft]
        case 12: return [.right, .uturnRight]
        case 13: return [.up]
        case 14: return [.left, .uturnLeft]
        case 16: return [.left, .up, .uturnLeft]
        case 17: return [.right, .uturnLeft]
        case 18: return [.left, .uturnLeft, .right]
        case 19: return [.up, .right, .uturnLeft]
        case 20: return [.left, .uturnRight]
        case 21: return [.bus]
        case 23: return [.variable]
        default: return [.up]
        }
    }
}
