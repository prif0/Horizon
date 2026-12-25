import SwiftUI

extension Sky {
    static func art(_ code: Int, day: Bool = true) -> String {
        switch code {
        case 0, 1: return day ? "sun" : "moon"
        case 2: return day ? "suncloud" : "mooncloud"
        case 3: return "cloud"
        case 45, 48: return "fog"
        case 71...77, 85, 86: return "snow"
        case 95...99: return "thunder"
        default: return "rain"
        }
    }

    var art: String { Self.art(code, day: daylight) }
    var palette: [Color] {
        if !daylight {
            return [Color(red: 0.055, green: 0.055, blue: 0.18),
                    Color(red: 0.24, green: 0.22, blue: 0.54),
                    Color(red: 0.09, green: 0.11, blue: 0.24)]
        }
        switch code {
        case 0...2: return [Color(red: 0.055, green: 0.30, blue: 0.77), Color(red: 0.1, green: 0.53, blue: 0.92), Color(red: 0.06, green: 0.29, blue: 0.6)]
        case 95...99: return [Color.indigo, Color(red: 0.4, green: 0.26, blue: 0.52), Color(red: 0.13, green: 0.13, blue: 0.30)]
        default: return [Color(red: 0.10, green: 0.22, blue: 0.41), Color(red: 0.32, green: 0.48, blue: 0.65), Color(red: 0.16, green: 0.26, blue: 0.41)]
        }
    }
}

enum RenderedArt {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ name: String) -> UIImage? {
        if let cached = cache.object(forKey: name as NSString) { return cached }
        guard let file = Bundle.main.path(forResource: name, ofType: "png"),
              let image = UIImage(contentsOfFile: file) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }
}

struct WeatherArt: View {
    let code: Int
    var day = true
    var body: some View {
        Group {
            if let image = RenderedArt.image(Sky.art(code, day: day)) {
                Image(uiImage: image).renderingMode(.original).resizable().scaledToFit()
            } else {
                Image(systemName: Sky.symbol(code, daylight: day)).resizable().scaledToFit()
            }
        }.accessibilityHidden(true)
    }
}

extension Place {
    var shortName: String { String(name.split(separator: ",").first ?? Substring(name)) }
    var forecastLink: URL? {
        var parts = URLComponents(string: "horizonweather://forecast")
        parts?.queryItems = [URLQueryItem(name: "name", value: name),
                             URLQueryItem(name: "lat", value: String(latitude)),
                             URLQueryItem(name: "lon", value: String(longitude))]
        return parts?.url
    }
    init?(link: URL) {
        guard link.scheme == "horizonweather", link.host == "forecast",
              let items = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems,
              let name = items.first(where: { $0.name == "name" })?.value,
              !name.isEmpty, name.count <= 180,
              let lat = Double(items.first(where: { $0.name == "lat" })?.value ?? ""),
              let lon = Double(items.first(where: { $0.name == "lon" })?.value ?? ""),
              (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
        self.init(name: name, latitude: lat, longitude: lon)
    }
}
