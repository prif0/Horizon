import BackgroundTasks
import SwiftUI
import UserNotifications

struct Bulletin: Decodable, Identifiable, Equatable {
    let id, event, severity, status, messageType, expires: String
    let headline, description, instruction, areaDesc, ends: String?

    var expiry: Date? {
        let formatter = ISO8601DateFormatter()
        guard let expiry = formatter.date(from: expires) else { return nil }
        return min(expiry, ends.flatMap { formatter.date(from: $0) } ?? expiry)
    }
    func active(at now: Date) -> Bool {
        status == "Actual" && ["Alert","Update"].contains(messageType) && (expiry ?? .distantPast) > now
    }
    var urgent: Bool { severity == "Extreme" || severity == "Severe" || event.hasSuffix("Warning") }
}

struct AlertReport {
    var items: [Bulletin] = []
    var message: String?
    var checked: Date?
    var current: [Bulletin] { items.filter { $0.active(at: Date()) } }

    static func decode(_ data: Data, now: Date) throws -> [Bulletin] {
        struct Feed: Decodable {
            struct Feature: Decodable { let properties: Bulletin }
            let features: [Feature]
        }
        let features = try JSONDecoder().decode(Feed.self, from: data).features
        return features.map(\.properties).filter { $0.active(at: now) }.sorted { a,b in
            if a.urgent != b.urgent { return a.urgent }
            return a.severity == "Extreme" && b.severity != "Extreme"
        }
    }

    static func check(_ place: Place) async -> AlertReport {
        let point = String(format: "%.4f,%.4f", locale: Locale(identifier: "en_US_POSIX"), place.latitude, place.longitude)
        var request = URLRequest(url: URL(string: "https://api.weather.gov/alerts/active?point=\(point)")!,
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("HorizonWeather/2.0 (https://github.com/prif0/Horizon)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/geo+json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode
            if status == 400 || status == 404 {
                return AlertReport(message: "NWS alerts are unavailable at this location. Check your local weather authority.")
            }
            guard status == 200 else { throw URLError(.badServerResponse) }
            return AlertReport(items: try decode(data, now: Date()), checked: Date())
        } catch {
            return AlertReport(message: "Couldn’t check NWS alerts. Refresh or visit weather.gov.")
        }
    }
}

@MainActor
final class AlertCenter: ObservableObject {
    static let identifier = "dev.ipavault.horizon.weather"
    static let shared = AlertCenter()
    @Published private(set) var report = AlertReport()
    @Published private(set) var reportFor: Place?
    @Published private(set) var monitored = UserDefaults.standard.data(forKey: "monitor")
        .flatMap { try? JSONDecoder().decode(Place.self, from: $0) }
    @Published var issue: String?
    @Published var busy = false
    @Published var allowed = false
    private let notifications = UNUserNotificationCenter.current()
    private var generation = 0
    private var posting = Set<String>()

    func load(_ place: Place) async {
        generation += 1
        let request = generation
        if reportFor != place { report = AlertReport(); reportFor = place }
        let fresh = await AlertReport.check(place)
        guard generation == request, !Task.isCancelled else { return }
        report = fresh
        await notify(fresh, at: place)
    }

    func checkPermission() async {
        let state = await notifications.notificationSettings().authorizationStatus
        allowed = [.authorized,.provisional,.ephemeral].contains(state)
    }

    func enable(_ place: Place) async {
        busy = true
        defer { busy = false }
        issue = nil
        do {
            guard try await notifications.requestAuthorization(options: [.alert,.sound]) else {
                issue = "Allow Horizon notifications in Settings to enable alerts."
                return
            }
            allowed = true
            UserDefaults.standard.set(try JSONEncoder().encode(place), forKey: "monitor")
            monitored = place
            schedule()
            await load(place)
        } catch { issue = error.localizedDescription }
    }

    func disable() {
        monitored = nil
        issue = nil
        UserDefaults.standard.removeObject(forKey: "monitor")
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.identifier)
        notifications.removeAllDeliveredNotifications()
    }

    func schedule() {
        guard monitored != nil else { return }
        let task = BGAppRefreshTaskRequest(identifier: Self.identifier)
        task.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do { try BGTaskScheduler.shared.submit(task) }
        catch { issue = "Background checks unavailable. Check Background App Refresh in Settings." }
    }

    func backgroundCheck() async {
        guard let monitored else { return }
        schedule()
        let fresh = await AlertReport.check(monitored)
        guard !Task.isCancelled else { return }
        await notify(fresh, at: monitored)
    }

    private func notify(_ report: AlertReport, at place: Place) async {
        guard monitored == place else { return }
        for item in report.current where item.urgent {
            guard monitored == place, !Task.isCancelled else { return }
            let key = "notified-\(place.id)"
            var seen = UserDefaults.standard.stringArray(forKey: key) ?? []
            guard !seen.contains(item.id), posting.insert(item.id).inserted else { continue }
            defer { posting.remove(item.id) }
            let content = UNMutableNotificationContent()
            content.title = "\(place.shortName) · \(item.event)"
            content.body = item.headline ?? "Read the National Weather Service bulletin in Horizon."
            content.sound = .default
            content.userInfo = ["alertPlace": place.forecastLink?.absoluteString ?? ""]
            do {
                try await notifications.add(UNNotificationRequest(identifier: item.id, content: content, trigger: nil))
                seen.append(item.id)
                UserDefaults.standard.set(Array(seen.suffix(150)), forKey: key)
            } catch { issue = "Notification delivery failed. Check Settings." }
        }
    }
}

final class AlertDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor static var openPlace: Place?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let string = response.notification.request.content.userInfo["alertPlace"] as? String,
              let url = URL(string: string), let place = Place(link: url) else { return }
        await MainActor.run {
            Self.openPlace = place
            NotificationCenter.default.post(name: .showBulletin, object: nil)
        }
    }
}
extension Notification.Name { static let showBulletin = Notification.Name("showBulletin") }
