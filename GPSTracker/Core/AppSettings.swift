import Foundation
import Combine
import UIKit

enum SpeedUnit: String, CaseIterable, Identifiable {
    case kmh, mph
    var id: String { rawValue }
    var title: String { self == .kmh ? "公里/小时 (km/h)" : "英里/小时 (mph)" }
    var short: String { self == .kmh ? "km/h" : "mph" }
    var locale: Locale { Locale(identifier: "zh_CN") }

    func value(fromKmh v: Double) -> Double {
        self == .kmh ? v : v * 0.621371
    }

    func distance(fromKm km: Double) -> Double {
        self == .kmh ? km : km * 0.621371
    }

    var distanceUnit: String { self == .kmh ? "km" : "mi" }
}

/// 全局设置：单位 / 屏幕常亮
final class AppSettings: ObservableObject {

    static let shared = AppSettings()

    @Published var unit: SpeedUnit {
        didSet {
            UserDefaults.standard.set(unit.rawValue, forKey: "gpstracker.unit")
        }
    }

    @Published var keepAwake: Bool {
        didSet {
            UserDefaults.standard.set(keepAwake, forKey: "gpstracker.keepAwake")
            UIApplication.shared.isIdleTimerDisabled = keepAwake
        }
    }

    private init() {
        let raw = UserDefaults.standard.string(forKey: "gpstracker.unit") ?? SpeedUnit.kmh.rawValue
        unit = SpeedUnit(rawValue: raw) ?? .kmh
        keepAwake = UserDefaults.standard.bool(forKey: "gpstracker.keepAwake")
    }

    func speedText(_ kmh: Double) -> String {
        String(format: "%.0f", unit.value(fromKmh: kmh))
    }

    func distanceText(_ km: Double) -> String {
        let v = unit.distance(fromKm: km)
        return v < 10 ? String(format: "%.2f", v) : String(format: "%.1f", v)
    }
}
