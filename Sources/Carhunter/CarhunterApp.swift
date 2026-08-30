import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Notifier.shared.requestPermission()
        Task { @MainActor in
            AppState.shared.startScheduler()
        }
    }
}

@main
struct CarhunterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var state = AppState.shared

    var body: some Scene {
        MenuBarExtra("Carhunter", systemImage: state.status.menuIcon) {
            MenuView()
                .environmentObject(state)
        }
    }
}
