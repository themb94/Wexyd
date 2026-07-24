import AppKit
import SwiftUI
import WexydCore

struct MenuContent: View {
    @EnvironmentObject private var controller: AppController
    @EnvironmentObject private var loc: LocalizationManager
    @EnvironmentObject private var updater: UpdaterController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(controller.statusLine)

        Divider()

        ForEach(controller.watches) { watch in
            Button {
                controller.open(watch)
            } label: {
                Label(watch.name, systemImage: RuleStyle(watch.rule).symbol)
            }
        }

        Divider()

        Button {
            controller.checkNow()
        } label: {
            Label(loc.t(.menuCheckNow), systemImage: "arrow.clockwise")
        }
        .keyboardShortcut("r")

        Button {
            openWindow(id: WexydApp.manageWindowID)
            NSApp.activate(ignoringOtherApps: true)
        } label: {
            Label(loc.t(.menuManage), systemImage: "slider.horizontal.3")
        }
        .keyboardShortcut(",")

        Toggle(loc.t(.menuLaunchAtLogin), isOn: $controller.launchAtLogin)

        Button {
            updater.checkForUpdates()
        } label: {
            Label(loc.t(.menuCheckForUpdates), systemImage: "arrow.down.circle")
        }
        .disabled(!updater.canCheckForUpdates)

        Divider()

        Button {
            controller.quit()
        } label: {
            Label(loc.t(.menuQuit), systemImage: "power")
        }
        .keyboardShortcut("q")
    }
}
