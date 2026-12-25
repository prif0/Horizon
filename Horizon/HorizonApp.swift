import SwiftUI

@main
struct HorizonApp: App {
    @UIApplicationDelegateAdaptor(AlertDelegate.self) var delegate
    var body: some Scene {
        WindowGroup { Home() }
            .backgroundTask(.appRefresh("dev.ipavault.horizon.weather")) {
                await AlertCenter.shared.backgroundCheck()
            }
    }
}

struct Home: View {
    @State private var place = UserDefaults.standard.data(forKey: "city")
        .flatMap { try? JSONDecoder().decode(Place.self, from: $0) } ?? Place.example
    @AppStorage("fahrenheit") private var fahrenheit = Locale.current.measurementSystem == .us
    @State private var forecast: Forecast?
    @State private var problem: String?
    enum Panel: String, Identifiable {
        case radar, alerts, places, settings
        var id: String { rawValue }
    }
    @State private var panel: Panel?
    @StateObject private var alerts = AlertCenter.shared
    @State private var reload = 0
    @State private var preview: Int?
    @AppStorage("skin") private var skin = "Sky"
    @Environment(\.scenePhase) private var phase

    private var scene: Sky? {
        guard let forecast else { return nil }
        return forecast.sky(preview.flatMap { forecast.hourly.time.indices.contains($0) ? $0 : nil })
    }

    private var palette: [Color] {
        if skin == "Ink" { return [.black,Color(red: 0.15,green: 0.15,blue: 0.2),.black] }
        if skin == "Paper" { return [Color(red: 0.5,green: 0.2,blue: 0.08),Color(red: 0.77,green: 0.34,blue: 0.16),Color(red: 0.45,green: 0.18,blue: 0.09)] }
        return scene?.palette ?? [.indigo,.blue,.indigo]
    }
    private var active: [Bulletin] { alerts.reportFor == place ? alerts.report.current : [] }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                if let forecast {
                    ForecastView(data: forecast, fahrenheit: fahrenheit, problem: problem,
                                 selected: $preview, bulletin: active.first,
                                 openAlert: { panel = .alerts }, reload: { reload += 1 })
                        .id(place.id)
                        .environment(\.timeZone, forecast.zone)
                } else if let problem {
                    ContentUnavailableView {
                        Label("Forecast unavailable", systemImage: "cloud.slash")
                    } description: { Text(problem) } actions: {
                        Button("Retry") { reload += 1 }.buttonStyle(.bordered)
                    }
                } else {
                    Spacer()
                    ProgressView("Loading forecast")
                    Spacer()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) { dock }
            .background {
                LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
            }
            .foregroundStyle(.white)
            .tint(.white)
            .sheet(item: $panel) { item in
                Group {
                    switch item {
                    case .places: Cities(select: choose)
                    case .radar: Radar(place: place)
                    case .alerts: AlertsView(place: place, forecast: forecast, alerts: alerts)
                    case .settings: settings
                    }
                }.tint(.cyan)
            }
            .task(id: "\(place.id)-\(reload)") { await refresh() }
            .task(id: "\(place.id)-\(phase)-\(reload)") {
                guard phase == .active else { return }
                while !Task.isCancelled {
                    await alerts.load(place)
                    if let monitored = alerts.monitored, monitored != place {
                        await alerts.backgroundCheck()
                    }
                    do { try await Task.sleep(for: .seconds(180)) } catch { return }
                    if let forecast, Date().timeIntervalSince1970 - forecast.current.time > 1800 {
                        reload += 1
                        return
                    }
                }
            }
            .onChange(of: phase) { _, value in
                if value == .background { alerts.schedule() }
                if value == .active, let forecast, Date().timeIntervalSince1970 - forecast.current.time > 1800 { reload += 1 }
            }
            .onOpenURL { url in
                if let city = Place(link: url) { panel = nil; choose(city) }
            }
            .onAppear { handleAlert() }
            .onReceive(NotificationCenter.default.publisher(for: .showBulletin)) { _ in handleAlert() }
        }
        .preferredColorScheme(.dark)
    }

    private func handleAlert() {
        if let location = AlertDelegate.openPlace {
            AlertDelegate.openPlace = nil
            choose(location)
            panel = .alerts
        }
    }

    private func choose(_ selected: Place) {
        if selected != place {
            preview = nil
            forecast = nil
            problem = nil
            place = selected
            if selected.name != "My location" {
                UserDefaults.standard.set(try? JSONEncoder().encode(selected), forKey: "city")
            }
        } else { reload += 1 }
    }

    private var header: some View {
        HStack {
            Button(fahrenheit ? "°F" : "°C") { fahrenheit.toggle() }
                .font(.headline).frame(width: 44,height: 44)
                .background(.white.opacity(0.12), in: Circle())
                .accessibilityHint("Change temperature and wind units")
            Spacer(minLength: 8)
            Button { panel = .places } label: {
                HStack(spacing: 6) {
                    Image(systemName: place.name == "My location" ? "location.fill" : "mappin").font(.caption.bold())
                    Text(place.shortName).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "chevron.down").font(.caption.bold())
                }.frame(minHeight: 44)
            }.accessibilityHint("Select a city")
            Spacer(minLength: 8)
            Button { panel = .settings } label: {
                Image(systemName: "ellipsis").font(.headline.bold()).frame(width: 44,height: 44)
                    .background(.white.opacity(0.12), in: Circle())
            }.accessibilityLabel("Weather settings")
        }.padding(.horizontal, 20).padding(.vertical, 5).frame(maxWidth: 680)
    }

    private var dock: some View {
        HStack(spacing: 0) {
            dockButton("Radar", "map.fill", .radar)
            dockButton("Alerts", active.isEmpty ? "bell.fill" : "exclamationmark.triangle.fill", .alerts)
                .foregroundStyle(active.isEmpty ? Color.white : .yellow)
            dockButton("Places", "list.bullet", .places)
        }
        .padding(5)
        .modifier(DockGlass())
        .frame(maxWidth: 440)
        .padding(.horizontal, 22).padding(.vertical, 5)
    }

    private func dockButton(_ text: String, _ icon: String, _ item: Panel) -> some View {
        Button { panel = item } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.headline)
                Text(text).font(.caption2.weight(.semibold))
            }.frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var settings: some View {
        NavigationStack {
            Form {
                Picker("Temperature", selection: $fahrenheit) {
                    Text("°C · km/h").tag(false)
                    Text("°F · mph").tag(true)
                }
                Picker("Appearance", selection: $skin) {
                    Text("Weather").tag("Sky")
                    Text("Sunset").tag("Paper")
                    Text("Ink").tag("Ink")
                }
                Section("Widgets") {
                    Text("Add Horizon from the Home Screen or Lock Screen widget gallery. Edit each widget to choose its own city and units. Tap it to open that city.")
                }
                Section("Weather alerts") {
                    Text("Open Alerts to check official U.S. bulletins and turn on notifications for one place. iOS controls background refresh.")
                }
                Section {
                    Text("City searches and forecasts use Open-Meteo. Alert checks send the selected coordinates to the National Weather Service. Radar uses Apple Maps and RainViewer.")
                } footer: { Text("Horizon 2.0") }
            }
            .navigationTitle("Weather settings")
            .toolbar { Button("Done") { panel = nil } }
        }
    }

    private func refresh() async {
        let selected = place
        problem = nil
        let cache = URL.cachesDirectory.appending(path: "last-weather.json")
        if forecast == nil, selected.name != "My location",
           let raw = try? Data(contentsOf: cache),
           let prior = try? JSONDecoder().decode(Snapshot.self, from: raw),
           prior.place == place, (try? prior.forecast.validate()) != nil {
            forecast = prior.forecast
            problem = "Updating saved forecast…"
        }
        do {
            let fresh = try await Service.forecast(selected)
            guard !Task.isCancelled, selected == place else { return }
            preview = nil
            forecast = fresh
            problem = nil
            if place.name != "My location" {
                try? JSONEncoder().encode(Snapshot(place: place, forecast: fresh)).write(to: cache, options: .atomic)
            }
        } catch {
            guard !Task.isCancelled, selected == place else { return }
            problem = forecast == nil ? "Check your connection or select another city." : "Offline · Showing the last forecast"
        }
    }
    struct Snapshot: Codable { let place: Place; let forecast: Forecast }
}

private struct DockGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @ViewBuilder func body(content: Content) -> some View {
        if opaque { content.background(Color.black, in: Capsule()) }
        else if #available(iOS 26.0, *) { content.glassEffect(.regular, in: Capsule()) }
        else { content.background(.regularMaterial, in: Capsule()) }
    }
}

struct Cities: View {
    let select: (Place) -> Void
    @State private var query = ""
    @State private var results: [Place] = []
    @State private var message: String?
    @StateObject private var position = Position()
    @Environment(\.dismiss) private var dismiss
    @AppStorage("saved") private var saved = Data()
    var recent: [Place] { (try? JSONDecoder().decode([Place].self, from: saved)) ?? [] }

    var body: some View {
        NavigationStack {
            List {
                Button { position.locate() } label: {
                    Label(position.locating ? "Locating…" : "Use my location", systemImage: "location.fill")
                }.disabled(position.locating)
                if let error = position.error { Text(error) }
                if let message { Text(message).foregroundStyle(.secondary) }
                Section(query.isEmpty ? "Recent cities" : "Search results") {
                    ForEach(query.isEmpty ? recent : results) { city in
                        Button(city.name) {
                            let cities = [city] + recent.filter { $0.id != city.id }
                            saved = (try? JSONEncoder().encode(Array(cities.prefix(10)))) ?? saved
                            select(city)
                            dismiss()
                        }
                    }
                }
                Text("Forecasts use Open-Meteo. Location is optional and rounded to about a kilometer. While Locus is active, your phone may report a simulated location.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Places")
            .searchable(text: $query, prompt: "City or postal code")
            .toolbar { Button("Done") { dismiss() } }
            .onChange(of: position.place) { _, city in
                if let city { select(city); dismiss() }
            }
            .task(id: query) {
                message = nil
                results = []
                guard query.count > 1 else { return }
                do {
                    try await Task.sleep(for: .milliseconds(320))
                    let matches = try await Service.search(query)
                    guard !Task.isCancelled else { return }
                    results = matches
                    if results.isEmpty { message = "No cities found." }
                } catch { if !Task.isCancelled { message = "City search unavailable." } }
            }
        }
    }
}
