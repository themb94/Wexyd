import SwiftUI

/// Reine Menüleisten-App: kein Fenster, kein Dock-Icon (LSUIElement=YES in
/// den Build-Settings). Die Shell ist bewusst dünn — alle Logik lebt in
/// WexydCore, hier wird nur macOS-Natives angebunden.
@main
struct WexydApp: App {
    static let manageWindowID = "manage"

    @StateObject private var controller = AppController()
    @StateObject private var updater = UpdaterController()

    var body: some Scene {
        MenuBarExtra {
            MenuContent()
                .environmentObject(controller)
                .environmentObject(controller.localization)
                .environmentObject(updater)
        } label: {
            // Rot eingefärbt, sobald ein Watch im Fehlerzustand ist.
            Image(systemName: controller.menuBarSymbolName)
                .foregroundStyle(controller.hasErrors ? Color.red : Color.primary)
        }
        .menuBarExtraStyle(.menu)

        Window("Wexyd", id: Self.manageWindowID) {
            ManageView()
                .environmentObject(controller)
                .environmentObject(controller.localization)
        }
        .defaultSize(width: 700, height: 460)
    }
}
