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

final class HorizonUpgradeTests: XCTestCase {
    func testNWSFilteringAndExpiry() throws {
        let feed = """
        {"features":[{"properties":{"id":"a","event":"Flood Watch","severity":"Severe","status":"Actual","messageType":"Update","expires":"2026-12-25T03:00:00-05:00","ends":"2026-12-25T07:00:00-05:00"}}]}
        """
        let expiry = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-25T08:00:00Z"))
        let before = expiry.addingTimeInterval(-1)
        let result = try AlertReport.decode(Data(feed.utf8), now: before)
        XCTAssertEqual(result.count, 1)
        XCTAssertTrue(try XCTUnwrap(result.first).urgent)
        XCTAssertTrue(try AlertReport.decode(Data(feed.utf8), now: expiry).isEmpty)
        for invalid in [feed.replacingOccurrences(of: "Update", with: "Cancel"),
                        feed.replacingOccurrences(of: "Actual", with: "Test")] {
            XCTAssertTrue(try AlertReport.decode(Data(invalid.utf8), now: before).isEmpty)
        }
    }
    func testWidgetPlaceLink() throws {
        let place = Place(name: "Paris, Île-de-France", latitude: 48.86, longitude: 2.35)
        XCTAssertEqual(Place(link: try XCTUnwrap(place.forecastLink)), place)
        XCTAssertNil(Place(link: try XCTUnwrap(URL(string: "horizonweather://forecast?lat=100&lon=0&name=fake"))))
    }
    func testAllArtPackaged() {
        for code in [0,2,3,45,61,71,95] {
            for day in [true, false] {
                XCTAssertNotNil(RenderedArt.image(Sky.art(code, day: day))?.cgImage)
            }
        }
        for name in (0...9).map(String.init) + ["minus","degree"] {
            XCTAssertNotNil(RenderedArt.image(name)?.cgImage)
            XCTAssertNotNil(RenderedArt.image("puff_" + name)?.cgImage)
        }
    }
}

final class DayTests: XCTestCase {
    func testTimeZonesAndAccumulation() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        for (month, day, hours) in [(3,8,23), (11,1,25), (6,1,24)] {
            let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: month, day: day)))
            let times = (0...hours*4).map { date.timeIntervalSince1970 + Double($0 * 900) }
            let values = times.indices.map { Optional(Double($0)) }
            let series = History.Series(time: times, temperature_2m: values, apparent_temperature: [],
                                        wind_speed_10m: [], relative_humidity_2m: [], precipitation: values,
                                        precipitation_probability: nil)
            let history = History(hourly: series, minutely_15: series)
            let points = history.points(day: date, calendar: calendar, now: date.addingTimeInterval(1000),
                                        metric: .amount, quarter: true, imperial: false)
            XCTAssertEqual(points.count, hours * 4)
            XCTAssertEqual(points.first?.value, 1)
            XCTAssertEqual(points.last?.value, Double(hours*4))
            XCTAssertTrue(points[0].past)
            XCTAssertFalse(points[1].past)
            XCTAssertEqual(history.points(day: date, calendar: calendar, now: date, metric: .temperature,
                                          quarter: true, imperial: false).first?.value, 0)
            XCTAssertNil(history.points(day: date, calendar: calendar, now: date, metric: .chance,
                                        quarter: false, imperial: false).first?.value)
        }
    }
    func testUnitsAndRadar() {
        XCTAssertEqual(Metric.amount.display(25.4, imperial: true), 1, accuracy: 0.0001)
        XCTAssertEqual(Metric.temperature.display(-40, imperial: true), -40)
        XCTAssertEqual(Radar.Frame.loop.count, 12)
        XCTAssertEqual(Radar.Frame.loop.first?.path, "nexrad-n0q-m55m")
        XCTAssertEqual(Radar.Frame.loop.last?.path, "nexrad-n0q")
    }
}
