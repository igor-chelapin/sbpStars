import SwiftUI
import CoreLocation

/// Forecast from Open-Meteo (free, no key). Coordinates are rounded to about a kilometre before sending.
@MainActor
final class Weather: NSObject, ObservableObject, CLLocationManagerDelegate {
    struct Day: Identifiable { let id: String; let code: Int; let max: Double; let min: Double; let rain: Int }
    struct Now { var temp = 0.0; var feels = 0.0; var code = 0; var wind = 0.0; var days: [Day] = [] }

    @Published var now: Now?
    @Published var problem = ""
    @AppStorage("weather.city") var city = ""
    private let manager = CLLocationManager()
    private var updated = Date.distantPast

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func refresh(force: Bool = false) {
        if !force && now != nil && Date().timeIntervalSince(updated) < 1800 { return }
        if !city.isEmpty { Task { await byCity() }; return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        default: problem = "Нет доступа к геолокации. Впиши город."
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in
            let s = self.manager.authorizationStatus
            if s != .notDetermined { self.refresh(force: true) }
        }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations list: [CLLocation]) {
        guard let c = list.last?.coordinate else { return }
        Task { @MainActor in await self.load(c.latitude, c.longitude) }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.problem = "Не нашла тебя на карте. Впиши город." }
    }

    private func json(_ base: String, _ query: [String: String]) async throws -> [String: Any] {
        var u = URLComponents(string: base)!
        u.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        let (data, _) = try await URLSession.shared.data(from: u.url!)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    private func byCity() async {
        do {
            let j = try await json("https://geocoding-api.open-meteo.com/v1/search", ["name": city, "count": "1", "language": "ru"])
            guard let r = (j["results"] as? [[String: Any]])?.first, let lat = r["latitude"] as? Double, let lon = r["longitude"] as? Double
            else { problem = "Такой город не нашёлся"; return }
            await load(lat, lon)
        } catch { problem = "Погода не загрузилась" }
    }

    private func load(_ lat: Double, _ lon: Double) async {
        do {
            let j = try await json("https://api.open-meteo.com/v1/forecast", [
                "latitude": String(format: "%.2f", lat), "longitude": String(format: "%.2f", lon),
                "current": "temperature_2m,apparent_temperature,weather_code,wind_speed_10m",
                "daily": "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max",
                "wind_speed_unit": "ms", "timezone": "auto", "forecast_days": "7"])
            guard let c = j["current"] as? [String: Any], let d = j["daily"] as? [String: Any], let dates = d["time"] as? [String]
            else { problem = "Погода не загрузилась"; return }
            func num(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
            func list(_ k: String) -> [Any] { d[k] as? [Any] ?? [] }
            let code = list("weather_code"), hi = list("temperature_2m_max"), lo = list("temperature_2m_min"), rain = list("precipitation_probability_max")
            let days = dates.indices.compactMap { i -> Day? in
                guard i < code.count, i < hi.count, i < lo.count, i < rain.count else { return nil }
                return Day(id: dates[i], code: Int(num(code[i])), max: num(hi[i]), min: num(lo[i]), rain: Int(num(rain[i])))
            }
            now = Now(temp: num(c["temperature_2m"]), feels: num(c["apparent_temperature"]), code: Int(num(c["weather_code"])), wind: num(c["wind_speed_10m"]), days: days)
            updated = Date()
            problem = ""
        } catch { problem = "Погода не загрузилась" }
    }

    static func word(_ code: Int) -> (String, String) {
        switch code {
        case 0: return ("ясно", "☀️")
        case 1, 2: return ("переменная облачность", "⛅️")
        case 3: return ("пасмурно", "☁️")
        case 45, 48: return ("туман", "🌫️")
        case 51...57: return ("морось", "🌦️")
        case 61...67, 80...82: return ("дождь", "🌧️")
        case 71...77, 85, 86: return ("снег", "🌨️")
        case 95...99: return ("гроза", "⛈️")
        default: return ("облачно", "☁️")
        }
    }
    static func degrees(_ v: Double) -> String { let n = Int(v.rounded()); return (n > 0 ? "+" : "") + "\(n)°" }

    var advice: String {
        guard let n = now else { return "" }
        var s: String
        switch n.feels {
        case ..<(-15): s = "Мороз: пуховик, шапка, тёплые перчатки."
        case ..<(-5): s = "Холодно: зимняя куртка и шапка."
        case ..<5: s = "Прохладно: тёплая куртка."
        case ..<15: s = "Хватит лёгкой куртки."
        case ..<23: s = "Тепло, можно в толстовке."
        default: s = "Жарко, пей больше воды."
        }
        if let d = n.days.first, d.rain >= 60 { s += " Возможны осадки, возьми капюшон или зонт." }
        return s
    }
    var summary: String {
        guard let n = now else { return "" }
        return "\(Weather.degrees(n.temp)), ощущается \(Weather.degrees(n.feels)), \(Weather.word(n.code).0), ветер \(Int(n.wind.rounded())) м/с"
    }
}

struct WeatherSheet: View {
    @EnvironmentObject var weather: Weather
    @Environment(\.dismiss) private var dismiss
    @State private var city = ""
    var body: some View {
        NavigationStack {
            Form {
                if let n = weather.now {
                    Section("Сейчас") { Text(weather.summary); Text(weather.advice) }
                    Section("Неделя") {
                        ForEach(n.days) { d in
                            HStack {
                                Text(label(d.id)).frame(width: 90, alignment: .leading)
                                Text(Weather.word(d.code).1)
                                Text("\(d.rain)%").font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Text("\(Weather.degrees(d.min)) … \(Weather.degrees(d.max))")
                            }
                        }
                    }
                }
                if !weather.problem.isEmpty { Text(weather.problem) }
                Section("Город (пусто: по геолокации)") {
                    TextField("Например, Тамбов", text: $city).submitLabel(.done)
                    Button("Обновить") { weather.city = city.trimmingCharacters(in: .whitespaces); weather.refresh(force: true) }
                }
                Text("Прогноз: Open-Meteo").font(.caption).foregroundStyle(.secondary)
            }
            .navigationTitle("Погода")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .onAppear { city = weather.city }
        }
    }
    private func label(_ s: String) -> String {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let d = Schedule.calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12)) else { return s }
        let f = DateFormatter(); f.locale = Schedule.calendar.locale; f.dateFormat = "EE, d"
        return f.string(from: d)
    }
}
