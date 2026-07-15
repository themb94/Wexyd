import Foundation
import ServiceManagement

/// Autostart über SMAppService (macOS 13+): registriert die App selbst als
/// Login-Item — kein LaunchAgent-Plist, kein Helper-Bundle, kein Script.
/// Der User kann das jederzeit in Systemeinstellungen → Anmeldeobjekte sehen
/// und widerrufen.
@MainActor
enum LoginItemManager {
    private static let firstLaunchKey = "WexydDidConfigureLoginItem"

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    /// Beim allerersten Start automatisch als Login-Item registrieren —
    /// die App soll ohne weiteres Zutun "einfach da" sein. Danach entscheidet
    /// nur noch der Toggle im Menü.
    static func enableOnFirstLaunch() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: firstLaunchKey) else { return }
        defaults.set(true, forKey: firstLaunchKey)
        try? SMAppService.mainApp.register()
    }
}
