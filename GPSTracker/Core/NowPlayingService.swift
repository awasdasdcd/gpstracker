import Foundation
import Combine
import MediaPlayer
import UIKit
import Darwin

/// 系统「正在播放」信息：优先走 MediaRemote（可读到**其它 App**在后台播放的歌），
/// 失败时退回 MPNowPlayingInfoCenter。都拿不到就显示音符占位卡。
final class NowPlayingService: ObservableObject {

    static let shared = NowPlayingService()

    @Published private(set) var title: String = ""
    @Published private(set) var artist: String = ""
    @Published private(set) var album: String = ""
    @Published private(set) var artwork: UIImage?
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var playing: Bool = false
    @Published private(set) var available: Bool = false
    @Published private(set) var source: String = "—"

    // MARK: - MediaRemote 反射

    private typealias InfoBlock = @convention(block) ([String: Any]?) -> Void
    private typealias GetInfoFn = @convention(c) (DispatchQueue, InfoBlock) -> Void
    private typealias SendCmdFn = @convention(c) (Int32, NSDictionary?) -> Bool
    private typealias RegisterFn = @convention(c) (DispatchQueue) -> Void

    private static let mrHandle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW)

    private lazy var getInfoFn: GetInfoFn? = {
        guard let h = NowPlayingService.mrHandle, let s = dlsym(h, "MRMediaRemoteGetNowPlayingInfo") else { return nil }
        return unsafeBitCast(s, to: GetInfoFn.self)
    }()

    private lazy var sendCmdFn: SendCmdFn? = {
        guard let h = NowPlayingService.mrHandle, let s = dlsym(h, "MRMediaRemoteSendCommand") else { return nil }
        return unsafeBitCast(s, to: SendCmdFn.self)
    }()

    private lazy var registerFn: RegisterFn? = {
        guard let h = NowPlayingService.mrHandle,
              let s = dlsym(h, "MRMediaRemoteRegisterForNowPlayingNotifications") else { return nil }
        return unsafeBitCast(s, to: RegisterFn.self)
    }()

    // MARK: - 状态

    private var timer: Timer?
    private var lastArtworkData: Data?
    private var baseElapsed: TimeInterval = 0
    private var baseStamp = Date()
    private var rate: Double = 0
    private let systemPlayer = MPMusicPlayerController.systemMusicPlayer

    private init() {
        registerFn?(.main)

        let names = ["kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                     "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"]
        for n in names {
            NotificationCenter.default.addObserver(
                forName: Notification.Name(n), object: nil, queue: .main) { [weak self] _ in
                self?.fetch()
            }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(onActive),
            name: UIApplication.didBecomeActiveNotification, object: nil)

        // 0.25s 走进度条（不在主线程做重活），3s 重新取一次元数据
        var tick = 0
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            tick += 1
            self.advance()
            if tick % 12 == 0 { self.fetch() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.fetch() }
    }

    @objc private func onActive() { fetch() }

    // MARK: - 取数据

    func fetch() {
        guard let get = getInfoFn else {
            readLegacy()
            return
        }
        get(.main) { [weak self] dict in
            guard let self else { return }
            if let info = dict, !info.isEmpty {
                self.apply(info)
            } else {
                self.readLegacy()
            }
        }
    }

    private func num(_ info: [String: Any], _ key: String) -> Double? {
        if let n = info[key] as? NSNumber { return n.doubleValue }
        if let d = info[key] as? Double { return d }
        if let s = info[key] as? String { return Double(s) }
        return nil
    }

    private func str(_ info: [String: Any], _ key: String) -> String? {
        if let s = info[key] as? String, !s.isEmpty { return s }
        return nil
    }

    private func apply(_ info: [String: Any]) {
        guard let t = str(info, "kMRMediaRemoteNowPlayingInfoTitle") else {
            readLegacy()
            return
        }

        title = t
        artist = str(info, "kMRMediaRemoteNowPlayingInfoArtist") ?? ""
        album = str(info, "kMRMediaRemoteNowPlayingInfoAlbum") ?? ""
        duration = num(info, "kMRMediaRemoteNowPlayingInfoDuration") ?? 0

        let e = num(info, "kMRMediaRemoteNowPlayingInfoElapsedTime") ?? 0
        rate = num(info, "kMRMediaRemoteNowPlayingInfoPlaybackRate") ?? 0
        baseElapsed = e
        baseStamp = Date()
        elapsed = e
        playing = rate > 0.01

        if let data = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data,
           data != lastArtworkData {
            lastArtworkData = data
            artwork = UIImage(data: data)
        } else if info["kMRMediaRemoteNowPlayingInfoArtworkData"] == nil {
            lastArtworkData = nil
            artwork = nil
        }

        available = true
        source = "MediaRemote"
    }

    private func advance() {
        guard available, playing, rate != 0 else { return }
        let now = baseElapsed + rate * Date().timeIntervalSince(baseStamp)
        let v = max(0, duration > 0 ? min(duration, now) : now)
        if abs(v - elapsed) > 0.12 { elapsed = v }
    }

    /// 拿不到 MediaRemote 时的兜底：本 App / 系统音乐
    private func readLegacy() {
        guard let info = MPNowPlayingInfoCenter.default().nowPlayingInfo,
              let t = info[MPMediaItemPropertyTitle] as? String, !t.isEmpty else {
            if available {
                available = false
                source = "—"
                title = ""
                artist = ""
                album = ""
                artwork = nil
                duration = 0
                elapsed = 0
                playing = false
                lastArtworkData = nil
            }
            return
        }
        title = t
        artist = (info[MPMediaItemPropertyArtist] as? String) ?? ""
        album = (info[MPMediaItemPropertyAlbumTitle] as? String) ?? ""
        duration = (info[MPMediaItemPropertyPlaybackDuration] as? NSNumber)?.doubleValue ?? 0
        let e = (info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? NSNumber)?.doubleValue ?? 0
        rate = (info[MPNowPlayingInfoPropertyPlaybackRate] as? NSNumber)?.doubleValue ?? 0
        baseElapsed = e
        baseStamp = Date()
        elapsed = e
        playing = rate > 0.01
        if let art = info[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork {
            artwork = art.image(at: CGSize(width: 320, height: 320))
        }
        available = true
        source = "系统"
    }

    // MARK: - 控制（MediaRemote 命令：0 播放 / 1 暂停 / 2 切换 / 4 下一首 / 5 上一首）

    func playPause() {
        send(2)
        playing.toggle()
    }

    func next() { send(4) }

    func previous() { send(5) }

    private func send(_ cmd: Int32) {
        if let fn = sendCmdFn {
            _ = fn(cmd, nil)
        } else {
            switch cmd {
            case 4: systemPlayer.skipToNextItem()
            case 5: systemPlayer.skipToPreviousItem()
            default:
                if systemPlayer.playbackState == .playing { systemPlayer.pause() }
                else { systemPlayer.play() }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.fetch() }
    }
}
