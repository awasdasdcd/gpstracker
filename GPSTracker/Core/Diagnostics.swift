import Foundation
import UIKit
import Darwin

/// 轻量诊断：启动面包屑 + 崩溃自愈（安全模式）。
/// 日志写到沙盒 Documents/gpstracker.log，设置页可直接查看/复制。
final class Diagnostics {

    static let shared = Diagnostics()

    private let logURL: URL
    private let launchMark = "diag.launchMark"
    private let safeKey = "diag.safeMode"
    private let q = DispatchQueue(label: "diag.io")

    /// 上次启动是否在 5 秒内就挂了（= 有崩溃）
    private(set) var lastLaunchCrashed = false
    /// 安全模式：上次启动崩溃过 → 本次自动关掉有风险的私有接口
    private(set) var safeMode = false

    private init() {
        let dir = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first
            ?? NSTemporaryDirectory()
        logURL = URL(fileURLWithPath: dir).appendingPathComponent("gpstracker.log")

        let d = UserDefaults.standard
        if d.bool(forKey: launchMark) {
            lastLaunchCrashed = true
            d.set(true, forKey: safeKey)
        }
        d.set(true, forKey: launchMark)
        safeMode = d.bool(forKey: safeKey)

        NSSetUncaughtExceptionHandler { ex in
            Diagnostics.shared.write("💥 NSException \(ex.name.rawValue): \(ex.reason ?? "-")")
        }

        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        write("===== 启动 v\(v) build \(b) safe=\(safeMode) lastCrash=\(lastLaunchCrashed)")

        // 5 秒后确认「这次启动活下来了」
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self else { return }
            UserDefaults.standard.set(false, forKey: self.launchMark)
            self.write("--- 启动存活 5s，清除崩溃标记")
        }
    }

    // MARK: - 写日志

    func write(_ s: String) {
        let dir = logURL
        q.async {
            let f = DateFormatter()
            f.dateFormat = "HH:mm:ss.SSS"
            let line = f.string(from: Date()) + " " + s + "\n"
            guard let data = line.data(using: .utf8) else { return }
            let fm = FileManager.default
            if let h = try? FileHandle(forWritingTo: dir) {
                h.seekToEndOfFile()
                h.write(data)
                try? h.close()
            } else {
                try? data.write(to: dir)
            }
            if let attrs = try? fm.attributesOfItem(atPath: dir.path),
               let size = (attrs[.size] as? NSNumber)?.intValue, size > 65536,
               let txt = try? String(contentsOf: dir, encoding: .utf8) {
                try? String(txt.suffix(48000)).write(to: dir, atomically: true, encoding: .utf8)
            }
        }
    }

    func text() -> String {
        (try? String(contentsOf: logURL, encoding: .utf8)) ?? "（暂无日志）"
    }

    func clear() {
        try? FileManager.default.removeItem(at: logURL)
        write("--- 日志已清空")
    }

    /// 用户在设置里重新打开后台音乐时，解除安全模式
    func clearSafeMode() {
        UserDefaults.standard.set(false, forKey: safeKey)
        safeMode = false
        UserDefaults.standard.set(false, forKey: launchMark)
        write("--- 已解除安全模式")
    }
}
