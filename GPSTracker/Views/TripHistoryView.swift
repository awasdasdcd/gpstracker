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
                Button {
                    parking.clear()
                    toast = "已清除停车位置"
                } label: {
                    Text("清除停车位置")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textFaint)
                }
                .buttonStyle(.plain)
            } else {
                Text("停稳约 12 秒后自动记录停车位置，可一键导航找回车辆")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textFaint)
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
