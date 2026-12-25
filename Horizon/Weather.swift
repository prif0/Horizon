import CoreLocation
import SwiftUI

struct Place: Codable, Hashable, Identifiable {
    let name: String
    let latitude, longitude: Double
    var id: String { "\(latitude),\(longitude)" }
    static let example = Place(name: "New York", latitude: 40.71, longitude: -74.01)
}

struct Sky {
    let time: Date
    let temperature, apparent, wind, uv: Double
    let humidity, rain, code: Int
    let daylight: Bool

    var condition: String {
        switch code {
        case 0: return daylight ? "Clear sky" : "Clear night"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51...55: return "Drizzle"
        case 56, 57, 66, 67: return "Freezing rain"
        case 61...65: return "Rain"
        case 71...77, 85, 86: return "Snow"
        case 80...82: return "Showers"
        case 95...99: return "Thunderstorms"
        default: return "Mixed conditions"
        }
    }

    static func symbol(_ code: Int, daylight: Bool = true) -> String {
        switch code {
        case 0, 1: return daylight ? "sun.max.fill" : "moon.stars.fill"
        case 2: return daylight ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.rain.fill"
        }
    }

    static func degrees(_ value: Double, fahrenheit: Bool) -> String {
        "\(Int((fahrenheit ? value * 1.8 + 32 : value).rounded()))°"
    }
}

struct Forecast: Codable {
    struct Current: Codable {
        let time, temperature_2m, apparent_temperature, wind_speed_10m: Double
        let relative_humidity_2m, weather_code, is_day: Int
    }
    struct Hours: Codable {
        let time, temperature_2m, apparent_temperature, wind_speed_10m: [Double]
        let relative_humidity_2m, weather_code, is_day, precipitation_probability: [Int]
        let uv_index: [Double]
    }
    struct Days: Codable {
        let time, temperature_2m_max, temperature_2m_min, sunrise, sunset: [Double]
        let weather_code, precipitation_probability_max: [Int]
    }
    let timezone: String
    let current: Current
    let hourly: Hours
    let daily: Days

    var zone: TimeZone { TimeZone(identifier: timezone) ?? .current }
    var start: Int { hourly.time.lastIndex(where: { $0 <= current.time }) ?? 0 }

    func validate() throws {
        let h = hourly, d = daily
        let hours = [h.temperature_2m.count,h.apparent_temperature.count,h.wind_speed_10m.count,
                     h.relative_humidity_2m.count,h.weather_code.count,h.is_day.count,
                     h.precipitation_probability.count,h.uv_index.count]
        let days = [d.temperature_2m_max.count,d.temperature_2m_min.count,d.sunrise.count,
                    d.sunset.count,d.weather_code.count,d.precipitation_probability_max.count]
        guard h.time.count >= start + 24, hours.allSatisfy({ $0 == h.time.count }),
              d.time.count >= 7, days.allSatisfy({ $0 == d.time.count }) else {
            throw URLError(.cannotParseResponse)
        }
    }

    func sky(_ index: Int?) -> Sky {
        let i = index ?? start
        let c = index == nil ? current : nil
        return Sky(time: Date(timeIntervalSince1970: c?.time ?? hourly.time[i]),
                   temperature: c?.temperature_2m ?? hourly.temperature_2m[i],
                   apparent: c?.apparent_temperature ?? hourly.apparent_temperature[i],
                   wind: c?.wind_speed_10m ?? hourly.wind_speed_10m[i], uv: hourly.uv_index[i],
                   humidity: c?.relative_humidity_2m ?? hourly.relative_humidity_2m[i],
                   rain: hourly.precipitation_probability[i], code: c?.weather_code ?? hourly.weather_code[i],
                   daylight: (c?.is_day ?? hourly.is_day[i]) == 1)
    }
}

enum Service {
    static func fetch<T: Decodable>(_ address: String, as type: T.Type) async throws -> T {
        guard let url = URL(string: address) else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 15))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func forecast(_ place: Place) async throws -> Forecast {
        let url = "https://api.open-meteo.com/v1/forecast?latitude=\(place.latitude)&longitude=\(place.longitude)"
            + "&timezone=auto&timeformat=unixtime&forecast_days=8"
            + "&current=temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m,relative_humidity_2m"
            + "&hourly=temperature_2m,apparent_temperature,weather_code,is_day,precipitation_probability,wind_speed_10m,relative_humidity_2m,uv_index"
            + "&daily=temperature_2m_min,temperature_2m_max,weather_code,precipitation_probability_max,sunrise,sunset"
        let result = try await fetch(url, as: Forecast.self)
        try result.validate()
        return result
    }

    static func search(_ text: String) async throws -> [Place] {
        struct Result: Decodable {
            struct City: Decodable {
                let name: String
                let admin1, country_code: String?
                let latitude, longitude: Double
            }
            let results: [City]?
        }
        var url = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        url.queryItems = [URLQueryItem(name: "name", value: text)]
        let result = try await fetch(url.string!, as: Result.self)
        return (result.results ?? []).map {
            Place(name: [$0.name, $0.admin1, $0.country_code].compactMap { $0 }.joined(separator: ", "),
                  latitude: $0.latitude, longitude: $0.longitude)
        }
    }
}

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
