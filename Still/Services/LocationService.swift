import CoreLocation
import Foundation

/// One-shot, When In Use location readings for the minimum-distance rule only.
/// Nothing runs in the background and no reading is kept after a session ends.
@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
    static let shared = LocationService()

    enum Access {
        case allowed
        case denied
        case restricted
        case servicesOff
    }

    /// Created lazily on the main actor (CoreLocation needs a run loop thread).
    private lazy var manager: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.activityType = .other
        return manager
    }()
    private var authorizationContinuation: CheckedContinuation<CLAuthorizationStatus, Never>?
    private var fixContinuation: CheckedContinuation<GeoPoint?, Never>?
    private var bestReading: CLLocation?
    private var requestStartedAt = Date.distantPast
    private var targetAccuracy: CLLocationAccuracy = FinishRules.targetAccuracy
    private var timeoutTask: Task<Void, Never>?

    /// Asks for When In Use access if needed and reports the outcome.
    func ensureAccess() async -> Access {
        // Checked off the main thread, as CoreLocation recommends.
        let servicesEnabled = await Task.detached { CLLocationManager.locationServicesEnabled() }.value
        guard servicesEnabled else { return .servicesOff }
        var status = manager.authorizationStatus
        if status == .notDetermined {
            status = await withCheckedContinuation { continuation in
                authorizationContinuation = continuation
                manager.requestWhenInUseAuthorization()
            }
        }
        switch status {
        case .authorizedWhenInUse, .authorizedAlways: return .allowed
        case .restricted: return .restricted
        default: return .denied
        }
    }

    /// Collects fresh readings (never a cached fix) until one reaches
    /// `targetAccuracy` or `timeout` passes, then returns the best one.
    func freshReading(targetAccuracy: CLLocationAccuracy = FinishRules.targetAccuracy,
                      timeout: TimeInterval = 15) async -> GeoPoint? {
        finishFix() // Resolve any earlier request with what it had.
        bestReading = nil
        requestStartedAt = Date()
        self.targetAccuracy = targetAccuracy

        return await withCheckedContinuation { continuation in
            fixContinuation = continuation
            manager.startUpdatingLocation()
            timeoutTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.finishFix()
            }
        }
    }

    private func finishFix() {
        timeoutTask?.cancel()
        timeoutTask = nil
        guard let continuation = fixContinuation else { return }
        fixContinuation = nil
        manager.stopUpdatingLocation()
        let reading = bestReading.map {
            GeoPoint(latitude: $0.coordinate.latitude,
                     longitude: $0.coordinate.longitude,
                     horizontalAccuracy: $0.horizontalAccuracy,
                     timestamp: $0.timestamp)
        }
        bestReading = nil
        continuation.resume(returning: reading)
    }

    private func handle(_ locations: [CLLocation]) {
        guard fixContinuation != nil else { return }
        for location in locations
        where location.horizontalAccuracy >= 0 && location.timestamp >= requestStartedAt.addingTimeInterval(-1) {
            if let best = bestReading, best.horizontalAccuracy <= location.horizontalAccuracy { continue }
            bestReading = location
        }
        if let best = bestReading, best.horizontalAccuracy <= targetAccuracy {
            finishFix()
        }
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard status != .notDetermined, let continuation = self.authorizationContinuation else { return }
            self.authorizationContinuation = nil
            continuation.resume(returning: status)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            self.handle(locations)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let isTransient = (error as? CLError)?.code == .locationUnknown
        Task { @MainActor in
            if !isTransient { self.finishFix() }
        }
    }
}
