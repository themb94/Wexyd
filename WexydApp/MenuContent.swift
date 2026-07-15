import AppKit
import SwiftUI
import WexydCore

struct MenuContent: View {
    @EnvironmentObject private var controller: AppController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(controller.statusLine)

        Divider()

        ForEach(controller.watches) { watch in
            Button {
                controller.open(watch)
            } label: {
                Text(watch.name)
            }
        }

        Divider()

        Button("Jetzt prüfen") {
            controller.checkNow()
        }
        .keyboardShortcut("r")

        Button("Watches verwalten …") {
            openWindow(id: WexydApp.manageWindowID)
            NSApp.activate(ignoringOtherApps: true)
        }
        .keyboardShortcut(",")

        Toggle("Beim Anmelden starten", isOn: $controller.launchAtLogin)

        Divider()

        Button("Wexyd beenden") {
            controller.quit()
        }
        .keyboardShortcut("q")
    }
}
