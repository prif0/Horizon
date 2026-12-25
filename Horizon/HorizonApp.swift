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
    enum Panel: String { case weather, radar, alerts, places }
    @State private var panel: Panel = .weather
    @State private var settingsOpen = false
    @AppStorage("puffLevel") private var puff = 0.8
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduced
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
            ZStack {
                LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea().animation(reduced ? nil : .smooth(duration: 0.6), value: palette)
                weather
                    .opacity(panel == .weather ? 1 : 0)
                    .allowsHitTesting(panel == .weather)
                    .accessibilityHidden(panel != .weather)
                if panel != .weather {
                    page.id(panel)
                        .transition(reduced ? .opacity : .opacity.combined(with: .offset(y: 14)))
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) { dock }
            .foregroundStyle(.white)
            .tint(.white)
            .sheet(isPresented: $settingsOpen) { settings.tint(.cyan) }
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
                if let city = Place(link: url) { settingsOpen = false; choose(city) }
            }
            .onAppear {
                handleAlert()
                #if DEBUG && targetEnvironment(simulator)
                if let page = ProcessInfo.processInfo.environment["HORIZON_PAGE"], let initial = Panel(rawValue: page) {
                    panel = initial
                }
                #endif
            }
            .onReceive(NotificationCenter.default.publisher(for: .showBulletin)) { _ in handleAlert() }
        }
        .fontDesign(.rounded)
        .fontWeight(puff > 0.88 ? .bold : puff > 0.45 ? .semibold : .regular)
        .preferredColorScheme(.dark)
    }

    private var weather: some View {
        VStack(spacing: 0) {
            header
            if let forecast {
                ForecastView(place: place, data: forecast, fahrenheit: fahrenheit, problem: problem,
                             selected: $preview, bulletin: active.first,
                             openAlert: { switchTo(.alerts) }, reload: { reload += 1 })
                    .id(place.id).environment(\.timeZone, forecast.zone)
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
    }

    @ViewBuilder private var page: some View {
        switch panel {
        case .weather: EmptyView()
        case .places: Cities(place: place, select: choose)
        case .radar: Radar(place: place)
        case .alerts: AlertsView(place: place, forecast: forecast, alerts: alerts)
        }
    }

    private func switchTo(_ destination: Panel) {
        withAnimation(reduced ? nil : .spring(duration: 0.34, bounce: 0.11)) { panel = destination }
    }

    private func handleAlert() {
        if let location = AlertDelegate.openPlace {
            AlertDelegate.openPlace = nil
            settingsOpen = false
            choose(location)
            panel = .alerts
        }
    }

    private func choose(_ selected: Place) {
        switchTo(.weather)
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
            Button { switchTo(.places) } label: {
                HStack(spacing: 6) {
                    Image(systemName: place.name == "My location" ? "location.fill" : "mappin").font(.caption.bold())
                    Text(place.shortName).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "chevron.down").font(.caption.bold())
                }.frame(minHeight: 44)
            }.accessibilityHint("Select a city")
            Spacer(minLength: 8)
            Button { settingsOpen = true } label: {
                Image(systemName: "ellipsis").font(.headline.bold()).frame(width: 44,height: 44)
                    .background(.white.opacity(0.12), in: Circle())
            }.accessibilityLabel("Weather settings")
        }.padding(.horizontal, 20).padding(.vertical, 5).frame(maxWidth: 680)
    }

    private var dock: some View {
        HStack(spacing: 0) {
            dockButton("Weather", "cloud.sun.fill", .weather)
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
        Button { switchTo(item) } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.headline).symbolEffect(.bounce, value: !reduced && panel == item)
                Text(text).font(.caption2.bold()).lineLimit(1).minimumScaleFactor(0.75)
            }.frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
                .background {
                    if panel == item {
                        Capsule().fill(.white.opacity(0.20)).matchedGeometryEffect(id: "current", in: highlight)
                    }
                }
        }.buttonStyle(.plain).accessibilityAddTraits(panel == item ? .isSelected : [])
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
                Section { PuffControls() }
                Section("Widgets") {
                    Text("Add Horizon from the Home Screen or Lock Screen widget gallery. Edit each widget to choose its own city and units. Tap it to open that city.")
                }
                Section("Weather alerts") {
                    Text("Open Alerts to check official U.S. bulletins and turn on notifications for one place. iOS controls background refresh.")
                }
                Section {
                    Text("City searches and forecasts use Open-Meteo. Alert checks send the selected coordinates to the National Weather Service. Radar uses Apple Maps, Iowa State IEM and RainViewer.")
                } footer: { Text("Horizon 3.0") }
            }
            .navigationTitle("Weather settings")
            .toolbar { Button("Done") { settingsOpen = false } }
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
    let place: Place
    let select: (Place) -> Void
    @State private var query = ""
    @State private var results: [Place] = []
    @State private var message: String?
    @StateObject private var position = Position()
    @AppStorage("saved") private var saved = Data()
    @FocusState private var searching: Bool
    var recent: [Place] { (try? JSONDecoder().decode([Place].self, from: saved)) ?? [] }

    private func save(_ cities: [Place]) {
        saved = (try? JSONEncoder().encode(cities)) ?? saved
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Text("Places").font(.largeTitle.weight(.black))
                HStack {
                    Image(systemName: "magnifyingglass")
                    TextField("City or postal code", text: $query, prompt: Text("City or postal code").foregroundColor(.white.opacity(0.8))).focused($searching)
                        .autocorrectionDisabled().submitLabel(.search)
                    if !query.isEmpty {
                        Button("Clear", systemImage: "xmark.circle.fill") { query = "" }.labelStyle(.iconOnly)
                    }
                }.padding(.horizontal, 16).frame(minHeight: 52).background(.black.opacity(0.26), in: Capsule())
                Button { position.locate() } label: {
                    Label(position.locating ? "Locating…" : "Use my location", systemImage: "location.fill")
                        .frame(minHeight: 44)
                }.disabled(position.locating)
                if let error = position.error { Text(error) }
                if let message { Text(message) }
                if !query.isEmpty {
                    ForEach(results) { city in
                        row(city, result: true)
                    }
                }
                Text("Saved · \(recent.count)").weatherTitle()
                if recent.isEmpty {
                    Text("Search for a place and tap + to keep it here.").foregroundStyle(.white.opacity(0.85))
                }
                ForEach(recent) { city in row(city, result: false) }
                Text("Forecasts use Open-Meteo. Your location is optional and rounded to about a kilometer. A simulated location may be reported while Locus is active.")
                    .font(.footnote).foregroundStyle(.white.opacity(0.82))
            }.padding(18).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: position.place) { _, city in if let city { select(city) } }
        .task(id: query) {
            results = []
            message = nil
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

    private func row(_ city: Place, result: Bool) -> some View {
        let exists = recent.contains { $0.id == city.id }
        return HStack {
            Button {
                if !exists { save([city] + recent) }
                select(city)
            } label: {
                HStack {
                    Image(systemName: city.id == place.id ? "checkmark.circle.fill" : "mappin")
                        .foregroundStyle(.cyan)
                    Text(city.name).multilineTextAlignment(.leading)
                    Spacer()
                }.frame(minHeight: 52).contentShape(Rectangle())
            }.buttonStyle(LiftStyle(depth: 0.22))
            Button {
                save(result ? [city] + recent : recent.filter { $0.id != city.id })
                if result { query = ""; searching = true }
            } label: {
                Image(systemName: result ? (exists ? "checkmark" : "plus.circle.fill") : "minus.circle")
                    .font(.title3).frame(width: 44,height: 44)
            }.disabled(result && exists).accessibilityLabel((result ? "Save " : "Remove ") + city.name)
        }.padding(.top, 7).weatherPanel()
    }
}
