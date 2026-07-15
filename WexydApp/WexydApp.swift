import SwiftUI

/// Reine Menüleisten-App: kein Fenster, kein Dock-Icon (LSUIElement=YES in
/// den Build-Settings). Die Shell ist bewusst dünn — alle Logik lebt in
/// WexydCore, hier wird nur macOS-Natives angebunden.
@main
struct WexydApp: App {
    @StateObject private var controller = AppController()

    var body: some Scene {
        MenuBarExtra {
            MenuContent()
                .environmentObject(controller)
        } label: {
            Image(systemName: "binoculars")
        }
        .menuBarExtraStyle(.menu)
    }
}
