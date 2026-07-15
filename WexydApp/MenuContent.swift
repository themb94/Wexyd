import AppKit
import SwiftUI
import WexydCore

struct MenuContent: View {
    @EnvironmentObject private var controller: AppController
    @EnvironmentObject private var loc: LocalizationManager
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

        Button(loc.t(.menuCheckNow)) {
            controller.checkNow()
        }
        .keyboardShortcut("r")

        Button(loc.t(.menuManage)) {
            openWindow(id: WexydApp.manageWindowID)
            NSApp.activate(ignoringOtherApps: true)
        }
        .keyboardShortcut(",")

        Toggle(loc.t(.menuLaunchAtLogin), isOn: $controller.launchAtLogin)

        Divider()

        Button(loc.t(.menuQuit)) {
            controller.quit()
        }
        .keyboardShortcut("q")
    }
}
