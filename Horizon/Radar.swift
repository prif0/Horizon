import SwiftUI
import MapKit

struct Radar: View {
    let place: Place
    enum Layer: String, CaseIterable {
        case radar = "NEXRAD", total = "1 h total", global = "Global"
    }
    @State private var layer: Layer
    @State private var frames: [Frame] = []
    @State private var index = 0
    @State private var error: String?
    @State private var playing = false
    @State private var refresh = 0
    @State private var opacity = 0.78
    @State private var failedTile = false
    @Environment(\.scenePhase) private var phase

    init(place: Place) {
        self.place = place
        // Approximate coverage. Both sources remain available at the boundary.
        let us = (24...49.5).contains(place.latitude) && (-125 ... -66).contains(place.longitude)
        _layer = State(initialValue: us ? .radar : .global)
    }

    struct Frame: Decodable {
        let path: String
        let time: Double
        var template: String {
            if path.hasPrefix("/v2/radar/") {
                return "https://tilecache.rainviewer.com\(path)/256/{z}/{x}/{y}/2/1_1.png"
            }
            return "https://mesonet.agron.iastate.edu/cache/tile.py/1.0.0/\(path)/{z}/{x}/{y}.png"
        }
        static let loop = stride(from: 55, through: 0, by: -5).map { minutes in
            Frame(path: minutes == 0 ? "nexrad-n0q" : String(format: "nexrad-n0q-m%02dm", minutes),
                  time: Double(-minutes))
        }
    }
    struct Feed: Decodable {
        struct RadarData: Decodable { let past: [Frame] }
        let radar: RadarData
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Radar").font(.largeTitle.weight(.black))
                Spacer()
                Text(place.shortName).lineLimit(1)
                Button("Refresh", systemImage: "arrow.clockwise") { refresh += 1 }
                    .labelStyle(.iconOnly).frame(width: 44,height: 44)
            }
            Picker("Radar layer", selection: $layer) {
                ForEach(Layer.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            if frames.indices.contains(index) {
                let frame = frames[index]
                RadarMap(place: place, frame: frame, opacity: opacity, failed: $failedTile)
                    .id(refresh)
                    .clipShape(RoundedRectangle(cornerRadius: 26))
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 8) {
                            Group {
                                if layer == .global { Text(Date(timeIntervalSince1970: frame.time), style: .time) }
                                else if layer == .total { Text("Last hour · accumulation") }
                                else { Text(frame.time == 0 ? "Latest · reflectivity" : "\(Int(-frame.time)) min ago") }
                            }.font(.subheadline.bold()).monospacedDigit()
                            if failedTile { Text("Some tiles unavailable").font(.caption).foregroundStyle(.yellow) }
                        }.padding(10).background(.black.opacity(0.67), in: RoundedRectangle(cornerRadius: 17)).padding(12)
                    }
                controls
            } else if let error {
                ContentUnavailableView {
                    Label("Radar unavailable", systemImage: "antenna.radiowaves.left.and.right.slash")
                } description: { Text(error) } actions: { Button("Retry") { refresh += 1 } }
            } else {
                Spacer()
                ProgressView("Loading radar")
                Spacer()
            }
            HStack(alignment: .top) {
                if layer == .global {
                    Link("RainViewer ↗", destination: URL(string: "https://www.rainviewer.com/")!)
                    Text("Device time. Coverage varies.")
                } else {
                    Link("Iowa State IEM ↗", destination: URL(string: "https://mesonet.agron.iastate.edu/ogc/")!)
                    Text("Contiguous US. Coverage varies.")
                }
            }.font(.caption)
            Text("Blank areas can mean missing data.").font(.caption)
        }
        .padding(.horizontal, 16).padding(.bottom, 6)
        .frame(maxWidth: 900)
        .onChange(of: phase) { _, value in if value != .active { playing = false } }
        .task(id: "\(layer.rawValue)-\(refresh)") { await load() }
        .task(id: playing) {
            while playing && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(index == frames.count-1 ? 1.8 : 1.1)) } catch { return }
                guard !frames.isEmpty else { return }
                index = (index + 1) % frames.count
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 2) {
            if frames.count > 1 {
                HStack {
                    Button { playing.toggle() } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel(playing ? "Pause radar" : "Play past radar")
                    Slider(value: Binding(get: { Double(index) }, set: {
                        index = Int($0); playing = false
                    }), in: 0...Double(max(1,frames.count-1)), step: 1)
                    .accessibilityLabel("Radar frame")
                    Button("Latest") { playing = false; index = frames.count-1 }
                }
            }
            HStack {
                Text("Opacity").font(.subheadline)
                Slider(value: $opacity, in: 0.15...1).accessibilityLabel("Radar opacity")
                Text(opacity, format: .percent.precision(.fractionLength(0))).font(.caption.monospacedDigit())
            }
        }.tint(.cyan).padding(.top, 7).weatherPanel()
    }

    private func load() async {
        playing = false
        error = nil
        failedTile = false
        frames = []
        switch layer {
        case .total: frames = [Frame(path: "q2-n1p", time: 0)]
        case .radar: frames = Frame.loop
        case .global:
            do {
                let data = try await Service.fetch("https://api.rainviewer.com/public/weather-maps.json", as: Feed.self)
                let valid = data.radar.past.filter { $0.path.hasPrefix("/v2/radar/") }
                guard valid.count > 1 else { throw URLError(.cannotParseResponse) }
                guard !Task.isCancelled else { return }
                frames = valid
            } catch { if !Task.isCancelled { self.error = error.localizedDescription }; return }
        }
        index = frames.count - 1
    }
}

private final class RadarTiles: MKTileOverlay {
    var reportFailure: (() -> Void)?
    override func loadTile(at path: MKTileOverlayPath, result: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        super.loadTile(at: path) { [weak self] data, error in
            if let error, (error as NSError).code != NSURLErrorCancelled {
                DispatchQueue.main.async { self?.reportFailure?() }
            }
            result(data, error)
        }
    }
}

struct RadarMap: UIViewRepresentable {
    let place: Place
    let frame: Radar.Frame
    let opacity: Double
    @Binding var failed: Bool
    final class Coordinator: NSObject, MKMapViewDelegate {
        var path = ""
        var opacity = 0.78
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let tiles = overlay as? MKTileOverlay else { return MKOverlayRenderer(overlay: overlay) }
            let renderer = MKTileOverlayRenderer(tileOverlay: tiles)
            renderer.alpha = opacity
            return renderer
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        map.overrideUserInterfaceStyle = .dark
        map.isPitchEnabled = false
        map.isRotateEnabled = false
        map.pointOfInterestFilter = .excludingAll
        let point = MKPointAnnotation()
        point.coordinate = .init(latitude: place.latitude, longitude: place.longitude)
        point.title = place.name
        map.addAnnotation(point)
        map.setRegion(MKCoordinateRegion(center: point.coordinate, latitudinalMeters: 300000, longitudinalMeters: 300000), animated: false)
        return map
    }
    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.opacity = opacity
        if coordinator.path == frame.path {
            for overlay in map.overlays { map.renderer(for: overlay)?.alpha = opacity }
            return
        }
        coordinator.path = frame.path
        let old = map.overlays
        let tiles = RadarTiles(urlTemplate: frame.template)
        tiles.maximumZ = frame.path.hasPrefix("/") ? 7 : 11
        let path = frame.path
        tiles.reportFailure = { [weak coordinator] in
            if coordinator?.path == path { failed = true }
        }
        map.addOverlay(tiles, level: .aboveRoads)
        // Give the new tiles time to load before retiring the previous frame.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.27) { [weak map] in
            map?.removeOverlays(old)
        }
    }
}
