import AppKit
import SwiftUI

/// Manages the Report and Settings windows as plain NSWindows so they can be
/// opened from anywhere (menu, notification delegate) without SwiftUI scene
/// plumbing.
@MainActor
final class WindowManager: NSObject, NSWindowDelegate {
    static let shared = WindowManager()

    private var reportWindow: NSWindow?
    private var settingsWindow: NSWindow?

    func showReport() {
        if reportWindow == nil {
            let view = ReportView().environmentObject(AppState.shared)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 760, height: 560),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered, defer: false)
            window.title = "Carhunter Report"
            window.contentViewController = NSHostingController(rootView: view)
            window.isReleasedWhenClosed = false
            window.center()
            window.delegate = self
            reportWindow = window
        }
        reportWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView().environmentObject(AppState.shared)
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 640, height: 540),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered, defer: false)
            window.title = "Carhunter Settings"
            window.contentViewController = NSHostingController(rootView: view)
            window.isReleasedWhenClosed = false
            window.center()
            window.delegate = self
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
