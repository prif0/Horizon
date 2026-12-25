import SwiftUI

struct ForecastView: View {
    let place: Place
    let data: Forecast
    let fahrenheit: Bool
    let problem: String?
    @Binding var selected: Int?
    let bulletin: Bulletin?
    let openAlert: () -> Void
    let reload: () -> Void
    @Namespace private var zoom
    @State private var route: DayRoute?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var sky: Sky { data.sky(selected.flatMap { data.hourly.time.indices.contains($0) ? $0 : nil }) }
    private var displayDay: Int {
        data.daily.time.lastIndex(where: { $0 <= sky.time.timeIntervalSince1970 }) ?? 0
    }
    private var hours: [Int] {
        Array(data.start..<(data.start + 24))
    }
    private func reading(_ index: Int) -> Sky { data.sky(index == data.start ? nil : index) }
    private func temp(_ t: Double) -> String { Sky.degrees(t, fahrenheit: fahrenheit) }
    private func formatted(_ t: Double, _ pattern: String) -> String {
        let f = DateFormatter()
        f.timeZone = data.zone
        f.dateFormat = pattern
        return f.string(from: Date(timeIntervalSince1970: t))
    }
    private var wind: String {
        "\(Int((sky.wind * (fahrenheit ? 0.621371 : 1)).rounded())) " + (fahrenheit ? "mph" : "km/h")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let problem {
                    Button { reload() } label: {
                        Label(problem, systemImage: "arrow.clockwise").font(.footnote.bold())
                    }.padding(10).background(.black.opacity(0.4), in: Capsule())
                }
                if let bulletin {
                    Button(action: openAlert) {
                        HStack {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
                            Text(bulletin.event).font(.subheadline.bold()).multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.bold())
                        }.padding(.horizontal, 16).frame(minHeight: 46)
                    }
                    .background(Color(red: 0.42,green: 0.11,blue: 0.14), in: RoundedRectangle(cornerRadius: 16))
                }
                hero
                timeline
                precipitation
                week
                measurements
                HStack {
                    Link("Open-Meteo ↗", destination: URL(string: "https://open-meteo.com/")!)
                    Spacer()
                    Button { reload() } label: {
                        Label("Refresh", systemImage: "arrow.clockwise").frame(minHeight: 44)
                    }
                }.font(.footnote.bold())
                Text("Forecast for \(formatted(data.current.time, "MMM d, HH:mm")) · \(data.timezone.replacingOccurrences(of: "_", with: " "))")
                    .font(.caption).foregroundStyle(.white.opacity(0.84))
            }
            .padding(.horizontal, 16).padding(.bottom, 24)
            .frame(maxWidth: 670).frame(maxWidth: .infinity).id("top")
        }
        .onChange(of: data.current.time) { _, _ in selected = nil }
        .refreshable { reload() }
        #if DEBUG && targetEnvironment(simulator)
        .task {
            if let screen = ProcessInfo.processInfo.environment["HORIZON_PAGE"], ["rain", "temperature"].contains(screen) {
                try? await Task.sleep(for: .seconds(1))
                route = DayRoute(offset: 0, metric: screen == "rain" ? .amount : .temperature, source: screen == "rain" ? "rain" : "graph")
            }
        }
        #endif
        .navigationDestination(item: $route) { destination in
            let detail = DayView(data: data, place: place, imperial: fahrenheit, route: destination)
            if reduceMotion { detail }
            else { detail.navigationTransition(.zoom(sourceID: destination.source, in: zoom)) }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }

    private var hero: some View {
        VStack(spacing: 3) {
            if selected != nil {
                Button {
                    selected = nil
                } label: {
                    Label("\(formatted(sky.time.timeIntervalSince1970, "EEE · h a"))   ·   Back to now", systemImage: "arrow.uturn.backward")
                        .font(.subheadline.bold()).padding(.horizontal, 15).frame(minHeight: 44)
                        .background(.black.opacity(0.28), in: Capsule())
                }
            }
            SkyScene(sky: sky, temperature: temp(sky.temperature))
                .accessibilityValue(fahrenheit ? "Fahrenheit" : "Celsius")
            Text(sky.condition).font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .multilineTextAlignment(.center).minimumScaleFactor(0.75)
            Text("H:\(temp(data.daily.temperature_2m_max[displayDay]))  L:\(temp(data.daily.temperature_2m_min[displayDay]))  ·  Feels like \(temp(sky.apparent))")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.92))
                .multilineTextAlignment(.center)
        }
        .padding(.bottom, 8)
    }

    private var outlook: String {
        let until = min(data.start+12, data.hourly.time.count)
        let next = data.start..<until
        if let i = next.first(where: { data.hourly.weather_code[$0] >= 95 }) {
            return "Thunderstorms forecast around \(formatted(data.hourly.time[i],"h a"))."
        }
        if let i = next.first(where: { data.hourly.precipitation_probability[$0] >= 50 }) {
            let chance = data.hourly.precipitation_probability[i]
            let when = i == data.start ? "this hour" : "around " + formatted(data.hourly.time[i],"h a")
            return "\(chance)% chance of precipitation \(when)."
        }
        if let i = next.first(where: { data.hourly.weather_code[$0] != data.current.weather_code && $0 > data.start }) {
            return "\(data.sky(i).condition) expected around \(formatted(data.hourly.time[i],"h a"))."
        }
        return "\(data.sky(nil).condition) through \(formatted(data.hourly.time[until-1], "h a"))."
    }
    private var timeline: some View {
        let indices = hours
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Hourly", systemImage: "clock")
                    .weatherTitle()
                Spacer()
                Button {
                    route = DayRoute(offset: displayDay, metric: .temperature, source: "graph", focus: sky.time)
                } label: {
                    Label("Day graph", systemImage: "chart.xyaxis.line")
                        .font(.caption.bold()).frame(minHeight: 44)
                }.matchedTransitionSource(id: "graph", in: zoom)
            }
            Text(outlook).font(.subheadline.weight(.medium)).padding(.top,-6)
            Divider().overlay(.white.opacity(0.14))
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(indices, id: \.self) { i in hourButton(i).id(i) }
                    }
                }
                .onChange(of: selected) { _, i in reader.scrollTo(i ?? data.start, anchor: .center) }
            }
        }
        .weatherPanel()
    }

    private var precipitation: some View {
        Button {
            route = DayRoute(offset: displayDay, metric: .amount, source: "rain", focus: sky.time)
        } label: {
            HStack(spacing: 12) {
                WeatherArt(code: 61).frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Precipitation").font(.headline.bold())
                    Text("\(sky.rain)% chance · 15 min & history").font(.subheadline)
                        .foregroundStyle(.white.opacity(0.86))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption.bold())
            }.multilineTextAlignment(.leading).padding(.top, 10).weatherPanel()
        }.buttonStyle(LiftStyle(depth: 0.28)).matchedTransitionSource(id: "rain", in: zoom)
    }

    private func hourButton(_ i: Int) -> some View {
        let active = (selected ?? data.start) == i
        let hour = reading(i)
        let label = i == data.start ? "Now" : formatted(data.hourly.time[i], "ha")
        return Button { selected = i == data.start ? nil : i } label: {
            VStack(spacing: 4) {
                Text(label).font(.caption.bold())
                WeatherArt(code: hour.code, day: hour.daylight).frame(width: 38,height: 38)
                Text(temp(hour.temperature)).font(.system(.headline,design: .rounded,weight:.bold))
                Text("\(hour.rain)%").font(.caption2.bold().monospacedDigit()).foregroundStyle(.cyan)
            }
            .frame(minWidth: 52).padding(.vertical, 8)
            .background(.white.opacity(active ? 0.16 : 0), in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityLabel("\(label), \(hour.condition), \(temp(hour.temperature)), \(hour.rain)% precipitation")
    }

    private var week: some View {
        VStack(alignment: .leading,spacing: 0) {
            Label("7-day forecast", systemImage: "calendar").weatherTitle().frame(minHeight: 46)
            ForEach(0..<7, id: \.self) { i in
                Divider().overlay(.white.opacity(0.1))
                weekRow(i)
            }
        }.weatherPanel()
    }

    private func weekRow(_ i: Int) -> some View {
        let d = data.daily
        let low = d.temperature_2m_min[i], high = d.temperature_2m_max[i]
        let minT = d.temperature_2m_min.prefix(7).min() ?? low
        let maxT = d.temperature_2m_max.prefix(7).max() ?? high
        let span = max(1, maxT-minT)
        let title = i == 0 ? "Today" : formatted(d.time[i], "EEE")
        return Button {
            route = DayRoute(offset: i, metric: .temperature, source: "day-\(i)")
        } label: {
            HStack(spacing: 6) {
                Text(title).fontWeight(.semibold).frame(minWidth: 47, alignment: .leading)
                VStack(spacing: 0) {
                    WeatherArt(code: d.weather_code[i]).frame(width: 32,height: 32)
                    if d.precipitation_probability_max[i] >= 15 {
                        Text("\(d.precipitation_probability_max[i])%").font(.caption2.bold()).foregroundStyle(.cyan)
                    }
                }.frame(minWidth: 38)
                Text(temp(low)).foregroundStyle(.white.opacity(0.75)).frame(minWidth: 37)
                GeometryReader { g in
                    let width = g.size.width
                    Capsule().fill(.black.opacity(0.19))
                    Capsule().fill(LinearGradient(colors: [.cyan,.yellow,.orange], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(4,width * (high-low)/span))
                        .offset(x: width * (low-minT)/span)
                }.frame(height: 6)
                Text(temp(high)).bold().frame(minWidth: 37)
                Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(.white.opacity(0.55))
            }.monospacedDigit().frame(minHeight: 58).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .matchedTransitionSource(id: "day-\(i)", in: zoom)
        .accessibilityLabel("\(title), \(temp(low)) to \(temp(high)), \(d.precipitation_probability_max[i])% precipitation")
        .accessibilityHint("See this day’s hours")
    }

    private var measurements: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label("Details · " + formatted(sky.time.timeIntervalSince1970,"EEE h a"),systemImage:"wind").weatherTitle().padding(.top, 11)
            Divider()
            LabeledContent("Humidity", value: "\(sky.humidity)%")
            LabeledContent("Wind speed", value: wind)
            LabeledContent("UV index", value: sky.uv.formatted(.number.precision(.fractionLength(1))))
            LabeledContent("Sunrise", value: formatted(data.daily.sunrise[displayDay], "h:mm a"))
            LabeledContent("Sunset", value: formatted(data.daily.sunset[displayDay], "h:mm a"))
        }.weatherPanel()
    }
}

extension View {
    func weatherTitle() -> some View {
        font(.caption.bold()).textCase(.uppercase).tracking(0.8).foregroundStyle(.white.opacity(0.86))
    }
    func weatherPanel() -> some View {
        padding(.horizontal, 16).padding(.bottom, 13).padding(.top, 4)
            .background(Color(red: 0.035, green: 0.057, blue: 0.16).opacity(0.52),
                        in: RoundedRectangle(cornerRadius: 24,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius: 24,style:.continuous).stroke(.white.opacity(0.13),lineWidth: 1))
    }
}
