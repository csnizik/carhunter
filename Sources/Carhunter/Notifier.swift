import Foundation
import UserNotifications
import AppKit

/// Wraps UNUserNotificationCenter. NOTE: notifications only work when running
/// as a bundled .app (build.sh produces one); the bare `swift run` binary will
/// not have a bundle identity and notification calls are skipped in that case.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    private var available: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundlePath.hasSuffix(".app")
    }

    func requestPermission() {
        guard available else {
            NSLog("Carhunter: not running from a .app bundle; notifications disabled")
            return
        }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, error in
            if let error { NSLog("Carhunter: notification auth error: \(error)") }
        }
    }

    func post(title: String, body: String) {
        guard available else {
            NSLog("Carhunter report (no bundle): \(title) - \(body)")
            return
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString,
                                            content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // Show banners even while the app is "active" (menu bar apps usually are).
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    // Clicking the notification opens the report window.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { @MainActor in
            WindowManager.shared.showReport()
        }
        completionHandler()
    }
}
