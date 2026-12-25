import SwiftUI
import Charts

struct ForecastView: View {
    let data: Forecast
    let fahrenheit: Bool
    let problem: String?
    @Binding var selected: Int?
    @Binding var skin: String
    let reload: () -> Void
    @State private var day = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    private var sky: Sky { data.sky(selected) }
    private var accent: Color { scheme == .dark ? Color(red: 1, green: 0.58, blue: 0.31) : Color(red: 0.47, green: 0.12, blue: 0.03) }
    private var hours: [Int] {
        if day == 0 { return Array(data.start..<(data.start + 24)) }
        return data.hourly.time.indices.filter { data.hourly.time[$0] >= data.daily.time[day] && data.hourly.time[$0] < data.daily.time[day+1] }
    }
    private func reading(_ index: Int) -> Sky {
        data.sky(index == data.start ? nil : index)
    }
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
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let problem {
                        Button { reload() } label: {
                            Label(problem, systemImage: "arrow.clockwise").font(.footnote.bold())
                        }.padding(.bottom, 10)
                    }
                    hero.id("top")
                    Divider()
                    timeline
                    Divider()
                    week
                    Divider()
                    measurements
                    Picker("Appearance", selection: $skin) {
                        ForEach(["Sky", "Paper", "Ink"], id: \.self) { Text($0).tag($0) }
                    }.pickerStyle(.segmented)
                    HStack {
                        Link("Weather by Open-Meteo ↗", destination: URL(string: "https://open-meteo.com/")!)
                        Spacer()
                        Button { reload() } label: {
                            Label("Refresh", systemImage: "arrow.clockwise").frame(minHeight: 44)
                        }
                    }.font(.footnote.bold()).padding(.top, 12)
                    Text("Forecast issued for \(formatted(data.current.time, "MMM d, HH:mm")) · \(data.timezone.replacingOccurrences(of: "_", with: " "))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 22).padding(.bottom, 30)
                .frame(maxWidth: 670).frame(maxWidth: .infinity)
            }
            .onChange(of: day) { _, _ in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) { scroll.scrollTo("top", anchor: .top) }
            }
            .onChange(of: data.current.time) { _, _ in selected = nil; day = 0 }
            .refreshable { reload() }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }

    private var displayDay: Int {
        data.daily.time.lastIndex(where: { $0 <= sky.time.timeIntervalSince1970 }) ?? 0
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(selected == nil ? "NOW" : formatted(sky.time.timeIntervalSince1970, "EEE d MMM · HH:mm").uppercased())
                    .font(.caption.bold().monospaced()).tracking(1.2)
                Spacer()
                if selected != nil {
                    Button("Back to now") { selected = nil; day = 0 }
                        .font(.subheadline.bold()).foregroundStyle(accent)
                }
            }.frame(minHeight: 44)
            ZStack(alignment: .leading) {
                GeometryReader { proxy in
                    SkyScene(sky: sky)
                        .frame(width: proxy.size.width * 0.68, height: proxy.size.height)
                        .offset(x: proxy.size.width * 0.38, y: -16)
                        .accessibilityHidden(true)
                }
                Text(temp(sky.temperature))
                    .font(.system(size: 167, weight: .black).width(.compressed))
                    .tracking(-5)
                    .shadow(color: Color.primary.opacity(0.32), radius: 0, x: 1, y: 3)
                    .shadow(color: Color.primary.opacity(0.18), radius: 0, x: 2, y: 6)
                    .minimumScaleFactor(0.45).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 122)
                    .offset(y: 28)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                    .animation(reduceMotion ? nil : .snappy, value: selected)
                    .accessibilityLabel("\(temp(sky.temperature)) \(fahrenheit ? "Fahrenheit" : "Celsius")")
            }.frame(height: 211)
            Text(sky.condition).font(.system(.largeTitle, design: .rounded, weight: .heavy))
            Text("Feels like \(temp(sky.apparent))   ↑ \(temp(data.daily.temperature_2m_max[displayDay]))   ↓ \(temp(data.daily.temperature_2m_min[displayDay]))")
                .font(.headline).foregroundStyle(.secondary)
            if selected == nil, let next = hours.first(where: { data.hourly.weather_code[$0] >= 95 }) {
                Label("Thunderstorms forecast around " + formatted(data.hourly.time[next], "ha"),
                      systemImage: "cloud.bolt.fill").font(.subheadline.bold()).padding(.top, 8)
            } else if selected == nil, let next = hours.dropFirst().first(where: { data.hourly.precipitation_probability[$0] >= 50 }) {
                Text("Precipitation likely around " + formatted(data.hourly.time[next], "ha"))
                    .font(.subheadline.bold()).padding(.top, 8)
            }
            HStack {
                Label("\(sky.rain)%", systemImage: "drop.fill").accessibilityLabel("Precipitation chance \(sky.rain) percent")
                Spacer()
                Label(wind, systemImage: "wind")
                Spacer()
                Label("UV \(Int(sky.uv.rounded()))", systemImage: "sun.max")
            }
            .font(.subheadline.bold().monospacedDigit())
            .padding(.vertical, 19).foregroundStyle(.primary, accent)
        }
    }

    private var timeline: some View {
        let indices = hours
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(day == 0 ? "Next 24 hours" : formatted(data.daily.time[day], "EEEE"))
                    .font(.title3.bold())
                Spacer()
                Label("Slide time", systemImage: "arrow.left.and.right").font(.caption.bold()).foregroundStyle(.secondary)
            }
            Chart(indices, id: \.self) { i in
                let value = reading(i).temperature
                LineMark(x: .value("Hour", i), y: .value("Temperature", fahrenheit ? value * 1.8 + 32 : value))
                    .interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 3)).foregroundStyle(accent)
                if i == (selected ?? data.start) {
                    RuleMark(x: .value("Hour", i)).foregroundStyle(.secondary)
                    PointMark(x: .value("Hour", i), y: .value("Temperature", fahrenheit ? value * 1.8 + 32 : value))
                        .symbolSize(80).foregroundStyle(.primary)
                }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis(.hidden)
            .chartXSelection(value: Binding<Int?>(get: { selected }, set: { x in
                if let x, indices.contains(x) { selected = x == data.start ? nil : x }
            }))
            .frame(height: 90)
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(indices, id: \.self) { i in
                            hourButton(i).id(i)
                        }
                    }
                }
                .onChange(of: selected) { _, i in reader.scrollTo(i ?? data.start, anchor: .center) }
            }
        }.padding(.vertical, 18)
    }

    private func hourButton(_ i: Int) -> some View {
        let active = (selected ?? data.start) == i
        let hour = reading(i)
        return Button { selected = i == data.start ? nil : i } label: {
            VStack(spacing: 7) {
                Text(i == data.start ? "Now" : formatted(data.hourly.time[i], "ha")).font(.caption.weight(.medium))
                Image(systemName: Sky.symbol(hour.code, daylight: hour.daylight)).frame(height: 21)
                Text(temp(hour.temperature)).font(.headline.bold())
                Text("\(hour.rain)%").font(.caption2.monospacedDigit())
            }
            .frame(minWidth: 52).padding(.vertical, 10)
            .foregroundStyle(active ? Color(uiColor: .systemBackground) : Color.primary)
            .background(active ? Color.primary : Color.clear, in: Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
    }

    private var week: some View {
        let d = data.daily
        return VStack(alignment: .leading, spacing: 0) {
            Text("Seven days").font(.title2.bold()).padding(.bottom, 10)
            ForEach(0..<7, id: \.self) { i in
                Button {
                    day = i
                    selected = i == 0 ? nil : hours.first(where: { formatted(data.hourly.time[$0], "HH") == "12" }) ?? hours.first
                } label: {
                    HStack(spacing: 8) {
                        Text(i == 0 ? "Today" : formatted(d.time[i], "EEE d")).fontWeight(.semibold)
                        Spacer()
                        Image(systemName: Sky.symbol(d.weather_code[i])).frame(width: 26)
                        Text("\(d.precipitation_probability_max[i])%").font(.caption.bold()).frame(minWidth: 38)
                        Text(temp(d.temperature_2m_min[i])).foregroundStyle(.secondary).frame(minWidth: 42)
                        Text(temp(d.temperature_2m_max[i])).bold().frame(minWidth: 42)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .monospacedDigit().frame(minHeight: 51).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(i == day ? accent : .primary)
            }
        }.padding(.vertical, 18)
    }

    private var measurements: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Details").font(.title2.bold())
            LabeledContent("Humidity", value: "\(sky.humidity)%")
            LabeledContent("Wind speed", value: wind)
            LabeledContent("UV index", value: sky.uv.formatted(.number.precision(.fractionLength(1))))
            LabeledContent("Sunrise", value: formatted(data.daily.sunrise[displayDay], "HH:mm"))
            LabeledContent("Sunset", value: formatted(data.daily.sunset[displayDay], "HH:mm"))
        }.padding(.vertical, 18)
    }
}
