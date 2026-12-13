import CoreLocation
import MapKit
import UIKit

enum NavigationApp: String, CaseIterable, Identifiable {
    case appleMaps
    case amap
    case baiduMaps
    case googleMaps

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appleMaps: "Apple 地图"
        case .amap: "高德地图"
        case .baiduMaps: "百度地图"
        case .googleMaps: "Google Maps"
        }
    }

    var schemeURL: URL? {
        switch self {
        case .appleMaps: nil
        case .amap: URL(string: "iosamap://")
        case .baiduMaps: URL(string: "baidumap://")
        case .googleMaps: URL(string: "comgooglemaps://")
        }
    }
}

/// Detects installed navigation apps and launches directions cleanly for China & Global coordinates.
@MainActor
enum ExternalNavigationService {
    static func availableApps() -> [NavigationApp] {
        var list: [NavigationApp] = [.appleMaps]
        for app in [NavigationApp.amap, .baiduMaps, .googleMaps] {
            if let scheme = app.schemeURL, UIApplication.shared.canOpenURL(scheme) {
                list.append(app)
            }
        }
        return list
    }

    static func openNavigation(
        to name: String,
        coordinate: CLLocationCoordinate2D,
        coordinateSource: CoordinateSource = .appleMapKit,
        via app: NavigationApp
    ) {
        let encodedName = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name

        switch app {
        case .appleMaps:
            let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
            item.name = name
            item.openInMaps(launchOptions: [
                MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking
            ])

        case .amap:
            // Domestic Apple MapKit coordinates are already GCJ-02 (dev=0); raw WGS-84 uses dev=1
            let dev = coordinateSource == .wgs84 ? 1 : 0
            let urlStr = "iosamap://path?sourceApplication=CoffieMap&dlat=\(coordinate.latitude)&dlon=\(coordinate.longitude)&dname=\(encodedName)&dev=\(dev)&t=2"
            if let url = URL(string: urlStr) {
                UIApplication.shared.open(url)
            }

        case .baiduMaps:
            let coordType = coordinateSource == .wgs84 ? "wgs84" : "gcj02"
            let urlStr = "baidumap://map/direction?destination=name:\(encodedName)|latlng:\(coordinate.latitude),\(coordinate.longitude)&coord_type=\(coordType)&mode=walking&src=CoffieMap"
            if let url = URL(string: urlStr) {
                UIApplication.shared.open(url)
            }

        case .googleMaps:
            let urlStr = "comgooglemaps://?daddr=\(coordinate.latitude),\(coordinate.longitude)&directionsmode=walking"
            if let url = URL(string: urlStr) {
                UIApplication.shared.open(url)
            }
        }
    }
}
