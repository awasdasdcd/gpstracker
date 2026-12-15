import Foundation
import Combine

/// 【v2.18.22】行程历史：每结束一段行程（移动→静止）落盘一条，可查看与导出 CSV。
/// 与 MotionStats 的"本次统计"独立——这里跨 App 重启永久保留，最多 200 条。
final class TripHistoryService: ObservableObject {

    static let shared = TripHistoryService()

    struct Trip: Codable, Identifiable, Equatable {
        let id: String
        let start: Date
        let end: Date
        let distanceKm: Double
        let durationSec: Double
        let avgKmh: Double
        let maxKmh: Double
        let startLat: Double
        let startLng: Double
        let endLat: Double
        let endLng: Double
    }

    @Published var trips: [Trip] = []
    @Published var recordingEnabled: Bool {
        didSet { UserDefaults.standard.set(recordingEnabled, forKey: "gpstracker.tripRecordEnabled") }
    }

    private let defaultsKey = "gpstracker.tripHistory"
    private let maxCount = 200

    /// 当前行程进行中的快照（由 RootView 在移动中持续写入）
    private var activeStart: Date?
    private var activeStartLat: Double = 0
    private var activeStartLng: Double = 0
    private var activeDistance: Double = 0
    private var activeDuration: Double = 0
    private var activeAvg: Double = 0
    private var activeMax: Double = 0
    private var activeEndLat: Double = 0
    private var activeEndLng: Double = 0

    private init() {
        recordingEnabled = (UserDefaults.standard.object(forKey: "gpstracker.tripRecordEnabled") as? Bool) ?? true
        if let data = UserDefaults.standard.data(forKey: defaultsKey) {
            trips = (try? JSONDecoder().decode([Trip].self, from: data)) ?? []
        }
    }

    /// 移动中：持续更新进行中的行程快照
    func update(distanceKm: Double, durationSec: Double, avgKmh: Double, maxKmh: Double,
                lat: Double, lng: Double) {
        guard recordingEnabled else { return }
        if activeStart == nil {
            activeStart = Date()
            activeStartLat = lat
            activeStartLng = lng
        }
        activeDistance = distanceKm
        activeDuration = durationSec
        activeAvg = avgKmh
        activeMax = maxKmh
        activeEndLat = lat
        activeEndLng = lng
    }

    /// 移动→静止：把进行中的行程落盘。里程太小（<0.05km）视为挪车，丢弃。
    func finishIfNeeded() {
        guard recordingEnabled, let start = activeStart else { return }
        let trip = Trip(
            id: String(format: "%.0f", start.timeIntervalSince1970),
            start: start,
            end: Date(),
            distanceKm: activeDistance,
            durationSec: activeDuration,
            avgKmh: activeAvg,
            maxKmh: activeMax,
            startLat: activeStartLat,
            startLng: activeStartLng,
            endLat: activeEndLat,
            endLng: activeEndLng
        )
        resetActive()
        guard trip.distanceKm >= 0.05 else { return }  // 忽略原地挪车
        trips.insert(trip, at: 0)
        if trips.count > maxCount { trips.removeLast() }
        persist()
    }

    /// 正在记录且里程足够时才落盘，供 App 被杀前的兜底（由 RootView 在 willTerminate 调）
    func flushActive() {
        guard recordingEnabled, activeStart != nil, activeDistance >= 0.05 else { return }
        let trip = Trip(
            id: String(format: "%.0f", activeStart!.timeIntervalSince1970),
            start: activeStart!, end: Date(),
            distanceKm: activeDistance, durationSec: activeDuration,
            avgKmh: activeAvg, maxKmh: activeMax,
            startLat: activeStartLat, startLng: activeStartLng,
            endLat: activeEndLat, endLng: activeEndLng
        )
        // 避免与 finishIfNeeded 重复：同 id 已存在则跳过
        guard !trips.contains(where: { $0.id == trip.id }) else { resetActive(); return }
        trips.insert(trip, at: 0)
        if trips.count > maxCount { trips.removeLast() }
        resetActive()
        persist()
    }

    private func resetActive() {
        activeStart = nil
        activeDistance = 0
        activeDuration = 0
        activeAvg = 0
        activeMax = 0
    }

    func clearAll() {
        trips = []
        resetActive()
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(trips) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }

    /// 导出 CSV（表头 + 每条行程），返回文件 URL 供系统分享
    @discardableResult
    func exportCSV() -> URL? {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd HH:mm"
        let cfg = AppSettings.shared
        let fuelOn = cfg.fuelCalcEnabled && cfg.fuelConsumption > 0 && cfg.fuelPrice > 0
        var lines = ["开始时间,结束时间,里程(km),时长(分钟),平均(km/h),最高(km/h),起点纬度,起点经度,终点纬度,终点经度" + (fuelOn ? ",油耗(L),油费(元)" : "")]
        for t in trips {
            var row = [
                fmt.string(from: t.start), fmt.string(from: t.end),
                String(format: "%.2f", t.distanceKm),
                String(format: "%.1f", t.durationSec / 60.0),
                String(format: "%.1f", t.avgKmh),
                String(format: "%.1f", t.maxKmh),
                String(format: "%.6f", t.startLat), String(format: "%.6f", t.startLng),
                String(format: "%.6f", t.endLat), String(format: "%.6f", t.endLng)
            ]
            if fuelOn {
                row.append(String(format: "%.2f", cfg.fuelLiters(forKm: t.distanceKm) ?? 0))
                row.append(String(format: "%.2f", cfg.fuelCost(forKm: t.distanceKm) ?? 0))
            }
            lines.append(row.joined(separator: ","))
        }
        let csv = lines.joined(separator: "\n")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("行程记录_\(Int(Date().timeIntervalSince1970)).csv")
        // BOM 让 Excel/Numbers 正确识别中文
        let content = "\u{FEFF}" + csv
        try? content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// 累计里程（供油耗估算）
    func totalKm() -> Double {
        trips.reduce(0) { $0 + $1.distanceKm }
    }

    /// 汇总文本（分享面板正文）
    func summaryText() -> String {
        guard !trips.isEmpty else { return "暂无已保存的行程记录" }
        var totalKm = 0.0, totalSec = 0.0
        for t in trips { totalKm += t.distanceKm; totalSec += t.durationSec }
        return "共 \(trips.count) 段行程 · 累计 \(String(format: "%.1f", totalKm)) km · 行驶 \(Int(totalSec / 60)) 分钟"
    }
}
