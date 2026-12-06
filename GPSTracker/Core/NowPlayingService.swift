import Foundation
import Combine
import MediaPlayer
import UIKit

/// 系统"正在播放"信息（专辑封面 / 标题 / 进度），用于右侧音乐表盘。
/// 拿不到信息时自动退回"音符占位卡"，不影响其它功能。
final class NowPlayingService: ObservableObject {

    static let shared = NowPlayingService()

    @Published var title: String = ""
    @Published var artist: String = ""
    @Published var artwork: UIImage?
    @Published var duration: TimeInterval = 0
    @Published var elapsed: TimeInterval = 0
    @Published var playing: Bool = false
    @Published var available: Bool = false

    private var timer: Timer?
    private let systemPlayer = MPMusicPlayerController.systemMusicPlayer

    private init() {
        // 延后一帧，避免在 SwiftUI 视图初始化期间改动 @Published
        DispatchQueue.main.async { [weak self] in self?.refresh() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(onActive),
            name: UIApplication.didBecomeActiveNotification, object: nil)

        // 1s 轮询：Apple Music 进度会自己走，用时间戳推算更平滑
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc private func onActive() { refresh() }

    func refresh() {
        let info = MPNowPlayingInfoCenter.default().nowPlayingInfo

        if let info = info, let t = info[MPMediaItemPropertyTitle] as? String, !t.isEmpty {
            title = t
            artist = (info[MPMediaItemPropertyArtist] as? String) ?? ""
            duration = (info[MPMediaItemPropertyPlaybackDuration] as? NSNumber)?.doubleValue ?? 0
            elapsed = (info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? NSNumber)?.doubleValue ?? 0
            let rate = (info[MPNowPlayingInfoPropertyPlaybackRate] as? NSNumber)?.doubleValue ?? 0
            playing = rate > 0.01

            if let art = info[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork {
                let img = art.image(at: CGSize(width: 300, height: 300))
                if img !== artwork { artwork = img }
            } else {
                artwork = nil
            }
            available = true
        } else {
            // 系统不再向我们暴露信息：退回占位卡
            available = false
            title = ""
            artist = ""
            artwork = nil
            duration = 0
            elapsed = 0
            playing = false
        }
    }

    // MARK: - 控制（走系统音乐播放器；第三方 App 无权限时不报错）

    func playPause() {
        if systemPlayer.playbackState == .playing {
            systemPlayer.pause()
        } else {
            systemPlayer.play()
        }
        playing.toggle()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.refresh() }
    }

    func next() {
        systemPlayer.skipToNextItem()
    }

    func previous() {
        systemPlayer.skipToPreviousItem()
    }
}
