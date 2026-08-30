import SwiftUI

struct MenuView: View {
    @EnvironmentObject var state: AppState

    private var statusLine: String {
        switch state.status {
        case .idle: return "Idle"
        case .running: return "Searching..."
        case .error(let msg): return "Error: \(msg)"
        }
    }

    private var lastRunLine: String {
        guard let d = state.runState.lastSearchCompleted else { return "Last search: never" }
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return "Last search: \(f.string(from: d))"
    }

    var body: some View {
        Text(statusLine)
        Text(lastRunLine)
        Text("Next search: \(state.nextSearchDescription)")
        Text("API calls this month: \(state.runState.callsThisMonth) / 500")
        if !state.hasAPIKey {
            Text("No API key set. Open Settings.")
        }
        Divider()
        Button("Run Search Now") {
            Task { await state.runSearch() }
        }
        .disabled(state.status == .running)
        Button("Show Report") {
            WindowManager.shared.showReport()
        }
        Button("Send Report Notification Now") {
            Task { await state.sendReport() }
        }
        Divider()
        Button("Settings...") {
            WindowManager.shared.showSettings()
        }
        Divider()
        Button("Quit Carhunter") {
            NSApplication.shared.terminate(nil)
        }
    }
}
