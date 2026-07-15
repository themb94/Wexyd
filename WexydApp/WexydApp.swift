import SwiftUI

/// Reine Menüleisten-App: kein Fenster, kein Dock-Icon (LSUIElement=YES in
/// den Build-Settings). Die Shell ist bewusst dünn — alle Logik lebt in
/// WexydCore, hier wird nur macOS-Natives angebunden.
@main
struct WexydApp: App {
    static let manageWindowID = "manage"

    @StateObject private var controller = AppController()

    var body: some Scene {
        MenuBarExtra {
            MenuContent()
                .environmentObject(controller)
        } label: {
            Image(systemName: "binoculars")
        }
        .menuBarExtraStyle(.menu)

        Window("Wexyd", id: Self.manageWindowID) {
            ManageView()
                .environmentObject(controller)
        }
        .defaultSize(width: 700, height: 460)
    }
}
