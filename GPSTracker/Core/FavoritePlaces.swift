import Foundation
import CoreLocation
import Combine

/// 常用地点：家 / 公司 / 收藏。用 UserDefaults 持久化，供导航页一键算路。
/// 存 WGS84 原始坐标（与 POIItem 一致），交给 POIItem.coordinate 转 GCJ-02 再算路。
final class FavoritePlaces: ObservableObject {

    static let shared = FavoritePlaces()

    struct Place: Codable, Equatable {
        let name: String
        let address: String
        let lat: Double
        let lng: Double
    }

    /// 内置三个固定槽位 + 用户自定义收藏
    enum Slot: String, CaseIterable, Identifiable {
        case home = "home"
        case work = "work"
        case favorite = "favorite"

        var id: String { rawValue }
        var title: String {
            switch self {
            case .home: return "家"
            case .work: return "公司"
            case .favorite: return "常用"
            }
        }
        var icon: String {
            switch self {
            case .home: return "house.fill"
            case .work: return "building.2.fill"
            case .favorite: return "star.fill"
            }
        }
        var defaultsKey: String { "gpstracker.fav.\(rawValue)" }
    }

    @Published var home: Place?
    @Published var work: Place?
    @Published var favorite: Place?

    private init() {
        home = Self.load(.home)
        work = Self.load(.work)
        favorite = Self.load(.favorite)
    }

    func place(for slot: Slot) -> Place? {
        switch slot {
        case .home: return home
        case .work: return work
        case .favorite: return favorite
        }
    }

    /// 从搜索结果设置
    func set(_ poi: POIItem, for slot: Slot) {
        set(Place(name: poi.name, address: poi.address, lat: poi.lat, lng: poi.lng), for: slot)
    }

    /// 从当前定位设置（名称自动生成一个）
    func setCurrentLocation(lat: Double, lng: Double, address: String, for slot: Slot) {
        let fallback = slot.title
        set(Place(name: fallback, address: address.isEmpty ? "当前定位" : address, lat: lat, lng: lng), for: slot)
    }

    func set(_ place: Place, for slot: Slot) {
        switch slot {
        case .home: home = place
        case .work: work = place
        case .favorite: favorite = place
        }
        if let data = try? JSONEncoder().encode(place) {
            UserDefaults.standard.set(data, forKey: slot.defaultsKey)
        }
    }

    func clear(_ slot: Slot) {
        switch slot {
        case .home: home = nil
        case .work: work = nil
        case .favorite: favorite = nil
        }
        UserDefaults.standard.removeObject(forKey: slot.defaultsKey)
    }

    /// 转成 POIItem 供算路复用（POIItem.coordinate 会做 WGS84→GCJ-02）
    func poi(for slot: Slot) -> POIItem? {
        guard let p = place(for: slot) else { return nil }
        return POIItem(name: p.name, address: p.address, lat: p.lat, lng: p.lng)
    }

    private static func load(_ slot: Slot) -> Place? {
        guard let data = UserDefaults.standard.data(forKey: slot.defaultsKey) else { return nil }
        return try? JSONDecoder().decode(Place.self, from: data)
    }
}
