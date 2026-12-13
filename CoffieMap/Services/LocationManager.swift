import CoreLocation
import Foundation
import MapKit
import Observation

@MainActor
@Observable
final class LocationManager: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var lastGeocodedLocation: CLLocation?

    var currentLocation: CLLocation?
    var authorizationStatus: CLAuthorizationStatus = .notDetermined
    var currentCity: String = ""
    var currentDistrict: String = ""
    var currentCountryCode: String = Locale.current.region?.identifier ?? "CN"

    var currentCityDisplayName: String {
        if !currentCity.isEmpty {
            return currentCity
        }
        return authorizationStatus == .denied || authorizationStatus == .restricted ? "未开启定位" : "定位中"
    }

    var defaultCurrencyCode: String {
        switch currentCountryCode.uppercased() {
        case "JP": "JPY"
        case "US": "USD"
        case "HK": "HKD"
        case "FR", "DE", "IT", "ES", "NL": "EUR"
        default: "CNY"
        }
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = 50
        authorizationStatus = manager.authorizationStatus
        if authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }

    func requestPermissionIfNeeded() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        default:
            break
        }
    }

    func refreshOnce() {
        guard authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways else {
            requestPermissionIfNeeded()
            return
        }
        manager.requestLocation()
    }

    func distanceMeters(to coordinate: CLLocationCoordinate2D) -> Double? {
        guard let currentLocation else { return nil }
        let target = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        return currentLocation.distance(from: target)
    }

    func formattedDistanceAndWalk(to coordinate: CLLocationCoordinate2D) -> String? {
        guard let meters = distanceMeters(to: coordinate) else { return nil }
        if meters < 1000 {
            let mins = max(1, Int((meters / 75.0).rounded()))
            return "步行 \(Int(meters))m · \(mins)分钟"
        } else {
            return String(format: "%.1f km", meters / 1000.0)
        }
    }

    private func reverseGeocodeIfNeeded(_ location: CLLocation) {
        if let last = lastGeocodedLocation, location.distance(from: last) < 500, !currentCity.isEmpty {
            return
        }
        lastGeocodedLocation = location

        Task { @MainActor in
            if #available(iOS 26.0, *) {
                if let request = MKReverseGeocodingRequest(location: location),
                   let items = try? await request.mapItems,
                   let item = items.first {
                    let representations = item.addressRepresentations
                    let city = representations?.cityName ?? ""
                    if !city.isEmpty {
                        self.currentCity = city
                    }
                    if let regionCode = representations?.region?.identifier, !regionCode.isEmpty {
                        self.currentCountryCode = regionCode
                    }
                }
            } else {
                let geocoder = CLGeocoder()
                if let placemark = try? await geocoder.reverseGeocodeLocation(location).first {
                    self.currentCity = placemark.locality ?? placemark.administrativeArea ?? ""
                    self.currentDistrict = placemark.subLocality ?? ""
                    if let iso = placemark.isoCountryCode {
                        self.currentCountryCode = iso
                    }
                }
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.manager.startUpdatingLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in
            self.currentLocation = latest
            self.reverseGeocodeIfNeeded(latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Gracefully ignore transient GPS errors
    }
}
