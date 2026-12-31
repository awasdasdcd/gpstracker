import Foundation
import AVFoundation
import UIKit

/// 【v2.18.22】超速声光震动提醒。
/// 超速瞬间：系统 TTS 播报「超速，请减速」+ 震动；带节流（默认 20s 内不重复），
/// 回落到达阈值以下后可再次提醒。复用系统语音合成器，无需联网/语音包。
/// iOS 15 兼容：只用 AVSpeechSynthesizer / AudioServicesPlaySystemSound，无 iOS16-only API。
final class OverSpeedAlertService: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {

    static let shared = OverSpeedAlertService()

    @Published var enabled: Bool {
        didSet { UserDefaults.standard.set(enabled, forKey: "gpstracker.overspeedAlert") }
    }
    /// 震动开关
    @Published var vibrateEnabled: Bool {
        didSet { UserDefaults.standard.set(vibrateEnabled, forKey: "gpstracker.overspeedVibrate") }
    }
    /// 语音开关
    @Published var voiceEnabled: Bool {
        didSet { UserDefaults.standard.set(voiceEnabled, forKey: "gpstracker.overspeedVoice") }
    }
    /// 两次提醒最小间隔（秒）
    @Published var cooldown: Double {
        didSet { UserDefaults.standard.set(cooldown, forKey: "gpstracker.overspeedCooldown") }
    }

    private let synthesizer = AVSpeechSynthesizer()
    private var lastAlertAt: Date?
    /// 超速状态 maintained 由外部注入；内部跟踪"上次是否超速"用于边沿触发
    private var wasOverSpeed = false
    /// 超速持续起点：持续超过 N 秒才提醒，滤掉临界点抖动
    private var overSince: Date?
    private let holdSeconds: TimeInterval = 1.5

    private override init() {
        enabled = (UserDefaults.standard.object(forKey: "gpstracker.overspeedAlert") as? Bool) ?? true
        vibrateEnabled = (UserDefaults.standard.object(forKey: "gpstracker.overspeedVibrate") as? Bool) ?? true
        voiceEnabled = (UserDefaults.standard.object(forKey: "gpstracker.overspeedVoice") as? Bool) ?? true
        let c = UserDefaults.standard.double(forKey: "gpstracker.overspeedCooldown")
        cooldown = c > 0 ? c : 20
        super.init()
        // 【v2.18.61】播报结束/取消后及时释放音频会话
        synthesizer.delegate = self
    }

    /// 由 RootView 全局注入当前超速状态（已含限速+容差判断）。
    func update(overSpeed: Bool, speed: Int, limit: Int) {
        guard enabled else { wasOverSpeed = overSpeed; return }
        if !overSpeed {
            // 回落：清除持续计时，允许下次重新触发（但仍受冷却间隔限制）
            overSince = nil
            wasOverSpeed = false
            return
        }
        // 超速开始打时间戳
        if overSince == nil { overSince = Date() }
        guard Date().timeIntervalSince(overSince!) >= holdSeconds else {
            wasOverSpeed = true
            return
        }
        // 冷却期内不重复
        if let last = lastAlertAt, Date().timeIntervalSince(last) < cooldown {
            wasOverSpeed = true
            return
        }
        lastAlertAt = Date()
        wasOverSpeed = true
        fire(speed: speed, limit: limit)
    }

    private func fire(speed: Int, limit: Int) {
        // 震动：系统震动（巨魔/越狱环境同样有效）
        if vibrateEnabled {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
        // 语音：激活播放会话（静音键拨到响铃侧才有声，与导航 TTS 一致）
        guard voiceEnabled else { return }
        // 【v2.18.60】导航播报进行中不抢音频通道：只保留震动，避免两条语音互相打断
        if NavigationService.shared.phase == .navigating { return }
        activateAudio()
        let text = "超速，当前时速 \(speed) 公里，限速 \(limit) 公里，请减速"
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
            ?? AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
        utterance.volume = 1.0
        if Thread.isMainThread {
            synthesizer.speak(utterance)
        } else {
            DispatchQueue.main.async { [weak self] in self?.synthesizer.speak(utterance) }
        }
    }

    /// 手动试播（设置页"测试提醒"用）
    func testAlert() {
        if vibrateEnabled { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
        guard voiceEnabled else { return }
        activateAudio()
        let u = AVSpeechUtterance(string: "超速提醒测试，请减速慢行")
        u.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        u.rate = AVSpeechUtteranceDefaultSpeechRate
        if Thread.isMainThread { synthesizer.speak(u) }
        else { DispatchQueue.main.async { [weak self] in self?.synthesizer.speak(u) } }
    }

    private func activateAudio() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    /// 【v2.18.61】播报完成归还音频通道，避免长期占用影响音乐/导航
    private func deactivateAudio() {
        guard NavigationService.shared.phase != .navigating else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in self?.deactivateAudio() }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in self?.deactivateAudio() }
    }
}
