import SwiftUI

@main
struct HorizonApp: App {
    var body: some Scene { WindowGroup { Home() } }
}

struct Home: View {
    @State private var place = UserDefaults.standard.data(forKey: "city")
        .flatMap { try? JSONDecoder().decode(Place.self, from: $0) } ?? Place.example
    @AppStorage("fahrenheit") private var fahrenheit = Locale.current.measurementSystem == .us
    @State private var forecast: Forecast?
    @State private var problem: String?
    @State private var showPlaces = false
    @State private var showRadar = false
    @State private var reload = 0
    @State private var preview: Int?
    @AppStorage("skin") private var skin = "Sky"
    @Environment(\.scenePhase) private var phase

    private var scene: Sky? {
        guard let forecast else { return nil }
        return forecast.sky(preview.flatMap { forecast.hourly.time.indices.contains($0) ? $0 : nil })
    }

    private var night: Bool { skin == "Ink" || (skin == "Sky" && scene?.daylight == false) }

    private var paper: Color {
        if night { return Color(red: 0.075, green: 0.08, blue: 0.15) }
        guard skin == "Sky", let scene else { return Color(red: 0.97, green: 0.96, blue: 0.92) }
        switch scene.code {
        case 0...1: return Color(red: 1, green: 0.85, blue: 0.23)
        case 2...48: return Color(red: 0.77, green: 0.87, blue: 0.99)
        case 71...77, 85, 86: return Color(red: 0.86, green: 0.96, blue: 1)
        case 95...99: return Color(red: 0.79, green: 0.75, blue: 1)
        default: return Color(red: 0.53, green: 0.8, blue: 0.96)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Button { showPlaces = true } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "location.fill").font(.caption)
                            Text(place.name).font(.headline).lineLimit(1)
                            Image(systemName: "chevron.down").font(.caption.bold())
                        }.frame(minHeight: 44)
                    }.accessibilityHint("Choose a city or use your location")
                    Spacer(minLength: 0)
                    Button { showRadar = true } label: {
                        Label("Radar", systemImage: "dot.radiowaves.left.and.right")
                            .font(.subheadline.bold()).frame(minHeight: 44)
                    }
                    Button(fahrenheit ? "°F" : "°C") { fahrenheit.toggle() }
                        .font(.headline).frame(width: 44, height: 44)
                        .background(.primary.opacity(0.08), in: Circle())
                        .accessibilityHint("Change temperature and wind units")
                }.padding(.horizontal, 18).padding(.vertical, 6)
                if let forecast {
                    ForecastView(data: forecast, fahrenheit: fahrenheit, problem: problem, selected: $preview, skin: $skin) {
                        reload += 1
                    }
                    .id(place.id)
                    .environment(\.timeZone, forecast.zone)
                } else if let problem {
                    ContentUnavailableView {
                        Label("Forecast unavailable", systemImage: "cloud.slash")
                    } description: { Text(problem) } actions: {
                        Button("Retry") { reload += 1 }.buttonStyle(.borderedProminent)
                    }
                } else {
                    Spacer()
                    ProgressView("Loading forecast")
                    Spacer()
                }
            }
            .foregroundStyle(.primary)
            .background(paper.ignoresSafeArea())
            .tint(.primary)
            .preferredColorScheme(night ? .dark : .light)
            .sheet(isPresented: $showPlaces) {
                Cities { selected in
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
            }
            .sheet(isPresented: $showRadar) { Radar(place: place) }
            .task(id: "\(place.id)-\(reload)") { await refresh() }
            .onChange(of: phase) { _, value in
                if value == .active, let forecast, Date().timeIntervalSince1970 - forecast.current.time > 1800 {
                    reload += 1
                }
            }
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
