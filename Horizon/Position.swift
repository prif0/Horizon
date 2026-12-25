import CoreLocation
import SwiftUI

final class Position: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published var place: Place?
    @Published var error: String?
    @Published var locating = false
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }
    func locate() {
        error = nil
        locating = true
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        default:
            error = "Enable location in Settings or search for a city."
            locating = false
        }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if locating && manager.authorizationStatus != .notDetermined { locate() }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        locating = false
        guard let c = locations.last?.coordinate else { return }
        place = Place(name: "My location", latitude: (c.latitude * 100).rounded() / 100,
                      longitude: (c.longitude * 100).rounded() / 100)
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locating = false
        self.error = "Location unavailable. Try searching for a city."
    }
}
