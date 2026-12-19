//
//  PetBehaviorService.swift
//  GPSTracker
//
//  【v2.18.30】QQ 宠物式行为服务：纯视觉层，只读车速/事件，绝不修改 LocationService。
//  状态值(心情/饱食/活力)按现实时间衰减；自主漫步/伸懒腰/打哈欠；气泡台词；点击/喂食/玩耍互动。
//  高速(>30km/h)或用户刚拖过时安静躲回默认角落，始终以读数清晰为先。
//  所有字段来自皮肤 pet* 接口或 App 全局设置，做皮肤时顺带配宠物。
//

import Foundation
import SwiftUI
import Combine

/// 宠物瞬时动作（视觉动画用）
enum PetAction: Equatable {
    case none, walk, stretch, yawn, nod, jump
}

final class PetBehaviorService: ObservableObject {
    static let shared = PetBehaviorService()

    // MARK: - 状态值（0...100，按现实时间衰减，持久化）
    @Published var mood: Double = 82
    @Published var full: Double = 74
    @Published var energy: Double = 88
    @Published var exp: Int = 0
    @Published var firstSeen: Date = Date()

    // MARK: - 瞬时表现
    @Published var action: PetAction = .none
    @Published var bubble: String = ""
    @Published var bubbleUntil: Date = .distantPast

    // MARK: - 行为开关（皮肤显式值优先，否则跟随 App 设置；这里存最终生效值）
    @Published var autoEnabled: Bool = true
    @Published var statsEnabled: Bool = true
    @Published var bubblesEnabled: Bool = true

    // MARK: - 位置（归一化 0...1，相对整屏；nil=用皮肤 petX/petY 相对盘心的默认位）
    @Published var displayPosX: Double? = nil
    @Published var displayPosY: Double? = nil

    private var speed: Double = 0
    private var userHoldUntil: Date = .distantPast
    private var actionTimer: Date = .distantPast
    private var lastDecay: Date = Date()
    private var lastWanderLine: Date = .distantPast
    private var lines: [String] = []
    private let walkTimer = Timer.publish(every: 4.6, on: .main, in: .common).autoconnect()
    private let decayTimer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    private let lineTimer = Timer.publish(every: 17, on: .main, in: .common).autoconnect()
    private var cancellables = Set<AnyCancellable>()

    private let kMood = "gpstracker.petMood"
    private let kFull = "gpstracker.petFull"
    private let kEnergy = "gpstracker.petEnergy"
    private let kExp = "gpstracker.petExp"
    private let kFirst = "gpstracker.petFirstSeen"
    private let kPosX = "gpstracker.petPosX"
    private let kPosY = "gpstracker.petPosY"

    /// 等级：每 40 经验升 1 级
    var level: Int { 1 + exp / 40 }
    var companionMinutes: Int { Int(Date().timeIntervalSince(firstSeen) / 60) }
    var hasCustomPos: Bool { displayPosX != nil && displayPosY != nil }

    private init() {
        let ud = UserDefaults.standard
        mood = Self.readDouble(ud, kMood, 82)
        full = Self.readDouble(ud, kFull, 74)
        energy = Self.readDouble(ud, kEnergy, 88)
        exp = ud.object(forKey: kExp) as? Int ?? 0
        if let f = ud.object(forKey: kFirst) as? Date { firstSeen = f }
        if let px = ud.object(forKey: kPosX) as? Double,
           let py = ud.object(forKey: kPosY) as? Double {
            displayPosX = px; displayPosY = py
        }
        lastDecay = Date()

        // 按现实时间补算离线衰减（每小时：心情-6 / 饱食-10 / 活力-5）
        let hours = Date().timeIntervalSince(firstSeen) / 3600
        if hours > 0 {
            mood = max(8, mood - min(40, hours * 6))
            full = max(5, full - min(60, hours * 10))
            energy = max(10, energy - min(40, hours * 5))
        }

        walkTimer.sink { [weak self] _ in self?.wander() }.store(in: &cancellables)
        decayTimer.sink { [weak self] _ in self?.decay() }.store(in: &cancellables)
        lineTimer.sink { [weak self] _ in self?.ambientLine() }.store(in: &cancellables)
    }

    private static func readDouble(_ ud: UserDefaults, _ key: String, _ def: Double) -> Double {
        guard ud.object(forKey: key) != nil else { return def }
        return ud.double(forKey: key)
    }

    // MARK: - 由皮肤 / 设置注入配置
    /// 皮肤字段显式值("1"/"0"/"on"/"off")优先，空则回退 App 设置值。
    func configure(skinAuto: String, skinStats: String, skinBubbles: String,
                   appAuto: Bool, appStats: Bool, appBubbles: Bool, lines: [String]) {
        autoEnabled = Self.onOff(skinAuto, fallback: appAuto)
        statsEnabled = Self.onOff(skinStats, fallback: appStats)
        bubblesEnabled = Self.onOff(skinBubbles, fallback: appBubbles)
        self.lines = lines
    }

    private static func onOff(_ raw: String, fallback: Bool) -> Bool {
        let s = raw.lowercased()
        if s == "0" || s == "off" || s == "false" { return false }
        if s == "1" || s == "on" || s == "true" { return true }
        return fallback
    }

    /// 由 RootView / SpeedometerView 注入实时车速（只读）
    func update(speed kmh: Double) { speed = max(0, kmh) }

    // MARK: - 行为
    private func wander() {
        guard autoEnabled, !hasCustomPos else { return }
        guard Date() > userHoldUntil, speed <= 30 else {
            // 高速/用户刚拖过 → 安静，不冒气泡不漫步
            clearActionSoon()
            return
        }
        // 漫步分区（避开左盘中心大数字）：左下 / 中下 / 右下 / 左上 / 右上
        let xRanges = [(0.07, 0.20), (0.40, 0.60), (0.79, 0.94), (0.06, 0.18), (0.82, 0.95)]
        let yRanges = [(0.62, 0.86), (0.72, 0.90), (0.60, 0.86), (0.26, 0.44), (0.26, 0.44)]
        let i = Int.random(in: 0..<xRanges.count)
        let nx = Double.random(in: xRanges[i].0...xRanges[i].1)
        let ny = Double.random(in: yRanges[i].0...yRanges[i].1)
        displayPosX = nx; displayPosY = ny
        savePos()
        playAction([.walk, .walk, .stretch, .yawn, .nod].randomElement() ?? .walk)
        if Double.random(in: 0...1) < 0.45 { say(lineBySpeed()) }
        energy = max(0, energy - 2); saveStats()
    }

    private func decay() {
        mood = max(0, mood - 0.5)
        full = max(0, full - 0.7)
        energy = max(0, energy - 0.35)
        saveStats()
    }

    private func ambientLine() {
        guard bubblesEnabled, autoEnabled, speed <= 30, Date() > userHoldUntil else { return }
        if Double.random(in: 0...1) < 0.6 { say(lineBySpeed()) }
    }

    /// 车速相关台词：有自定义台词库时随机取，否则内置分档
    func lineBySpeed() -> String {
        if !lines.isEmpty { return lines.randomElement() ?? lines[0] }
        if speed < 0.8 {
            return ["我困啦…zzZ", "陪我说说话嘛", "主人，我饿了~", "今天星星好亮"].randomElement() ?? "…"
        } else if speed < 30 {
            return ["慢慢开，安全第一", "今天去哪儿呀？", "我就在这儿陪你", "一路顺风~"].randomElement() ?? "…"
        } else if speed < 100 {
            return ["好稳的车技！", "景色不错哦", "继续加油~", "这路挺顺的"].randomElement() ?? "…"
        } else if speed < 145 {
            return ["哇，好快！", "抓紧啦！", "风好大呀~", "刺激！"].randomElement() ?? "…"
        }
        return ["太快啦，注意安全！", "我有点怕…", "慢一点嘛！", "稳住稳住！"].randomElement() ?? "…"
    }

    func say(_ text: String) {
        guard bubblesEnabled else { return }
        bubble = text
        bubbleUntil = Date().addingTimeInterval(2.6)
    }
    var bubbleVisible: Bool { Date() < bubbleUntil && !bubble.isEmpty }

    func playAction(_ a: PetAction) {
        action = a
        actionTimer = Date().addingTimeInterval(1.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            if Date() >= self?.actionTimer ?? .distantPast { self?.action = .none }
        }
    }
    private func clearActionSoon() { action = .none }

    // MARK: - 用户互动
    func interact() {
        mood = min(100, mood + 10); energy = max(0, energy - 3)
        playAction(.jump)
        say(["嘿嘿，好痒~", "主人最好啦！", "再来一次！", "别闹嘛~", "我在我在！"].randomElement() ?? "嘿嘿")
        exp += 3; saveStats()
    }
    func feed() {
        full = min(100, full + 25); mood = min(100, mood + 8)
        playAction(.stretch)
        say(["好吃！谢谢主人~", "再来一口嘛", "吃饱啦，嘿嘿"].randomElement() ?? "好吃")
        exp += 5; saveStats()
    }
    func playWith() {
        mood = min(100, mood + 20); energy = max(0, energy - 10)
        playAction(.jump)
        say(["再来再来！", "好好玩呀！", "我最喜欢玩了~"].randomElement() ?? "好玩")
        exp += 6; saveStats()
    }

    // MARK: - 拖动位置
    func moveTo(nx: Double, ny: Double) {
        displayPosX = min(0.97, max(0.03, nx))
        displayPosY = min(0.95, max(0.05, ny))
        userHoldUntil = Date().addingTimeInterval(15)
        savePos()
    }
    /// 复位到皮肤默认位置：清空自定义坐标，让 SpeedometerView 用 petX/petY
    func resetPos() {
        displayPosX = nil; displayPosY = nil
        userHoldUntil = .distantPast
        let ud = UserDefaults.standard
        ud.removeObject(forKey: kPosX); ud.removeObject(forKey: kPosY)
        say("回到我的小窝啦~")
    }

    private func savePos() {
        let ud = UserDefaults.standard
        if let x = displayPosX, let y = displayPosY {
            ud.set(x, forKey: kPosX); ud.set(y, forKey: kPosY)
        }
    }
    private func saveStats() {
        let ud = UserDefaults.standard
        ud.set(mood, forKey: kMood); ud.set(full, forKey: kFull); ud.set(energy, forKey: kEnergy)
        ud.set(exp, forKey: kExp); ud.set(firstSeen, forKey: kFirst)
    }
}
