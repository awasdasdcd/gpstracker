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
    private var lastArtworkBytes: Int = -1
    private var artworkGen: Int = 0
    private var emptyStreak = 0             // 连续空数据次数（切歌间隙容错）
    /// 【v2.4.2】抓取节流：MRMediaRemoteGetNowPlayingInfo 是跨进程调用，
    /// 播放时系统通知很密集，无限流会让主线程反复阻塞 → 音乐"一卡一卡"。
    private var lastFetchAt = Date.distantPast
    private lazy var systemPlayer = MPMusicPlayerController.systemMusicPlayer

    private init() {
        if let v = UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool { enabled = v }
    }

    // MARK: - 生命周期

    /// 由 RootView 在启动 2.5s 后调用；重复调用无副作用
    func start() {
        guard enabled else { source = "已关闭"; return }
        // 【v2.18.61】安全模式下不主动解除，也不加载私有 MediaRemote：
        // 改用 MPNowPlayingInfoCenter 系统兜底，保证「崩溃自愈」真正生效；
        // 用户可在 设置→后台音乐 或 高级与诊断 显式解除安全模式。
        guard !started else { return }
        started = true
        // 【v2.18.64】开关已开但未抓到数据时，不再残留误导性的「已关闭」
        assign(\.source, Diagnostics.shared.safeMode ? "安全模式" : "待获取")

        Diagnostics.shared.write("music: start (safe=\(Diagnostics.shared.safeMode))")
        loadSymbols()
        registerFn?(.main)
        startTimer()
        fetch()
        // 音乐 App 常在稍后才发布 nowPlayingInfo，补几次抓取确保卡片出现
        for d in [0.5, 1.5, 3.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + d) { [weak self] in
                self?.fetch()
            }
        }
    }

    /// 【v2.18.64】解除安全模式后自动重载私有接口并重新抓取，无需重启 App
    func reloadAfterSafeModeOff() {
        guard enabled else { return }
        Diagnostics.shared.write("music: 安全模式解除，重载 MediaRemote")
        started = false
        getInfoFn = nil
        sendCmdFn = nil
        registerFn = nil
        start()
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
            start()
        } else {
            stop()
        }
    }

    private func loadSymbols() {
        // 【v2.18.61】安全模式：跳过 dlopen 私有符号与系统通知注册，只用公开 MPNowPlayingInfoCenter
        if Diagnostics.shared.safeMode {
            Diagnostics.shared.write("music: 安全模式，停用私有 MediaRemote，改用系统兜底")
            return
        }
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
        // 【音乐抓取恢复】用字符串名注册通知（v1.9.1 及以前的可行写法，安全不碰私有内存）。
        // 绝不在这里对私有符号做 Unmanaged<CFString>.fromOpaque —— 那会在 iOS 16.3
        // 真机启动 2.5s 后必崩（v1.9.2 的教训）。
        let names = ["kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                     "kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"]
        for n in names {
            NotificationCenter.default.addObserver(
                forName: Notification.Name(n), object: nil, queue: .main) { [weak self] _ in
                self?.fetch()
            }
        }
        // 定时器兜底（1 秒）：即使通知名在个别 iOS 版本收不到，也能持续抓到后台音乐
        Diagnostics.shared.write("music: 通知注册(字符串名) + 1s 定时兜底")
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
            // 移除私有通知后用 1 秒轮询兜底（0.25s × 4），卡片更新足够及时
            if self.ticks % 4 == 0 { self.fetch() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: - 读取

    func fetch(force: Bool = false) {
        guard started else { return }
        // 0.6s 内重复请求直接丢弃（通知风暴时保护主线程）
        if !force {
            let now = Date()
            guard now.timeIntervalSince(lastFetchAt) >= 0.6 else { return }
            lastFetchAt = now
        } else {
            lastFetchAt = Date()
        }
        guard let get = getInfoFn else {
            readLegacy()
            return
        }
        // 关键：先把闭包显式声明成 @convention(block)，再以 AnyObject 传进去。
        // 之前直接写成 C 函数类型的 block 参数，Swift 会按结构体 ABI 传 → brk 1 崩溃。
        let block: InfoBlock = { [weak self] dict in
            guard let self else { return }
            // 【音乐抓取修复】回到 v1.9.1 及以前可用的判断：只要 info 非空就交给
            // applyMediaRemote 解析。之前误加的 `Title != nil` 条件会把 title key
            // 名不同的后台 App（QQ音乐/网易云等）误判为空 → 卡片丢失。
            if let info = dict as? [String: Any], !info.isEmpty {
                self.emptyStreak = 0
                self.applyMediaRemote(info)
            } else {
                // 空数据先走系统兜底；只有连续多次都空才真正清空卡片（避免切歌闪丢）
                self.emptyStreak += 1
                self.readLegacy(allowClear: self.emptyStreak >= 4)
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

        // 【v2.4.2】只在值真的变了才写 @Published：
        // 之前每次 fetch（每秒 1~2 次）都无条件重赋 title/artist/album/duration/playing/available/source，
        // 每次赋值都会发 objectWillChange → SwiftUI 反复重算表盘 → 音乐卡、歌词跳。
        assign(\.title, t)
        assign(\.artist, str(info, "kMRMediaRemoteNowPlayingInfoArtist") ?? "")
        assign(\.album, str(info, "kMRMediaRemoteNowPlayingInfoAlbum") ?? "")
        assign(\.duration, num(info, "kMRMediaRemoteNowPlayingInfoDuration") ?? 0)

        let e = num(info, "kMRMediaRemoteNowPlayingInfoElapsedTime") ?? 0
        rate = num(info, "kMRMediaRemoteNowPlayingInfoPlaybackRate") ?? 0
        baseElapsed = e
        baseStamp = Date()
        if abs(elapsed - e) > 0.08 { elapsed = e }
        assign(\.playing, rate > 0.01)

        // 【v2.4.2】封面改为后台解码 + 预渲染成位图：
        // 之前在主线程 UIImage(data:) + 每次渲染都解码几百 KB 大图，切歌/进度刷新时明显掉帧。
        if let data = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data, !data.isEmpty {
            if data.count != lastArtworkBytes {
                lastArtworkBytes = data.count
                artworkGen += 1
                let gen = artworkGen
                DispatchQueue.global(qos: .userInitiated).async {
                    let img = Self.decodeArtwork(data)
                    DispatchQueue.main.async { [weak self] in
                        guard let self, gen == self.artworkGen else { return }
                        self.artwork = img
                    }
                }
            }
        } else if info["kMRMediaRemoteNowPlayingInfoArtworkData"] == nil {
            if lastArtworkBytes != -1 {
                lastArtworkBytes = -1
                artworkGen += 1
                artwork = nil
            }
        }

        assign(\.available, true)
        assign(\.source, "MediaRemote")
    }

    /// 值相同就不赋值，避免无谓的 objectWillChange
    @inline(__always)
    private func assign<T: Equatable>(_ kp: ReferenceWritableKeyPath<NowPlayingService, T>, _ v: T) {
        if self[keyPath: kp] != v { self[keyPath: kp] = v }
    }

    private func advance() {
        guard available, playing, rate != 0 else { return }
        let now = baseElapsed + rate * Date().timeIntervalSince(baseStamp)
        let v = max(0, duration > 0 ? min(duration, now) : now)
        if abs(v - elapsed) > 0.12 { elapsed = v }
    }

    /// 拿不到 MediaRemote 时的兜底：本 App / 系统音乐
    /// allowClear=false 时即使没数据也不清空（切歌间隙容忍）
    private func readLegacy(allowClear: Bool = true) {
        guard let info = MPNowPlayingInfoCenter.default().nowPlayingInfo,
              let t = info[MPMediaItemPropertyTitle] as? String, !t.isEmpty else {
            if available && allowClear {
                available = false
                source = Diagnostics.shared.safeMode ? "安全模式" : "—"
                title = ""
                artist = ""
                album = ""
                artwork = nil
                duration = 0
                elapsed = 0
                playing = false
            }
            return
        }
        assign(\.title, t)
        assign(\.artist, (info[MPMediaItemPropertyArtist] as? String) ?? "")
        assign(\.album, (info[MPMediaItemPropertyAlbumTitle] as? String) ?? "")
        assign(\.duration, (info[MPMediaItemPropertyPlaybackDuration] as? NSNumber)?.doubleValue ?? 0)
        let e = (info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? NSNumber)?.doubleValue ?? 0
        rate = (info[MPNowPlayingInfoPropertyPlaybackRate] as? NSNumber)?.doubleValue ?? 0
        baseElapsed = e
        baseStamp = Date()
        if abs(elapsed - e) > 0.08 { elapsed = e }
        assign(\.playing, rate > 0.01)
        if let art = info[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork {
            // 同样后台取图，避免每秒在主线程解码
            if artwork == nil {
                artworkGen += 1
                let gen = artworkGen
                DispatchQueue.global(qos: .userInitiated).async {
                    let img = art.image(at: CGSize(width: 320, height: 320))
                    DispatchQueue.main.async { [weak self] in
                        guard let self, gen == self.artworkGen else { return }
                        self.artwork = img
                    }
                }
            }
        }
        assign(\.available, true)
        assign(\.source, "系统")
    }

    // MARK: - 控制（MediaRemote 命令：0 播放 / 1 暂停 / 2 切换 / 4 下一首 / 5 上一首）

    /// 【v2.4.2】把封面数据在后台解码并渲染成小位图，主线程只做赋值。
    /// UIImage(data:) 是懒解码，真正解码发生在渲染时（主线程）；预渲染可彻底避开这一点。
    private static func decodeArtwork(_ data: Data, side: CGFloat = 320) -> UIImage? {
        guard let img = UIImage(data: data) else { return nil }
        let size = CGSize(width: side, height: side)
        let renderer = UIGraphicsImageRenderer(size: size)
        let out = renderer.image { _ in
            // 等比填充，避免封面比例不对被拉扁
            let w = img.size.width > 0 ? img.size.width : 1
            let h = img.size.height > 0 ? img.size.height : 1
            let scale = max(size.width / w, size.height / h)
            let dw = w * scale, dh = h * scale
            img.draw(in: CGRect(x: (size.width - dw) / 2, y: (size.height - dh) / 2, width: dw, height: dh))
        }
        return out
    }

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
        for delay in [0.35, 0.9] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.fetch(force: true)
            }
        }
    }
}
