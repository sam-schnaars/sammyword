import CoreLocation
import Foundation

/// Random Cafe: chance picks a cafe near you; you pick when and where to meet
/// and send the plan to the chat. Cafes come from our `api/cafes.js`
/// (OpenStreetMap), the same list the web app gets. Mirrors src/cafe.js.
enum RandomCafe {
    static let endpoint = URL(string: "https://sammyword.vercel.app/api/cafes")!

    /// Where to meet: the same choices as the web.
    static let spots = ["Inside", "Out front", "At the counter", "Grab a table outside"]

    struct Cafe: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
        let lat: Double
        let lng: Double
        let address: String
        let hours: String
        let dist: Int

        var distText: String {
            dist < 1000 ? "\(Int((Double(dist) / 10).rounded()) * 10) m away"
                        : String(format: "%.1f km away", Double(dist) / 1000)
        }
    }

    struct Center: Decodable { let lat: Double; let lng: Double; let label: String? }
    struct Found: Decodable { let center: Center; let cafes: [Cafe] }
    private struct Problem: Decodable { let error: String? }

    enum Failure: Error { case message(String) }

    /// Cafes near a coordinate (sent rounded; the server rounds to ~100 m too).
    static func near(_ c: CLLocationCoordinate2D) async throws -> Found {
        try await fetch([URLQueryItem(name: "lat", value: String(format: "%.4f", c.latitude)),
                         URLQueryItem(name: "lng", value: String(format: "%.4f", c.longitude))])
    }

    /// Cafes around a typed place ("Mission District, SF").
    static func near(place: String) async throws -> Found {
        try await fetch([URLQueryItem(name: "q", value: String(place.prefix(100)))])
    }

    private static func fetch(_ items: [URLQueryItem]) async throws -> Found {
        var c = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        c.queryItems = items
        let (data, res) = try await URLSession.shared.data(from: c.url!)
        guard (res as? HTTPURLResponse)?.statusCode == 200 else {
            throw Failure.message((try? JSONDecoder().decode(Problem.self, from: data))?.error
                                  ?? "Couldn't load cafes right now. Try again in a minute.")
        }
        let found = try JSONDecoder().decode(Found.self, from: data)
        if found.cafes.isEmpty { throw Failure.message("No cafes found nearby. Try a busier spot or another neighborhood.") }
        return found
    }

    /// A random cafe, avoiding the ones already shown when possible.
    static func pick(_ cafes: [Cafe], shown: Set<String>) -> Cafe? {
        let fresh = cafes.filter { !shown.contains($0.id) }
        return (fresh.isEmpty ? cafes : fresh).randomElement()
    }

    /// The next half hour, at least 30 minutes out.
    static func defaultTime(now: Date = Date()) -> Date {
        let cal = Calendar.current
        let start = cal.date(byAdding: .minute, value: 30, to: now)!
        let m = cal.component(.minute, from: start)
        let up = m == 0 || m == 30 ? 0 : (m < 30 ? 30 - m : 60 - m)
        let rounded = cal.date(byAdding: .minute, value: up, to: start)!
        return cal.date(bySetting: .second, value: 0, of: rounded) ?? rounded
    }

    /// Today, tomorrow, then the next five days (midnight of each).
    static func dayChoices(now: Date = Date()) -> [(label: String, date: Date)] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US")
        df.dateFormat = "EEE, MMM d"
        return (0..<7).map { i in
            let d = cal.date(byAdding: .day, value: i, to: today)!
            return (i == 0 ? "Today" : i == 1 ? "Tomorrow" : df.string(from: d), d)
        }
    }

    /// `day` at the clock time of `time`.
    static func combine(day: Date, time: Date) -> Date {
        let cal = Calendar.current
        let hm = cal.dateComponents([.hour, .minute], from: time)
        return cal.date(bySettingHour: hm.hour ?? 12, minute: hm.minute ?? 0, second: 0, of: day) ?? day
    }
}

/// Asks for "while using" location once, then reports one rough fix.
final class CafeLocator: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<CLLocationCoordinate2D, Error>?

    enum Problem: LocalizedError {
        case denied, failed, askInApp
        var errorDescription: String? {
            switch self {
            case .askInApp: return "Open the Sammy Word app once and tap Allow location, or type a neighborhood instead."
            case .denied: return "Location is off for Sammy Word. Type a neighborhood instead, or turn it on in Settings → Privacy → Location Services."
            case .failed: return "Couldn't get your location. Type a neighborhood instead."
            }
        }
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    @MainActor
    func locate() async throws -> CLLocationCoordinate2D {
        waiting?.resume(throwing: Problem.failed)
        return try await withCheckedThrowingContinuation { cont in
            waiting = cont
            // Messages can keep the permission prompt from showing; don't hang.
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
                guard let self, self.waiting != nil else { return }
                self.finish(.failure(self.manager.authorizationStatus == .notDetermined ? Problem.askInApp : Problem.failed))
            }
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .denied, .restricted: finish(.failure(Problem.denied))
            default: manager.requestLocation()
            }
        }
    }

    private func finish(_ result: Result<CLLocationCoordinate2D, Error>) {
        guard let cont = waiting else { return }
        waiting = nil
        cont.resume(with: result)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard waiting != nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined: break
        case .denied, .restricted: finish(.failure(Problem.denied))
        default: manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let c = locations.last?.coordinate { finish(.success(c)) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as? CLError)?.code == .locationUnknown { return } // it keeps trying
        finish(.failure(manager.authorizationStatus == .denied ? Problem.denied : Problem.failed))
    }
}
