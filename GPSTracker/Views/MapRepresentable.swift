import SwiftUI
import MapKit

/// 系统地图（MKMapView）：原生蓝点 + 跟随，不依赖任何破解 SDK。
struct MapRepresentable: UIViewRepresentable {

    var recenterTick: Int

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.showsUserLocation = true
        map.showsCompass = false
        map.showsScale = false
        map.isRotateEnabled = true
        map.isPitchEnabled = false
        map.pointOfInterestFilter = .excludingAll
        map.mapType = .standard
        map.setUserTrackingMode(.follow, animated: true)
        return map
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {
        if context.coordinator.lastTick != recenterTick {
            context.coordinator.lastTick = recenterTick
            uiView.setUserTrackingMode(.follow, animated: true)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject {
        var lastTick = 0
    }
}
