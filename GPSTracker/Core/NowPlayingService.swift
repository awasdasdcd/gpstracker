import Foundation
import Combine
import MediaPlayer
import UIKit
import Darwin

/// 系统「正在播放」信息：优先 MediaRemote（能读到**其它 App** 后台播放的歌），
/// 失败退回 MPNowPlayingInfoCenter；都拿不到就显示音符占位卡。
///
/// v1.3.2 起关键改动：
/// 1. `init` 里**不碰任何私有接口**，启动关键路径零风险；
/// 2. 真正的 dlopen / 注册通知延后到 `start()`（启动 2.5s 后由 RootView 调用）；
/// 3. 受 Diagnostics 安全模式保护 —— 上次启动崩溃过就自动停用，App 一定能起来。
final class NowPlayingService: ObservableObject {

    static let shared = NowPlayingService()
    static let enabledKey = "music.enabled"

    @Published private(set) var title: String = ""
    @Published private(set) var artist: String = ""
    @Published private(set) var album: String = ""
    @Published private(set) var artwork: UIImage?
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var playing: Bool = false
    @Published private(set) var available: Bool = false
    @Published private(set) var source: String = "—"
    @Published private(set) var enabled: Bool = true

    // MARK: - MediaRemote 反射（参数一律用 NSDictionary，避免结构体桥接的 ABI 崩溃）

    private typealias InfoBlock = @convention(block) (NSDictionary?) -> Void
    private typealias GetInfoFn = @convention(c) (DispatchQueue, AnyObject) -> Void
    private typealias SendCmdFn = @convention(c) (Int32, NSDictionary?) -> Bool
    private typealias RegisterFn = @convention(c) (DispatchQueue) -> Void

    private static let mrHandle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote",
        RTLD_LAZY | RTLD_LOCAL)

    private var getInfoFn: GetInfoFn?
    private var sendCmdFn: SendCmdFn?
    private var registerFn: RegisterFn?

    // MARK: - 状态

    private var started = false
    private var observing = false
    private var timer: Timer?
    private var ticks = 0
    private var baseElapsed: TimeInterval = 0
    private var baseStamp = Date()
    private var rate: Double = 0
    private var lastArtworkData: Data?
    private lazy var systemPlayer = MPMusicPlayerController.systemMusicPlayer

    private init() {
        if let v = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool { enabled = v }
    }

    // MARK: - 生命周期

    /// 由 RootView 在启动 2.5s 后调用；重复调用无副作用
    func start() {
        guard enabled else { source = "已关闭"; return }
        guard !Diagnostics.shared.safeMode else { source = "安全模式"; return }
        guard !started else { return }
        started = true

        Diagnostics.shared.write("music: start")
        loadSymbols()
        registerFn?(.main)
        startTimer()
        fetch()
    }

    func stop() {
        started = false
        timer?.invalidate()
        timer = nil
        available = false
        source = "已关闭"
        title = ""
        artist = ""
        album = ""
        artwork = nil
        duration = 0
        elapsed = 0
        playing = false
    }

    func setEnabled(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        enabled = on
        if on {
            Diagnostics.shared.clearSafeMode()
            start()
        } else {
            stop()
        }
    }

    private func loadSymbols() {
        guard let h = Self.mrHandle else {
            Diagnostics.shared.write("music: dlopen 失败")
            return
        }
        if let s = dlsym(h, "MRMediaRemoteGetNowPlayingInfo") {
            getInfoFn = unsafeBitCast(s, to: GetInfoFn.self)
        }
        if let s = dlsym(h, "MRMediaRemoteSendCommand") {
            sendCmdFn = unsafeBitCast(s, to: SendCmdFn.self)
        }
        if let s = dlsym(h, "MRMediaRemoteRegisterForNowPlayingNotifications") {
            registerFn = unsafeBitCast(s, to: RegisterFn.self)
        }
        Diagnostics.shared.write("music: 符号 get=\(getInfoFn != nil) send=\(sendCmdFn != nil) reg=\(registerFn != nil)")

        guard !observing else { return }
        observing = true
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
    }

    @objc private func onActive() { if started { fetch() } }

    private func startTimer() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.ticks += 1
            self.advance()
            if self.ticks % 12 == 0 { self.fetch() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: - 读取

    func fetch() {
        guard started else { return }
        guard let get = getInfoFn else {
            readLegacy()
            return
        }
        // 关键：先把闭包显式声明成 @convention(block)，再以 AnyObject 传进去。
        // 之前直接写成 C 函数类型的 block 参数，Swift 会按结构体 ABI 传 → brk 1 崩溃。
        let block: InfoBlock = { [weak self] dict in
            guard let self else { return }
            if let info = dict as? [String: Any], !info.isEmpty {
                self.applyMediaRemote(info)
            } else {
                self.readLegacy()
            }
        }
        get(.main, unsafeBitCast(block, to: AnyObject.self))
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

    private func applyMediaRemote(_ info: [String: Any]) {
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
        // 用明确命令而不是盲发 toggle：playing 来自信息源，连点也不会状态漂移
        send(playing ? 1 : 0)
        playing.toggle()                       // 立即给 UI 反馈，稍后由信息源校正
    }

    func next() { send(4) }

    func previous() { send(5) }

    private func send(_ cmd: Int32) {
        var sent = false
        if let fn = sendCmdFn {
            sent = fn(cmd, nil)
        }
        Diagnostics.shared.write("music: send cmd=\(cmd) mediaRemote=\(sent)")

        if !sent {
            // MediaRemote 被系统拒绝时退回系统播放器（至少能控制本机 Apple Music）
            switch cmd {
            case 0: systemPlayer.play()
            case 1: systemPlayer.pause()
            case 2:
                if systemPlayer.playbackState == .playing { systemPlayer.pause() }
                else { systemPlayer.play() }
            case 4: systemPlayer.skipToNextItem()
            case 5: systemPlayer.skipToPreviousItem()
            default: break
            }
        }

        // 命令后回到信息源取真值，修正乐观更新（多次尝试，覆盖通知延迟）
        for delay in [0.25, 0.6, 1.2] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.fetch()
            }
        }
    }
}
