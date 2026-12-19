import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// 【v2.18.22】行程历史页：查看已保存的行程、CSV 导出、停车找车。
struct TripHistoryView: View {
    @EnvironmentObject var settings: AppSettings
    @ObservedObject private var trips = TripHistoryService.shared
    @ObservedObject private var parking = ParkingService.shared
    @State private var showExport = false
    @State private var exportURL: URL?
    @State private var toast = ""
    @State private var spotNote = ""      // 【v2.18.41】停车位置备注
    @State private var chartDays = 7      // 【v2.18.41】里程图区间 7/30 天

    /// 【v2.18.41】按天聚合的里程/油费
    private struct DayStat {
        let date: Date
        var km: Double = 0
        var cost: Double = 0
    }

    private let fmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return f
    }()

    var body: some View {
        ZStack {
            Theme.bgDeep.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    // 停车找车卡片
                    parkingCard

                    // 行程记录开关 + 汇总
                    summaryCard

                    // 【v2.18.41】里程 / 油费趋势图
                    chartCard

                    // 行程列表
                    if trips.trips.isEmpty {
                        emptyView
                    } else {
                        ForEach(trips.trips) { trip in
                            tripRow(trip)
                        }

                        // 导出 / 清空
                        HStack(spacing: 12) {
                            Button {
                                exportURL = trips.exportCSV()
                                showExport = exportURL != nil
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "square.and.arrow.up")
                                    Text("导出 CSV")
                                }
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Theme.cyan.opacity(0.85))
                                .cornerRadius(10)
                            }
                            .buttonStyle(.plain)

                            Button {
                                trips.clearAll()
                                toast = "已清空行程记录"
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "trash")
                                    Text("清空")
                                }
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Theme.red.opacity(0.8))
                                .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(16)
            }

            if !toast.isEmpty {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16).padding(.vertical, 9)
                        .background(Capsule().fill(Color.black.opacity(0.82)))
                        .padding(.bottom, 30)
                }
                .allowsHitTesting(false)
                .onAppear {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { toast = "" }
                }
            }
        }
        .sheet(isPresented: $showExport) {
            if let url = exportURL {
                ShareSheet(items: [url])
            }
        }
        .navigationTitle("行程")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 停车找车卡片

    private var parkingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("停车位置", systemImage: "car.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Toggle("", isOn: $parking.autoRecordEnabled)
                    .labelsHidden()
                    .tint(Theme.cyan)
            }
            if let spot = parking.lastSpot {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(fmt.string(from: spot.time)) · \(parking.parkedDurationText())")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.textDim)
                    if !spot.address.isEmpty {
                        Text(spot.address)
                            .font(.system(size: 11))
                            .foregroundColor(Theme.textFaint)
                            .lineLimit(1)
                    }
                    // 【v2.18.41】楼层/车位号备注
                    TextField("备注：如 B2-108 / 3楼 A区", text: $spotNote)
                        .font(.system(size: 12))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(Color.white.opacity(0.07))
                        .cornerRadius(8)
                        .onAppear { spotNote = spot.note }
                        .onChange(of: spotNote) { newValue in parking.updateNote(newValue) }
                }
                Button {
                    if !parking.navigateToParkedSpot() {
                        toast = "未安装高德/苹果地图，无法唤起导航"
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "navigation.fill")
                        Text("找车 · 导航到这里")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Theme.cyan)
                    .cornerRadius(10)
                }
                .buttonStyle(.plain)
                HStack(spacing: 16) {
                    Button {
                        if parking.recordCurrentManually() {
                            toast = "已记录当前位置"
                        } else {
                            toast = "暂无有效定位，稍后再试"
                        }
                    } label: {
                        Label("记录当前位置", systemImage: "mappin.and.ellipse")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Theme.cyan)
                    }
                    .buttonStyle(.plain)
                    Button {
                        parking.clear()
                        spotNote = ""
                        toast = "已清除停车位置"
                    } label: {
                        Text("清除停车位置")
                            .font(.system(size: 11))
                            .foregroundColor(Theme.textFaint)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("停稳约 2 分钟后自动记录（避免等红灯误记），也可手动记录")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textFaint)
                    Button {
                        if parking.recordCurrentManually() {
                            toast = "已记录当前位置"
                        } else {
                            toast = "暂无有效定位，稍后再试"
                        }
                    } label: {
                        Label("记录当前位置", systemImage: "mappin.and.ellipse")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Theme.cyan)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .panel(radius: 16)
    }

    // MARK: - 汇总卡片

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("行程记录", systemImage: "flag.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Toggle("", isOn: $trips.recordingEnabled)
                    .labelsHidden()
                    .tint(Theme.cyan)
            }
            Text(trips.summaryText())
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.textDim)
            // 【v2.18.24】累计油费/油耗
            if let liters = settings.fuelLiters(forKm: trips.totalKm()),
               let cost = settings.fuelCost(forKm: trips.totalKm()) {
                HStack(spacing: 6) {
                    Image(systemName: "fuelpump.fill").font(.system(size: 11))
                    Text(String(format: "累计约 %.1f L · ¥%.2f", liters, cost))
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .foregroundColor(Theme.cyan)
            }
            Text("每段行程在停车后自动保存，重启 App 不丢失，最多保留 200 条")
                .font(.system(size: 10))
                .foregroundColor(Theme.textFaint)
        }
        .padding(14)
        .panel(radius: 16)
    }

    // MARK: - 【v2.18.41】里程 / 油费趋势图

    private var chartCard: some View {
        let stats = dailyStats(days: chartDays)
        let maxKm = stats.map(\.km).max() ?? 0
        let totalKm = stats.reduce(0) { $0 + $1.km }
        let totalCost = stats.reduce(0) { $0 + $1.cost }
        let dayFmt: DateFormatter = {
            let f = DateFormatter(); f.dateFormat = "d"; return f
        }()
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("里程趋势", systemImage: "chart.bar.xaxis")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                // 7天 / 30天 切换
                HStack(spacing: 0) {
                    ForEach([7, 30], id: \.self) { d in
                        Button {
                            chartDays = d
                        } label: {
                            Text("\(d)天")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(chartDays == d ? .black : Theme.textDim)
                                .padding(.horizontal, 11).padding(.vertical, 4)
                                .background(chartDays == d ? Theme.cyan : Color.white.opacity(0.08))
                                .cornerRadius(6)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            // 汇总数字
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.1f", settings.unit.distance(fromKm: totalKm)))
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(Theme.cyan)
                    Text("区间里程 \(settings.unit.short)")
                        .font(.system(size: 9)).foregroundColor(Theme.textFaint)
                }
                if let _ = settings.fuelLiters(forKm: totalKm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(format: "¥%.2f", totalCost))
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(.orange)
                        Text("区间油费")
                            .font(.system(size: 9)).foregroundColor(Theme.textFaint)
                    }
                }
                Spacer()
            }
            // 柱状图
            GeometryReader { g in
                let barW = g.size.width / CGFloat(max(stats.count, 1))
                HStack(alignment: .bottom, spacing: 1.5) {
                    ForEach(Array(stats.enumerated()), id: \.offset) { idx, s in
                        VStack(spacing: 3) {
                            ZStack(alignment: .bottom) {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(Color.white.opacity(0.08))
                                if maxKm > 0 {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(Theme.cyan.opacity(s.km > 0 ? 0.85 : 0.0))
                                        .frame(height: max(0, (g.size.height - 16) * CGFloat(s.km / maxKm)))
                                }
                            }
                            .frame(width: max(3, barW - 4))
                            // 30 天时每隔几天显示日期，避免拥挤
                            if chartDays <= 7 || idx % 5 == 0 {
                                Text(dayFmt.string(from: s.date))
                                    .font(.system(size: 8))
                                    .foregroundColor(Theme.textFaint)
                                    .frame(width: barW)
                            } else {
                                Text(" ").font(.system(size: 8))
                            }
                        }
                        .frame(width: barW)
                    }
                }
            }
            .frame(height: 110)
        }
        .padding(14)
        .panel(radius: 16)
    }

    /// 最近 N 天按天聚合里程与油费
    private func dailyStats(days: Int) -> [DayStat] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var result: [DayStat] = []
        var index: [Date: Int] = [:]
        for i in (0..<days).reversed() {
            guard let d = cal.date(byAdding: .day, value: -i, to: today) else { continue }
            index[d] = result.count
            result.append(DayStat(date: d))
        }
        for trip in trips.trips {
            let day = cal.startOfDay(for: trip.end)
            guard let idx = index[day] else { continue }
            result[idx].km += trip.distanceKm
            if let cost = settings.fuelCost(forKm: trip.distanceKm) {
                result[idx].cost += cost
            }
        }
        return result
    }

    private var emptyView: some View {
        VStack(spacing: 8) {
            Image(systemName: "road.lanes")
                .font(.system(size: 28))
                .foregroundColor(Theme.textFaint)
            Text("还没有已保存的行程")
                .font(.system(size: 12))
                .foregroundColor(Theme.textDim)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }

    private func tripRow(_ trip: TripHistoryService.Trip) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(fmt.string(from: trip.start)) → \(fmt.string(from: trip.end))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Text(String(format: "%.2f km", trip.distanceKm))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Theme.cyan)
            }
            HStack(spacing: 14) {
                Label(String(format: "均速 %.0f", trip.avgKmh), systemImage: "speedometer")
                Label(String(format: "最高 %.0f", trip.maxKmh), systemImage: "arrow.up")
                Label("\(Int(trip.durationSec / 60)) 分钟", systemImage: "clock")
            }
            .font(.system(size: 10.5))
            .foregroundColor(Theme.textDim)
            // 【v2.18.24】每段油费
            if let cost = settings.fuelCost(forKm: trip.distanceKm) {
                HStack(spacing: 4) {
                    Image(systemName: "fuelpump.fill").font(.system(size: 10))
                    Text(String(format: "%.2f L · ¥%.2f",
                                settings.fuelLiters(forKm: trip.distanceKm) ?? 0, cost))
                }
                .font(.system(size: 10.5, weight: .medium))
                .foregroundColor(Theme.cyan)
            }
        }
        .padding(12)
        .panel(radius: 12)
    }
}

// MARK: - 系统分享面板

private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        return vc
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
