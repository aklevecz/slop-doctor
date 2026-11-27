import CoreLocation
import Foundation

/// One-shot "where am I" for the case form, asking for when-in-use permission if needed.
@MainActor
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    enum Failure: Error, Sendable {
        case denied
        case unavailable
        case busy

        var message: String {
            switch self {
            case .denied: "Location access is off. Allow it in Settings, or tap the map."
            case .unavailable: "Location unavailable. Tap the map instead."
            case .busy: "Still locating…"
            }
        }
    }

    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<Pin, any Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func currentPin() async throws -> Pin {
        switch manager.authorizationStatus {
        case .denied, .restricted:
            throw Failure.denied
        default:
            break
        }
        guard continuation == nil else { throw Failure.busy }
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Pin, any Error>) in
            self.continuation = continuation
            if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                manager.requestLocation()
            }
        }
    }

    private func authorizationChanged(_ status: CLAuthorizationStatus) {
        guard continuation != nil else { return }
        switch status {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            finish(.failure(Failure.denied))
        default:
            break
        }
    }

    private func finish(_ result: Result<Pin, any Error>) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.authorizationChanged(status) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        let pin = Pin(latitude: coordinate.latitude, longitude: coordinate.longitude)
        Task { @MainActor in self.finish(.success(pin)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in
            self.finish(.failure(denied ? Failure.denied : Failure.unavailable))
        }
    }
}
