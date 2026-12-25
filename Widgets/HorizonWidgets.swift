import AppIntents
import SwiftUI
import WidgetKit

struct CityForecast: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Horizon forecast"
    static var description = IntentDescription("Enter a city or postal code. Use the same place name shown in Horizon for a more specific match.")
    @Parameter(title: "City or postal code", default: "New York") var city: String
    @Parameter(title: "Use Fahrenheit", default: true) var fahrenheit: Bool
}

struct Entry: TimelineEntry {
    let date: Date
    let place: Place?
    let data: Forecast?
    let fahrenheit: Bool
    var placeholder = false
    var sky: Sky? { data?.sky(nil) }
    func temp(_ value: Double) -> String { Sky.degrees(value, fahrenheit: fahrenheit) }
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, place: .example, data: nil, fahrenheit: true, placeholder: true)
    }
    func snapshot(for configuration: CityForecast, in context: Context) async -> Entry {
        if context.isPreview { return placeholder(in: context) }
        return await load(configuration)
    }
    func timeline(for configuration: CityForecast, in context: Context) async -> Timeline<Entry> {
        let entry = await load(configuration)
        return Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(1800)))
    }
    private func load(_ configuration: CityForecast) async -> Entry {
        let query = configuration.city.trimmingCharacters(in: .whitespacesAndNewlines)
        var city: Place?
        do {
            if query.lowercased() == "new york" {
                city = .example
            } else {
                let parts = query.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
                let matches = try await Service.search(parts[0])
                city = matches.first { match in parts.dropFirst().allSatisfy { match.name.lowercased().contains($0) } }
            }
            guard let city else { throw URLError(.badURL) }
            let data = try await Service.forecast(city)
            return Entry(date: .now, place: city, data: data, fahrenheit: configuration.fahrenheit)
        } catch {
            return Entry(date: .now, place: city, data: nil, fahrenheit: configuration.fahrenheit)
        }
    }
}

struct WidgetFace: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    private var temperature: String { entry.sky.map { entry.temp($0.temperature) } ?? (entry.placeholder ? "72°" : "—") }
    private var city: String { entry.place?.shortName ?? "Horizon" }
    private var symbol: String {
        Sky.symbol(entry.sky?.code ?? 2, daylight: entry.sky?.daylight ?? true)
    }
    private var condition: String {
        entry.sky?.condition ?? (entry.placeholder ? "Partly cloudy" : (entry.place == nil ? "Check city or connection" : "Forecast unavailable"))
    }
    @ViewBuilder private var highLow: some View {
        if let daily = entry.data?.daily {
            Text("H \(entry.temp(daily.temperature_2m_max[0]))  L \(entry.temp(daily.temperature_2m_min[0]))")
        } else if entry.placeholder { Text("H 76°  L 55°") }
    }
    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                VStack(spacing: 0) { Image(systemName: symbol); Text(temperature).font(.headline.bold()) }
            case .accessoryRectangular:
                VStack(alignment: .leading) {
                    Label(city, systemImage: symbol).font(.headline)
                    Text("\(temperature)  \(condition)").font(.caption)
                    highLow.font(.caption2)
                }.lineLimit(1).minimumScaleFactor(0.72)
            case .accessoryInline:
                Label("\(city) \(temperature) \(condition)", systemImage: symbol)
            default:
                home.foregroundStyle(.white)
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(colors: entry.sky?.palette ?? [.blue,.indigo], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .widgetURL(entry.place?.forecastLink)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(city).font(.headline.bold()).lineLimit(1).minimumScaleFactor(0.65)
            Text(temperature).font(.system(size: 44, weight: .heavy, design: .rounded)).minimumScaleFactor(0.6).lineLimit(1)
            Text(condition).font(.caption.bold()).lineLimit(2)
            highLow.font(.caption2.bold())
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 0) {
                summary
                if family != .systemSmall {
                    WeatherArt(code: entry.sky?.code ?? 2, day: entry.sky?.daylight ?? true).frame(width: 88,height: 86)
                }
            }
            if let data = entry.data, family != .systemSmall {
                if family == .systemLarge {
                    Divider()
                    ForEach(1..<5, id: \.self) { i in
                        HStack {
                            Text(Date(timeIntervalSince1970: data.daily.time[i]), format: .dateTime.weekday(.wide))
                                .environment(\.timeZone, data.zone)
                            Spacer()
                            WeatherArt(code: data.daily.weather_code[i]).frame(width: 30, height: 30)
                            Text(entry.temp(data.daily.temperature_2m_min[i])).frame(width: 43)
                            Text(entry.temp(data.daily.temperature_2m_max[i])).bold().frame(width: 43)
                        }.font(.subheadline)
                    }
                }
                HStack {
                    Label("\(data.sky(nil).rain)%", systemImage: "drop.fill")
                    Spacer()
                    Text(Date(timeIntervalSince1970: data.current.time), style: .time)
                }.font(.caption.bold())
            }
        }
        .overlay(alignment: .topTrailing) {
            if family == .systemSmall, entry.sky != nil || entry.placeholder {
                WeatherArt(code: entry.sky?.code ?? 2, day: entry.sky?.daylight ?? true)
                    .frame(width: 48,height: 48).offset(x: 5,y: 22)
            }
        }
    }
}

@main
struct HorizonWidgets: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "HorizonForecast", intent: CityForecast.self, provider: Provider()) { entry in
            WidgetFace(entry: entry)
        }
        .configurationDisplayName("Horizon Weather")
        .description("Current conditions and a four-day outlook. Edit the widget to pick a city and units.")
        .supportedFamilies([.systemSmall,.systemMedium,.systemLarge,.accessoryCircular,.accessoryRectangular,.accessoryInline])
    }
}
