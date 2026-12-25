import SwiftUI

struct AlertsView: View {
    let place: Place
    let forecast: Forecast?
    @ObservedObject var alerts: AlertCenter
    @Environment(\.openURL) var openURL
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Alerts").font(.largeTitle.weight(.black))
                Spacer()
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await alerts.load(place) } }
                    .labelStyle(.iconOnly).frame(width: 44, height: 44)
            }.padding(.horizontal, 20)
            List {
                Section {
                    if alerts.reportFor != place {
                        ProgressView("Checking alerts")
                    } else if let message = alerts.report.message {
                        Label(message, systemImage: "exclamationmark.triangle")
                    } else if let date = alerts.report.checked {
                        if alerts.report.current.isEmpty {
                            Text("No active bulletins returned for this point.")
                        }
                        ForEach(alerts.report.current) { item in
                            NavigationLink {
                                bulletin(item)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Label(item.event, systemImage: "exclamationmark.triangle.fill")
                                        .font(.headline).foregroundStyle(item.urgent ? .orange : .primary)
                                    Text(item.headline ?? item.areaDesc ?? item.severity)
                                        .font(.subheadline).lineLimit(4)
                                    if let expiry = item.expiry {
                                        Text("Until \(expiry.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.caption).foregroundStyle(.white.opacity(0.86))
                                    }
                                }
                            }
                        }
                        Text("Checked \(date.formatted(date: .abbreviated, time: .shortened))")
                            .foregroundStyle(.white.opacity(0.86)).font(.caption)
                    } else { ProgressView("Checking alerts") }
                    Link("National Weather Service ↗", destination: URL(string: "https://www.weather.gov/")!)
                } header: {
                    Text(place.name)
                } footer: {
                    Text("Official alerts cover U.S. National Weather Service areas. Times use your device’s time zone.")
                }.listRowBackground(Color.black.opacity(0.27))

                Section {
                    if let current = alerts.monitored {
                        Label("Watching \(current.name)", systemImage: "bell.fill")
                        if !alerts.allowed {
                            Button("Allow notifications in Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            }
                        }
                        Button("Stop notifications", role: .destructive) { alerts.disable() }
                    }
                    if alerts.monitored != place {
                        Button {
                            Task { await alerts.enable(place) }
                        } label: {
                            Label(alerts.monitored == nil ? "Notify me for \(place.shortName)" : "Switch to \(place.shortName)", systemImage: "bell.badge")
                        }.disabled(alerts.busy || alerts.reportFor != place || alerts.report.checked == nil)
                    }
                    if let issue = alerts.issue {
                        Text(issue).font(.footnote)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                } header: { Text("Severe weather notifications") }
                footer: {
                    Text("Horizon saves one fixed location for warnings and Severe or Extreme NWS bulletins. It checks while open and when iOS allows background refresh. Alerts may arrive late or be missed. Keep official emergency alerts on.")
                }.listRowBackground(Color.black.opacity(0.27))

                if let forecast {
                    Section {
                        if let i = (forecast.start..<(forecast.start+24)).first(where: { forecast.hourly.weather_code[$0] >= 95 }) {
                            Label("Thunderstorms forecast \(Date(timeIntervalSince1970: forecast.hourly.time[i]).formatted(date: .abbreviated, time: .shortened))", systemImage: "cloud.bolt.rain")
                        } else {
                            Text("No thunderstorm code in this 24-hour forecast.")
                        }
                        Text("Forecast timestamp \(Date(timeIntervalSince1970: forecast.current.time).formatted(date: .abbreviated, time: .shortened))")
                            .font(.footnote).foregroundStyle(.white.opacity(0.86))
                    } header: { Text("Open-Meteo outlook") }
                    footer: { Text("Model forecast only. Check local authorities for official warnings.") }.listRowBackground(Color.black.opacity(0.27))
                }
            }
            .scrollContentBackground(.hidden)
            .listStyle(.insetGrouped)
            .refreshable { await alerts.load(place) }
            .task(id: phase) { if phase == .active { await alerts.checkPermission() } }
        }
    }

    private func bulletin(_ item: Bulletin) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(item.headline ?? item.event).font(.title2.bold())
                Text(item.areaDesc ?? place.name).foregroundStyle(.white.opacity(0.86))
                if let expiry = item.expiry {
                    Text(Date() < expiry ? "Until \(expiry.formatted())" : "Bulletin expired").bold()
                }
                if let action = item.instruction, !action.isEmpty {
                    Text(action).font(.headline).textSelection(.enabled)
                }
                Text(item.description ?? "").textSelection(.enabled)
                Link("View at weather.gov ↗", destination: URL(string: "https://www.weather.gov/")!)
            }.padding()
        }
        .background(LinearGradient(colors: forecast?.sky(nil).palette ?? [.indigo,.black], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
        .navigationTitle("NWS bulletin").navigationBarTitleDisplayMode(.inline)
    }
}
