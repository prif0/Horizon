import XCTest
@testable import Horizon

final class HorizonTests: XCTestCase {
    func testTemperatureAndSymbols() {
        XCTAssertEqual(Sky.degrees(0, fahrenheit: true), "32°")
        XCTAssertEqual(Sky.degrees(-2.7, fahrenheit: false), "-3°")
        XCTAssertEqual(Sky.symbol(0, daylight: false), "moon.stars.fill")
        XCTAssertEqual(Sky.symbol(86), "cloud.snow.fill")
        XCTAssertEqual(Sky.symbol(95), "cloud.bolt.rain.fill")
    }

    func testForecastIndexAndPartialFeed() throws {
        let current = Forecast.Current(time: 3700, temperature_2m: 14, apparent_temperature: 13,
            wind_speed_10m: 7, relative_humidity_2m: 61, weather_code: 2, is_day: 1)
        let days = Forecast.Days(time: Array(repeating: 0, count: 8), temperature_2m_max: Array(repeating: 15, count: 8),
            temperature_2m_min: Array(repeating: 0, count: 8), sunrise: Array(repeating: 0, count: 8), sunset: Array(repeating: 0, count: 8),
            weather_code: Array(repeating: 0, count: 8), precipitation_probability_max: Array(repeating: 0, count: 8))
        func feed(_ count: Int) -> Forecast {
            let d = Array(repeating: 10.0, count: count)
            let i = Array(repeating: 1, count: count)
            let hours = Forecast.Hours(time: (0..<count).map { Double($0)*3600 }, temperature_2m: d,
                apparent_temperature: d, wind_speed_10m: d, relative_humidity_2m: i, weather_code: i,
                is_day: i, precipitation_probability: i, uv_index: d)
            return Forecast(timezone: "America/New_York", current: current, hourly: hours, daily: days)
        }
        let data = feed(192)
        try data.validate()
        XCTAssertEqual(data.start, 1)
        XCTAssertEqual(data.sky(nil).temperature, 14)
        XCTAssertEqual(data.sky(2).temperature, 10)
        XCTAssertThrowsError(try feed(2).validate())
    }
}
