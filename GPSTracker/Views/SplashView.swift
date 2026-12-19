import SwiftUI
import AVFoundation

// MARK: - 诗词库

private struct Poem: Identifiable {
    let id = UUID()
    let lines: [String]
    let title: String
    let author: String
    let dynasty: String
}

private let poemLibrary: [Poem] = [
    Poem(lines: ["落霞与孤鹜齐飞", "秋水共长天一色"], title: "滕王阁序", author: "王勃", dynasty: "唐"),
    Poem(lines: ["人生若只如初见", "何事秋风悲画扇"], title: "木兰花·拟古决绝词柬友", author: "纳兰性德", dynasty: "清"),
    Poem(lines: ["大江东去", "浪淘尽千古风流人物"], title: "念奴娇·赤壁怀古", author: "苏轼", dynasty: "宋"),
    Poem(lines: ["明月几时有", "把酒问青天"], title: "水调歌头", author: "苏轼", dynasty: "宋"),
    Poem(lines: ["海上生明月", "天涯共此时"], title: "望月怀远", author: "张九龄", dynasty: "唐"),
    Poem(lines: ["星垂平野阔", "月涌大江流"], title: "旅夜书怀", author: "杜甫", dynasty: "唐"),
    Poem(lines: ["山随平野尽", "江入大荒流"], title: "渡荆门送别", author: "李白", dynasty: "唐"),
    Poem(lines: ["飘飘何所似", "天地一沙鸥"], title: "旅夜书怀", author: "杜甫", dynasty: "唐"),
    Poem(lines: ["行到水穷处", "坐看云起时"], title: "终南别业", author: "王维", dynasty: "唐"),
    Poem(lines: ["云青青兮欲雨", "水澹澹兮生烟"], title: "梦游天姥吟留别", author: "李白", dynasty: "唐"),
    Poem(lines: ["长风破浪会有时", "直挂云帆济沧海"], title: "行路难", author: "李白", dynasty: "唐"),
    Poem(lines: ["独立天地间", "清风洒兰雪"], title: "大雅久不作", author: "李白", dynasty: "唐"),
]

// MARK: - 配色（取自网页深色主题）

private let colBg1 = Color(red: 0x07/255, green: 0x08/255, blue: 0x0a/255)
private let colBg2 = Color(red: 0x10/255, green: 0x13/255, blue: 0x17/255)
private let colInk = Color(red: 0xec/255, green: 0xe5/255, blue: 0xd6/255)
private let colMuted = Color(red: 0x8a/255, green: 0x83/255, blue: 0x75/255)
private let colGold = Color(red: 0xc8/255, green: 0xa5/255, blue: 0x6d/255)
private let colSeal = Color(red: 0xc0/255, green: 0x39/255, blue: 0x2b/255)
private let colHill1 = Color(red: 0x23/255, green: 0x2b/255, blue: 0x3a/255)
private let colHill2 = Color(red: 0x14/255, green: 0x1a/255, blue: 0x26/255)

// MARK: - 开屏视图

struct SplashView: View {

    /// 点击进入回调
    var onEnter: () -> Void

    // 【v2.18.41】每日一诗：同一天固定一句，按日期做种子确定性选择
    @State private var poem: Poem = SplashView.poemForToday()
    @State private var dateText: String = ""
    @State private var progress: Double = 0
    @State private var contentOpacity: Double = 0
    @State private var hintOpacity: Double = 0
    @State private var isReading = false
    @State private var barWidth: CGFloat = 0

    private let synthesizer = AVSpeechSynthesizer()
    private let duration: Double = 3.0

    var body: some View {
        ZStack {
            // 全屏点击手势（跳过）：放最底层，不遮挡上面的"不再显示"按钮
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { enter() }
                .ignoresSafeArea()

            // 底色渐变
            LinearGradient(colors: [colBg1, colBg2],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            // 纸纹噪点（Canvas 画细噪点，模拟 feTurbulence 效果）
            Canvas { ctx, size in
                ctx.opacity = 0.05
                for _ in 0..<500 {
                    let x = Double.random(in: 0..<Double(size.width))
                    let y = Double.random(in: 0..<Double(size.height))
                    let r = Double.random(in: 0.4...1.5)
                    ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                             with: .color(.white))
                }
            }
            .ignoresSafeArea()

            // 远山轮廓
            GeometryReader { geo in
                VStack {
                    Spacer()
                    HillsShape()
                        .fill(colHill1)
                        .frame(height: geo.size.height * 0.18)
                        .opacity(0.7)
                    HillsShape()
                        .fill(colHill2)
                        .frame(height: geo.size.height * 0.12)
                        .opacity(0.8)
                        .offset(y: -geo.size.height * 0.08)
                }
            }
            .ignoresSafeArea()

            // 顶部：品牌 + 日期
            VStack {
                HStack {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(colGold)
                            .frame(width: 5, height: 5)
                        Text("诗 笺")
                            .font(.system(size: 14, weight: .light, design: .serif))
                            .tracking(4)
                            .foregroundColor(colGold)
                    }
                    Spacer()
                    Text(dateText)
                        .font(.system(size: 12, weight: .light, design: .serif))
                        .foregroundColor(colMuted)
                }
                .padding(.horizontal, 28)
                .padding(.top, 16)

                Spacer()

                // 诗词主体
                HStack(alignment: .center, spacing: 24) {
                    // 诗句（竖排右起）
                    VStack(spacing: 14) {
                        ForEach(Array(poem.lines.reversed().enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 26, weight: .medium, design: .serif))
                                .foregroundColor(colInk)
                                .tracking(2)
                                .shadow(color: colGold.opacity(0.15), radius: 8)
                        }
                    }

                    // 竖线分隔
                    Rectangle()
                        .fill(colGold.opacity(0.25))
                        .frame(width: 1, height: 90)

                    // 侧栏：朝代/标题/作者/印章
                    VStack(spacing: 10) {
                        Text(poem.dynasty)
                            .font(.system(size: 13, weight: .regular, design: .serif))
                            .foregroundColor(colGold)
                        Text(poem.title)
                            .font(.system(size: 12, weight: .regular, design: .serif))
                            .foregroundColor(colInk.opacity(0.8))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .frame(width: 50)
                        Text(poem.author)
                            .font(.system(size: 11, weight: .regular, design: .serif))
                            .foregroundColor(colMuted)
                        // 印章
                        Text("诗笺")
                            .font(.system(size: 10, weight: .bold, design: .serif))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(colSeal)
                            )
                    }
                }
                .opacity(contentOpacity)

                Spacer()

                // 底部：朗读按钮 + 提示 + 进度条
                VStack(spacing: 16) {
                    HStack(spacing: 14) {
                        Button {
                            toggleRead()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: isReading ? "speaker.wave.2.fill" : "speaker.wave.1")
                                    .font(.system(size: 12, weight: .semibold))
                                Text(isReading ? "朗读中" : "朗读")
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .foregroundColor(isReading ? colGold : colMuted)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(colInk.opacity(0.06))
                                    .overlay(Capsule().stroke(colGold.opacity(0.2), lineWidth: 0.6))
                            )
                        }
                        .buttonStyle(.plain)

                        // 提示
                        HStack(spacing: 6) {
                            Image(systemName: "hand.tap")
                                .font(.system(size: 11))
                                .foregroundColor(colGold)
                            Text("轻触屏幕，进入")
                                .font(.system(size: 12, weight: .light, design: .serif))
                                .foregroundColor(colMuted)
                        }
                        .opacity(hintOpacity)

                        // 【v2.18.41】不再显示开屏（记住选择）
                        Button {
                            SplashView.disableSplash()
                            enter()
                        } label: {
                            Text("今日起不再显示")
                                .font(.system(size: 10, weight: .light, design: .serif))
                                .foregroundColor(colMuted.opacity(0.8))
                                .underline()
                        }
                        .buttonStyle(.plain)
                        .opacity(hintOpacity)
                    }

                    // 进度条
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(colInk.opacity(0.08))
                                .frame(height: 2.5)
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(colGold.opacity(0.7))
                                .frame(width: geo.size.width * progress, height: 2.5)
                        }
                    }
                    .frame(height: 3)
                    .padding(.horizontal, 60)
                }
                .padding(.bottom, 40)
            }

        }
        .onAppear {
            startDateTimer()
            startAnimations()
            startProgress()
        }
        .onDisappear {
            stopReading()
        }
    }

    // MARK: - 每日一诗 / 展示控制

    private static let shownKey = "gpstracker.splash.shownDate"

    /// 同一天用日期做种子，固定选同一首诗
    private static func poemForToday() -> Poem {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        let seed = Int(f.string(from: Date())) ?? 0
        return poemLibrary[abs(seed) % poemLibrary.count]
    }

    /// 用户选择"不再显示"：关掉开屏开关并记住
    static func disableSplash() {
        AppSettings.shared.splashEnabled = false
    }

    /// 今天是否已展示过（一天只显示一次）
    static func shownToday() -> Bool {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        let today = f.string(from: Date())
        return UserDefaults.standard.string(forKey: shownKey) == today
    }

    private func markShownToday() {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        UserDefaults.standard.set(f.string(from: Date()), forKey: Self.shownKey)
    }

    // MARK: - 逻辑

    private func enter() {
        stopReading()
        markShownToday()
        onEnter()
    }

    private func startDateTimer() {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy·M·d EEEE"
        dateText = f.string(from: Date())
    }

    private func startAnimations() {
        withAnimation(.easeOut(duration: 0.8)) {
            contentOpacity = 1
        }
        withAnimation(.easeIn(duration: 0.5).delay(1.8)) {
            hintOpacity = 1
        }
    }

    private func startProgress() {
        let steps = 60
        let interval = duration / Double(steps)
        for i in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + interval * Double(i)) {
                progress = Double(i) / Double(steps)
                if i == steps {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        enter()
                    }
                }
            }
        }
    }

    // MARK: - 朗读

    private func toggleRead() {
        if isReading {
            stopReading()
        } else {
            startReading()
        }
    }

    private func startReading() {
        isReading = true
        let text = poem.lines.joined(separator: "，") + "。" + poem.title + " " + poem.author + " " + poem.dynasty
        let utt = AVSpeechUtterance(string: text)
        utt.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        utt.rate = 0.5
        utt.pitchMultiplier = 0.9
        synthesizer.speak(utt)
        // 朗读结束后重置状态
        DispatchQueue.main.asyncAfter(deadline: .now() + max(2, Double(text.count) * 0.3)) {
            isReading = false
        }
    }

    private func stopReading() {
        isReading = false
        synthesizer.stopSpeaking(at: .immediate)
    }
}

// MARK: - 远山形状

private struct HillsShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width
        let h = rect.height
        p.move(to: CGPoint(x: 0, y: h * 0.7))
        // 第一段山脊
        p.addCurve(to: CGPoint(x: w * 0.23, y: h * 0.58),
                   control1: CGPoint(x: w * 0.10, y: h * 0.62),
                   control2: CGPoint(x: w * 0.16, y: h * 0.55))
        p.addCurve(to: CGPoint(x: w * 0.42, y: h * 0.66),
                   control1: CGPoint(x: w * 0.30, y: h * 0.62),
                   control2: CGPoint(x: w * 0.36, y: h * 0.68))
        p.addCurve(to: CGPoint(x: w * 0.63, y: h * 0.54),
                   control1: CGPoint(x: w * 0.50, y: h * 0.64),
                   control2: CGPoint(x: w * 0.56, y: h * 0.50))
        p.addCurve(to: CGPoint(x: w * 0.80, y: h * 0.62),
                   control1: CGPoint(x: w * 0.72, y: h * 0.58),
                   control2: CGPoint(x: w * 0.76, y: h * 0.65))
        p.addCurve(to: CGPoint(x: w * 0.97, y: h * 0.58),
                   control1: CGPoint(x: w * 0.87, y: h * 0.60),
                   control2: CGPoint(x: w * 0.93, y: h * 0.56))
        p.addLine(to: CGPoint(x: w, y: h))
        p.addLine(to: CGPoint(x: 0, y: h))
        p.closeSubpath()
        return p
    }
}
