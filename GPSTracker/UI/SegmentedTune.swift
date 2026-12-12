import SwiftUI

/// 【v2.17.2】自绘分段控件：替代系统 segmented Picker，点击绝对可靠。
/// 系统 Picker 在某些布局（ScrollView + overlay 描边 + ViewBuilder）下点击会被吞，
/// 自绘版用 Button 逐段实现，配合 .allowsHitTesting 确保每一段都能响应。
struct SegmentedTune<T: Hashable>: View {
    let options: [(label: String, value: T)]
    @Binding var selection: T
    var width: CGFloat = 220

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.indices), id: \.self) { i in
                let opt = options[i]
                Button {
                    selection = opt.value
                } label: {
                    Text(opt.label)
                        .font(.system(size: 10.5, weight: selection == opt.value ? .bold : .medium))
                        .foregroundColor(selection == opt.value ? .white : Theme.textDim)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .background(selection == opt.value ? Theme.cyan.opacity(0.32) : Color.white.opacity(0.05))
                }
                .buttonStyle(.plain)
                .contentShape(Rectangle())
            }
        }
        .frame(width: width, height: 28)
        .background(Color.black.opacity(0.25))
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.stroke, lineWidth: 1))
        .allowsHitTesting(true)
    }
}
