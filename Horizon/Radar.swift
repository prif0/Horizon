import SwiftUI
import MapKit

struct Radar: View {
    let place: Place
    @Environment(\.dismiss) private var dismiss
    @State private var frames: [Frame] = []
    @State private var index = 0
    @State private var error: String?
    @State private var playing = false
    @State private var refresh = 0
    @Environment(\.scenePhase) private var phase

    struct Frame: Decodable { let path: String; let time: Double }
    struct Feed: Decodable {
        struct RadarData: Decodable { let past: [Frame] }
        let radar: RadarData
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if frames.indices.contains(index) {
                    HStack {
                        Text(place.name).font(.headline).lineLimit(1)
                        Spacer()
                        Text(Date(timeIntervalSince1970: frames[index].time), style: .time)
                            .monospacedDigit()
                    }
                    RadarMap(place: place, path: frames[index].path)
                        .clipShape(RoundedRectangle(cornerRadius: 22))
                        .overlay(alignment: .topLeading) {
                            Text("Past radar · Local device time").font(.caption.bold())
                                .padding(10).background(.regularMaterial, in: Capsule()).padding(12)
                        }
                    HStack {
                        Button { playing.toggle() } label: {
                            Image(systemName: playing ? "pause.fill" : "play.fill")
                                .frame(width: 44, height: 44)
                        }.accessibilityLabel(playing ? "Pause radar" : "Play past radar")
                        Slider(value: Binding(get: { Double(index) }, set: {
                            index = Int($0); playing = false
                        }), in: 0...Double(max(1,frames.count-1)), step: 1)
                        .accessibilityLabel("Radar frame")
                        Button("Latest") { playing = false; index = frames.count-1 }
                    }
                } else if let error {
                    ContentUnavailableView {
                        Label("Radar unavailable", systemImage: "antenna.radiowaves.left.and.right.slash")
                    } description: { Text(error) } actions: { Button("Retry") { refresh += 1 } }
                } else {
                    Spacer()
                    ProgressView("Loading radar").frame(maxWidth: .infinity)
                    Spacer()
                }
                Text("Coverage varies. An empty map can mean missing data. Check local authorities for warnings.")
                    .font(.caption).foregroundStyle(.secondary)
                Link("Radar by RainViewer ↗", destination: URL(string: "https://www.rainviewer.com/")!)
                    .font(.footnote.bold())
            }
            .padding()
            .navigationTitle("Precipitation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Refresh", systemImage: "arrow.clockwise") { refresh += 1 }
                }
            }
            .onChange(of: phase) { _, value in if value != .active { playing = false } }
            .task(id: refresh) {
                playing = false
                error = nil
                frames = []
                do {
                    let data = try await Service.fetch("https://api.rainviewer.com/public/weather-maps.json", as: Feed.self)
                    let valid = data.radar.past.filter { $0.path.hasPrefix("/v2/radar/") }
                    guard valid.count > 1 else { throw URLError(.cannotParseResponse) }
                    guard !Task.isCancelled else { return }
                    frames = valid
                    index = frames.count - 1
                } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
            }
            .task(id: playing) {
                while playing && !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(1.3)) } catch { return }
                    guard !frames.isEmpty else { return }
                    index = (index + 1) % frames.count
                }
            }
        }
    }
}

struct RadarMap: UIViewRepresentable {
    let place: Place
    let path: String
    final class Coordinator: NSObject, MKMapViewDelegate {
        var path = ""
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let tiles = overlay as? MKTileOverlay else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKTileOverlayRenderer(tileOverlay: tiles)
            renderer.alpha = 0.78
            return renderer
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.isPitchEnabled = false
        map.isRotateEnabled = false
        map.pointOfInterestFilter = .excludingAll
        let point = MKPointAnnotation()
        point.coordinate = .init(latitude: place.latitude, longitude: place.longitude)
        point.title = place.name
        map.addAnnotation(point)
        map.setRegion(MKCoordinateRegion(center: point.coordinate, latitudinalMeters: 440000, longitudinalMeters: 440000), animated: false)
        return map
    }
    func updateUIView(_ map: MKMapView, context: Context) {
        guard context.coordinator.path != path else { return }
        context.coordinator.path = path
        map.removeOverlays(map.overlays)
        let tiles = MKTileOverlay(urlTemplate: "https://tilecache.rainviewer.com\(path)/256/{z}/{x}/{y}/2/1_1.png")
        tiles.maximumZ = 7
        map.addOverlay(tiles, level: .aboveRoads)
    }
}
