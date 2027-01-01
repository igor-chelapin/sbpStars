// Геопозиция для игры. Подменяет пустой dummy.swift в проекте Xcode, который делает Godot.
import CoreLocation
import Foundation

@objc final class GhoulGeo: NSObject, CLLocationManagerDelegate {
    static let shared = GhoulGeo()
    private var manager: CLLocationManager?
    private var timer: Timer?
    private var running = false

    func boot() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func poll() {
        let ask = getenv("GHOUL_GEO_ASK").map { String(cString: $0) } ?? "0"
        if ask == "1" && !running {
            running = true
            let m = manager ?? CLLocationManager()
            manager = m
            m.delegate = self
            m.desiredAccuracy = kCLLocationAccuracyBest
            m.requestWhenInUseAuthorization()
            m.startUpdatingLocation()
        } else if ask != "1" && running {
            running = false
            manager?.stopUpdatingLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        switch m.authorizationStatus {
        case .denied, .restricted:
            setenv("GHOUL_GEO_STATUS", "denied", 1)
        case .authorizedWhenInUse, .authorizedAlways:
            setenv("GHOUL_GEO_STATUS", "ok", 1)
            if running { m.startUpdatingLocation() }
        default:
            setenv("GHOUL_GEO_STATUS", "wait", 1)
        }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations list: [CLLocation]) {
        guard let l = list.last, l.horizontalAccuracy >= 0 else { return }
        setenv("GHOUL_GEO", "\(l.coordinate.latitude);\(l.coordinate.longitude);\(l.horizontalAccuracy)", 1)
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}
}

@_cdecl("ghoul_geo_boot")
public func ghoulGeoBoot() {
    DispatchQueue.main.async { GhoulGeo.shared.boot() }
}
