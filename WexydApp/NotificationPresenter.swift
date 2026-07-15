import AppKit
import UserNotifications
import WexydCore

/// Übersetzt Core-Events in native macOS-Notifications. Klick auf die
/// Notification öffnet die überwachte Seite im Browser.
@MainActor
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    private static let urlUserInfoKey = "wexyd.url"

    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    func postTest() {
        let content = UNMutableNotificationContent()
        content.title = "Wexyd"
        content.body = "Testbenachrichtigung — so sieht ein Treffer aus."
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "wexyd.test.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    func postChange(for watch: Watch, description: ChangeDescription) {
        let content = UNMutableNotificationContent()
        content.title = watch.name
        content.body = description.summary
        // „Was hat sich geändert“ als Untertitel: der aktuelle Auszug ist am
        // aussagekräftigsten (z. B. der neu erschienene Text).
        if let current = description.currentExcerpt, !current.isEmpty {
            content.subtitle = current
        }
        content.sound = .default
        content.userInfo = [Self.urlUserInfoKey: watch.url.absoluteString]

        let request = UNNotificationRequest(
            identifier: "wexyd.change.\(watch.id.uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Auch anzeigen, wenn die App "aktiv" ist — eine Menüleisten-App hat
        // keine Fenster, der User soll die Notification immer sehen.
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        if let urlString = userInfo[Self.urlUserInfoKey] as? String,
           let url = URL(string: urlString) {
            DispatchQueue.main.async {
                NSWorkspace.shared.open(url)
            }
        }
        completionHandler()
    }
}
