import Foundation
import CoreLocation

// MARK: - 坐标转换

/// 天地图用 CGCS2000（≈WGS84），高德用 GCJ-02，必须转换后再算路
enum CoordTransform {

    private static let a = 6378245.0
    private static let ee = 0.00669342162296594323

    static func outOfChina(_ lat: Double, _ lon: Double) -> Bool {
        lon < 72.004 || lon > 137.8347 || lat < 0.8293 || lat > 55.8271
    }

    static func wgs84ToGcj02(lat: Double, lon: Double) -> CLLocationCoordinate2D {
        if outOfChina(lat, lon) {
            return CLLocationCoordinate2D(latitude: lat, longitude: lon)
        }
        var dLat = transformLat(x: lon - 105.0, y: lat - 35.0)
        var dLon = transformLon(x: lon - 105.0, y: lat - 35.0)
        let radLat = lat / 180.0 * Double.pi
        var magic = sin(radLat)
        magic = 1 - ee * magic * magic
        let sqrtMagic = sqrt(magic)
        dLat = (dLat * 180.0) / ((a * (1 - ee)) / (magic * sqrtMagic) * Double.pi)
        dLon = (dLon * 180.0) / (a / sqrtMagic * cos(radLat) * Double.pi)
        return CLLocationCoordinate2D(latitude: lat + dLat, longitude: lon + dLon)
    }

    private static func transformLat(x: Double, y: Double) -> Double {
        var ret = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * sqrt(abs(x))
        ret += (20.0 * sin(6.0 * x * Double.pi) + 20.0 * sin(2.0 * x * Double.pi)) * 2.0 / 3.0
        ret += (20.0 * sin(y * Double.pi) + 40.0 * sin(y / 3.0 * Double.pi)) * 2.0 / 3.0
        ret += (160.0 * sin(y / 12.0 * Double.pi) + 320.0 * sin(y * Double.pi / 30.0)) * 2.0 / 3.0
        return ret
    }

    private static func transformLon(x: Double, y: Double) -> Double {
        var ret = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(abs(x))
        ret += (20.0 * sin(6.0 * x * Double.pi) + 20.0 * sin(2.0 * x * Double.pi)) * 2.0 / 3.0
        ret += (20.0 * sin(x * Double.pi) + 40.0 * sin(x / 3.0 * Double.pi)) * 2.0 / 3.0
        ret += (150.0 * sin(x / 12.0 * Double.pi) + 300.0 * sin(x / 30.0 * Double.pi)) * 2.0 / 3.0
        return ret
    }
}

// MARK: - POI

struct POIItem: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let address: String
    let lat: Double        // WGS84
    let lng: Double

    var coordinate: CLLocationCoordinate2D {
        CoordTransform.wgs84ToGcj02(lat: lat, lon: lng)
    }
}

// MARK: - 天地图 POI 搜索

/// 用天地图搜索接口按关键字找目的地，返回 WGS84 坐标，再转 GCJ-02 交给高德算路。
/// 失败时静默返回空数组，UI 提示“未找到”，不影响其它功能。
enum TiandituSearch {

    static func search(keyword: String,
                       near center: CLLocationCoordinate2D?,
                       completion: @escaping ([POIItem]) -> Void) {
        let key = AppConfig.tiandituKey
        guard !key.isEmpty, !keyword.isEmpty else {
            completion([])
            return
        }

        var post: [String: Any] = [
            "keyWord": keyword,
            "level": 12,
            "queryType": 1,
            "start": 0,
            "count": 10
        ]
        if let c = center {
            let d = 0.35
            post["mapBound"] = String(format: "%.6f,%.6f,%.6f,%.6f",
                                      c.longitude - d, c.latitude - d,
                                      c.longitude + d, c.latitude + d)
        } else {
            post["mapBound"] = "73.0,3.0,136.0,54.0"
        }

        guard let data = try? JSONSerialization.data(withJSONObject: post),
              let json = String(data: data, encoding: .utf8) else {
            completion([])
            return
        }

        var comps = URLComponents(string: "https://api.tianditu.gov.cn/v2/search")
        comps?.queryItems = [
            URLQueryItem(name: "postStr", value: json),
            URLQueryItem(name: "type", value: "query"),
            URLQueryItem(name: "tk", value: key)
        ]
        guard let url = comps?.url else {
            completion([])
            return
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("WorkBuddy-GPSTracker", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data),
                  let obj = json as? [String: Any],
                  let pois = obj["pois"] as? [[String: Any]] else {
                DispatchQueue.main.async { completion([]) }
                return
            }

            var items: [POIItem] = []
            for p in pois {
                let name = (p["name"] as? String) ?? ""
                guard !name.isEmpty else { continue }
                let addr = (p["address"] as? String) ?? ""
                let lonlat = (p["lonlat"] as? String) ?? ""
                let parts = lonlat.split(separator: ",")
                guard parts.count == 2,
                      let lon = Double(String(parts[0])),
                      let lat = Double(String(parts[1])) else { continue }
                items.append(POIItem(name: name, address: addr, lat: lat, lng: lon))
            }
            DispatchQueue.main.async { completion(items) }
        }.resume()
    }
}
