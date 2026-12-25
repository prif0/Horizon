import Foundation

enum Metric: String, CaseIterable, Identifiable {
    case temperature = "Temperature", amount = "Precipitation", chance = "Chance"
    case feels = "Feels like", wind = "Wind", humidity = "Humidity"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .temperature: "thermometer.medium"
        case .amount: "cloud.rain.fill"
        case .chance: "drop.fill"
        case .feels: "person.fill"
        case .wind: "wind"
        case .humidity: "humidity.fill"
        }
    }
    var interval: Bool { self == .amount || self == .chance }
    func display(_ value: Double, imperial: Bool) -> Double {
        guard imperial else { return value }
        switch self {
        case .temperature, .feels: return value * 1.8 + 32
        case .wind: return value * 0.621371
        case .amount: return value / 25.4
        default: return value
        }
    }
    func label(_ converted: Double, imperial: Bool) -> String {
        let unit: String
        switch self {
        case .temperature, .feels: unit = imperial ? "°F" : "°C"
        case .wind: unit = imperial ? " mph" : " km/h"
        case .amount: unit = imperial ? " in" : " mm"
        default: unit = "%"
        }
        let precision = self == .amount ? (imperial ? 3 : 2) : 0
        return converted.formatted(.number.precision(.fractionLength(0...precision))) + unit
    }
}

struct Reading: Identifiable {
    let id: Int
    let date: Date
    let value: Double?
    let past: Bool
}

struct History: Decodable {
    let hourly: Series
    let minutely_15: Series?
    struct Series: Decodable {
        let time: [Double]
        let temperature_2m, apparent_temperature, wind_speed_10m: [Double?]
        let relative_humidity_2m, precipitation: [Double?]
        let precipitation_probability: [Double?]?

        func values(for metric: Metric) -> [Double?] {
            switch metric {
            case .temperature: temperature_2m
            case .amount: precipitation
            case .chance: precipitation_probability ?? []
            case .wind: wind_speed_10m
            case .feels: apparent_temperature
            case .humidity: relative_humidity_2m
            }
        }
    }

    // Open-Meteo totals are stamped at the END of the interval.
    // Slice with the city's calendar, including its 23- and 25-hour days.
    func points(day: Date, calendar: Calendar, now: Date, metric: Metric, quarter: Bool, imperial: Bool) -> [Reading] {
        let step = quarter ? 900.0 : 3600.0
        guard let series = (quarter ? minutely_15 : hourly),
              let bounds = calendar.dateInterval(of: .day, for: day) else { return [] }
        let values = series.values(for: metric)
        let lookup = Dictionary(zip(series.time, values.indices), uniquingKeysWith: { a, _ in a })
        let count = Int((bounds.duration / step).rounded())
        return (0..<count).map { i in
            let start = bounds.start.addingTimeInterval(Double(i)*step)
            let stamp = metric.interval ? start.addingTimeInterval(step) : start
            let raw = lookup[stamp.timeIntervalSince1970].flatMap { values[$0] }
            return Reading(id: i, date: start, value: raw.map { metric.display($0, imperial: imperial) }, past: stamp < now)
        }
    }

    static func load(_ place: Place) async throws -> History {
        let fields = "temperature_2m,apparent_temperature,wind_speed_10m,relative_humidity_2m,precipitation"
        let base = "https://api.open-meteo.com/v1/forecast?latitude=\(place.latitude)&longitude=\(place.longitude)"
            + "&timezone=auto&timeformat=unixtime&past_days=8&forecast_days=9&hourly=\(fields),precipitation_probability"
        do {
            return try await Service.fetch(base + "&minutely_15=\(fields)", as: History.self)
        } catch {
            try Task.checkCancellation()
            return try await Service.fetch(base, as: History.self)
        }
    }
}

extension Forecast {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c
    }
    var reference: Date { Date(timeIntervalSince1970: current.time) }
    func date(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: reference)) ?? reference
    }
    func stamp(_ date: Date, _ format: String) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = zone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}
