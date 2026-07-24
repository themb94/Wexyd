import Foundation
import SwiftUI
import WexydCore

/// Vom User wählbare Anzeigesprache.
enum AppLanguage: String, CaseIterable, Identifiable {
    /// Der macOS-Systemsprache folgen (Fallback Englisch, wenn nicht unterstützt).
    case system
    case english = "en"
    case german = "de"

    var id: String { rawValue }
}

/// Schlüssel für alle übersetzbaren UI-Texte. Als Enum statt roher Strings,
/// damit Tippfehler zum Compilerfehler werden.
enum LocKey: Hashable {
    // Menü
    case menuCheckNow, menuManage, menuLaunchAtLogin, menuCheckForUpdates, menuQuit
    // Tabs
    case tabWatches, tabGeneral
    // Watch-Liste
    case watchAddHelp, watchRemoveHelp, watchesEmpty
    case errorBadgeHelp, snoozeBadgeHelp
    // Editor – Abschnitte & Felder
    case sectionPage, fieldName, fieldURL, fieldActive, fieldInterval, intervalDefault
    case sectionWatchWhat, fieldRule
    case ruleSmart, ruleAny, ruleKeywordDisappears, ruleKeywordAppears, ruleCSS
    case ruleSmartDesc, ruleAnyDesc, ruleKeywordDisappearsDesc, ruleKeywordAppearsDesc, ruleCSSDesc
    case fieldKeyword, keywordDisappearsPrompt, keywordAppearsPrompt
    case fieldCSSSelector, cssPrompt
    case sectionStatus, statusLastCheck, diffBefore, diffAfter
    case sectionNotifications, snoozeUntil, snoozeEnd, snoozeMenu, snooze1h, snooze4h, snooze24h
    case validationName, validationURL, validationKeyword, validationSelector
    case actionSave
    // Allgemein-Tab
    case sectionChecking, defaultInterval, defaultIntervalDesc
    case sectionStart
    case notifPermission, notifSendTest, notifOpenSettings
    case sectionLanguage, languagePicker, languageSystem, languageEnglish, languageGerman, languageNote
    // Maskottchen
    case sectionMascot, mascotToggle, mascotDesc, mascotPreview, mascotHint, mascotPreviewBody
    case mascotDuration, mascotDurationManual, mascotResetPosition
    // Intervalle
    case interval30s, interval1m, interval5m, interval15m, interval30m, interval1h, intervalCustom
    // Status/Info (dynamisch)
    case statusStarting, statusFirstFetch, statusCheckedAt, statusChangeAt, statusErrorAt
    case infoBaseline, infoUnchanged, infoChanged, infoChangedSnoozed, infoError
    case infoErrorPrefix, infoChecked, infoCheckedChange, infoNeverChecked
    // Benachrichtigungs-Berechtigung
    case authAuthorized, authDenied, authNotDetermined, authProvisional, authUnknown
    // Dialoge (Sheets)
    case addWatchTitle, addWatchNamePrompt, addWatchNameHint, actionCancel, actionAdd
    case keywordSheetTitle, keywordButtonSet, keywordButtonChange, keywordNone
    // Status-Badges
    case badgeActive, badgePaused, badgeError, badgeInactive
    // Default-Namen
    case watchNewName, watchExampleName
    // Notifications
    case notifTestBody
    // Änderungsgründe (aus ChangeReason)
    case reasonContentChanged, reasonRelevantChanged
    case reasonKeywordAppeared, reasonKeywordDisappeared, reasonRegionChanged
}

/// In-App-Lokalisierung mit sofortigem Umschalten (ohne Neustart). Bewusst als
/// reine Swift-Tabellen gehalten — keine `.lproj`-Ressourcen, damit die
/// Übersetzung ohne Bundle-/Projektverdrahtung funktioniert und leicht um
/// weitere Sprachen erweiterbar ist.
@MainActor
final class LocalizationManager: ObservableObject {
    static let supportedCodes = ["en", "de"]
    static let fallbackCode = "en"
    private static let defaultsKey = "WexydLanguage"

    @Published var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.defaultsKey)
        }
    }

    init() {
        let stored = UserDefaults.standard.string(forKey: Self.defaultsKey)
        language = stored.flatMap(AppLanguage.init(rawValue:)) ?? .system
    }

    /// Der tatsächlich verwendete Sprachcode. Bei `.system` wird die erste
    /// unterstützte Systemsprache genommen, sonst Englisch als Fallback.
    var effectiveCode: String {
        switch language {
        case .english: return "en"
        case .german: return "de"
        case .system:
            for preferred in Locale.preferredLanguages {
                let code = String(preferred.prefix(2)).lowercased()
                if Self.supportedCodes.contains(code) {
                    return code
                }
            }
            return Self.fallbackCode
        }
    }

    /// Lokalisierter Text; fehlt ein Schlüssel in der Zielsprache, greift
    /// Englisch als Fallback.
    func t(_ key: LocKey, _ args: CVarArg...) -> String {
        let table = effectiveCode == "de" ? Self.de : Self.en
        let format = table[key] ?? Self.en[key] ?? ""
        return args.isEmpty ? format : String(format: format, arguments: args)
    }

    /// Label für ein Prüfintervall in der aktuellen Sprache.
    func intervalLabel(_ interval: TimeInterval) -> String {
        switch interval {
        case 30: return t(.interval30s)
        case 60: return t(.interval1m)
        case 300: return t(.interval5m)
        case 900: return t(.interval15m)
        case 1800: return t(.interval30m)
        case 3600: return t(.interval1h)
        default: return t(.intervalCustom, Int(interval))
        }
    }

    /// Übersetzt einen strukturierten Änderungsgrund aus dem Core.
    func summary(for reason: ChangeReason) -> String {
        switch reason {
        case .contentChanged: return t(.reasonContentChanged)
        case .relevantContentChanged: return t(.reasonRelevantChanged)
        case .keywordAppeared(let keyword): return t(.reasonKeywordAppeared, keyword)
        case .keywordDisappeared(let keyword): return t(.reasonKeywordDisappeared, keyword)
        case .regionChanged(let selector): return t(.reasonRegionChanged, selector)
        }
    }

    // MARK: - Tabellen

    private static let en: [LocKey: String] = [
        .menuCheckNow: "Check now",
        .menuManage: "Manage watches …",
        .menuLaunchAtLogin: "Launch at login",
        .menuCheckForUpdates: "Check for updates …",
        .menuQuit: "Quit Wexyd",

        .tabWatches: "Watches",
        .tabGeneral: "General",

        .watchAddHelp: "Add a new watch",
        .watchRemoveHelp: "Delete selected watch",
        .watchesEmpty: "Select a watch on the left\nor add one with +.",
        .errorBadgeHelp: "Last check failed",
        .snoozeBadgeHelp: "Notifications paused",

        .sectionPage: "Page",
        .fieldName: "Name",
        .fieldURL: "URL",
        .fieldActive: "Active",
        .fieldInterval: "Interval",
        .intervalDefault: "Default (from “General”)",
        .sectionWatchWhat: "What to watch",
        .fieldRule: "Rule",
        .ruleSmart: "Automatic (recommended)",
        .ruleAny: "Any change",
        .ruleKeywordDisappears: "Keyword disappears",
        .ruleKeywordAppears: "Keyword appears",
        .ruleCSS: "CSS selector",
        .ruleSmartDesc: "Wexyd detects the relevant text content itself and ignores noise like dates, times, counters and session IDs. Ideal when you don’t want to specify a particular term.",
        .ruleAnyDesc: "Compares the entire response — on pages with dynamic content (dates, ads) this may trigger often.",
        .ruleKeywordDisappearsDesc: "Notifies you as soon as the keyword is no longer in the visible text — e.g. when “sold out” disappears.",
        .ruleKeywordAppearsDesc: "Notifies you as soon as the keyword appears in the visible text — e.g. when “available” shows up.",
        .ruleCSSDesc: "Watches only the text content of the elements matching the selector. For advanced users: find the selector via “Right click → Inspect” in your browser. Numbers are deliberately not treated as noise here.",
        .fieldKeyword: "Keyword",
        .keywordDisappearsPrompt: "e.g. sold out",
        .keywordAppearsPrompt: "e.g. available",
        .fieldCSSSelector: "CSS selector",
        .cssPrompt: "e.g. #stock or .availability",
        .sectionStatus: "Status",
        .statusLastCheck: "Last check",
        .diffBefore: "Before",
        .diffAfter: "After",
        .sectionNotifications: "Notifications",
        .snoozeUntil: "Paused until",
        .snoozeEnd: "Resume notifications",
        .snoozeMenu: "Pause notifications …",
        .snooze1h: "1 hour",
        .snooze4h: "4 hours",
        .snooze24h: "24 hours",
        .validationName: "Please enter a name.",
        .validationURL: "Please enter a complete http(s) URL.",
        .validationKeyword: "Please enter a keyword.",
        .validationSelector: "Please enter a CSS selector.",
        .actionSave: "Save",

        .sectionChecking: "Checking",
        .defaultInterval: "Default interval",
        .defaultIntervalDesc: "Applies to all watches without their own interval.",
        .sectionStart: "Startup",
        .notifPermission: "Permission",
        .notifSendTest: "Send test notification",
        .notifOpenSettings: "Open notification settings …",
        .sectionLanguage: "Language",
        .languagePicker: "Display language",
        .languageSystem: "System (automatic)",
        .languageEnglish: "English",
        .languageGerman: "Deutsch",
        .languageNote: "“System” follows the macOS language; if it isn’t available, English is used.",

        .sectionMascot: "Mascot",
        .mascotToggle: "Show mascot when a change is detected",
        .mascotDesc: "Wexy pops up on screen when a page changes and replaces the macOS notification. If the mascot is turned off, the regular notification is shown instead. Clicking the bubble or Wexy himself opens the page. Drag the figure to place Wexy anywhere on the screen — he’ll show up there next time.",
        .mascotDuration: "Display duration",
        .mascotDurationManual: "Until dismissed",
        .mascotResetPosition: "Reset position",
        .mascotPreview: "Show mascot now",
        .mascotHint: "Click to open the page",
        .mascotPreviewBody: "Hi, I’m Wexy! I’ll pop up like this whenever one of your pages changes.",

        .interval30s: "30 seconds",
        .interval1m: "1 minute",
        .interval5m: "5 minutes",
        .interval15m: "15 minutes",
        .interval30m: "30 minutes",
        .interval1h: "1 hour",
        .intervalCustom: "%d seconds",

        .statusStarting: "Starting …",
        .statusFirstFetch: "First fetch at %@",
        .statusCheckedAt: "Last checked at %@",
        .statusChangeAt: "Change detected at %@",
        .statusErrorAt: "Error at %@: %@",
        .infoBaseline: "Baseline captured at %@",
        .infoUnchanged: "Unchanged, checked at %@",
        .infoChanged: "Change detected at %@",
        .infoChangedSnoozed: "Change at %@ (notification paused)",
        .infoError: "Error at %@: %@",
        .infoErrorPrefix: "Error: %@",
        .infoChecked: "Last checked %@",
        .infoCheckedChange: "Checked %@ · last change %@",
        .infoNeverChecked: "Not checked yet",

        .authAuthorized: "Allowed",
        .authDenied: "Denied — please allow in System Settings",
        .authNotDetermined: "Not requested yet",
        .authProvisional: "Limited",
        .authUnknown: "Unknown",

        .addWatchTitle: "Add a new watch",
        .addWatchNamePrompt: "e.g. Concert tickets",
        .addWatchNameHint: "Just a display name for the list — leave empty to use the website address. The keyword (if any) is set later on the watch itself.",
        .actionCancel: "Cancel",
        .actionAdd: "Add",
        .keywordSheetTitle: "What should be searched for?",
        .keywordButtonSet: "Set keyword …",
        .keywordButtonChange: "Change keyword …",
        .keywordNone: "No keyword set",

        .badgeActive: "Active",
        .badgePaused: "Paused",
        .badgeError: "Error",
        .badgeInactive: "Inactive",

        .watchNewName: "New watch",
        .watchExampleName: "Example (example.com)",

        .notifTestBody: "Test notification — this is what a hit looks like.",

        .reasonContentChanged: "The page content changed.",
        .reasonRelevantChanged: "The relevant page content changed.",
        .reasonKeywordAppeared: "“%@” appeared on the page.",
        .reasonKeywordDisappeared: "“%@” disappeared from the page.",
        .reasonRegionChanged: "The monitored area (“%@”) changed.",
    ]

    private static let de: [LocKey: String] = [
        .menuCheckNow: "Jetzt prüfen",
        .menuManage: "Watches verwalten …",
        .menuLaunchAtLogin: "Beim Anmelden starten",
        .menuCheckForUpdates: "Auf Updates prüfen …",
        .menuQuit: "Wexyd beenden",

        .tabWatches: "Watches",
        .tabGeneral: "Allgemein",

        .watchAddHelp: "Neuen Watch anlegen",
        .watchRemoveHelp: "Ausgewählten Watch löschen",
        .watchesEmpty: "Wähle links einen Watch aus\noder lege mit + einen neuen an.",
        .errorBadgeHelp: "Letzter Check fehlgeschlagen",
        .snoozeBadgeHelp: "Benachrichtigungen pausiert",

        .sectionPage: "Seite",
        .fieldName: "Name",
        .fieldURL: "URL",
        .fieldActive: "Aktiv",
        .fieldInterval: "Intervall",
        .intervalDefault: "Standard (aus „Allgemein“)",
        .sectionWatchWhat: "Worauf achten?",
        .fieldRule: "Regel",
        .ruleSmart: "Automatisch (empfohlen)",
        .ruleAny: "Jede Änderung",
        .ruleKeywordDisappears: "Keyword verschwindet",
        .ruleKeywordAppears: "Keyword erscheint",
        .ruleCSS: "CSS-Selektor",
        .ruleSmartDesc: "Wexyd erkennt selbst den relevanten Textinhalt und ignoriert Rauschen wie Datum, Uhrzeit, Zähler und Session-IDs. Ideal, wenn du keinen bestimmten Begriff angeben willst.",
        .ruleAnyDesc: "Vergleicht die komplette Antwort — auf Seiten mit dynamischen Inhalten (Datum, Werbung) kann das häufig auslösen.",
        .ruleKeywordDisappearsDesc: "Benachrichtigt, sobald das Keyword nicht mehr im sichtbaren Text der Seite steht — z. B. wenn „ausverkauft“ verschwindet.",
        .ruleKeywordAppearsDesc: "Benachrichtigt, sobald das Keyword im sichtbaren Text der Seite auftaucht — z. B. wenn „verfügbar“ erscheint.",
        .ruleCSSDesc: "Überwacht nur den Textinhalt der Elemente, die auf den Selektor passen. Für erfahrene Nutzer: den Selektor findest du über „Rechtsklick → Untersuchen“ im Browser. Zahlen werden hier bewusst nicht als Rauschen behandelt.",
        .fieldKeyword: "Keyword",
        .keywordDisappearsPrompt: "z. B. ausverkauft",
        .keywordAppearsPrompt: "z. B. verfügbar",
        .fieldCSSSelector: "CSS-Selektor",
        .cssPrompt: "z. B. #stock oder .availability",
        .sectionStatus: "Status",
        .statusLastCheck: "Letzter Check",
        .diffBefore: "Vorher",
        .diffAfter: "Nachher",
        .sectionNotifications: "Benachrichtigungen",
        .snoozeUntil: "Pausiert bis",
        .snoozeEnd: "Pause aufheben",
        .snoozeMenu: "Benachrichtigungen pausieren …",
        .snooze1h: "1 Stunde",
        .snooze4h: "4 Stunden",
        .snooze24h: "24 Stunden",
        .validationName: "Bitte einen Namen angeben.",
        .validationURL: "Bitte eine vollständige http(s)-URL angeben.",
        .validationKeyword: "Bitte ein Keyword angeben.",
        .validationSelector: "Bitte einen CSS-Selektor angeben.",
        .actionSave: "Sichern",

        .sectionChecking: "Prüfung",
        .defaultInterval: "Standard-Intervall",
        .defaultIntervalDesc: "Gilt für alle Watches ohne eigenes Intervall.",
        .sectionStart: "Start",
        .notifPermission: "Berechtigung",
        .notifSendTest: "Testbenachrichtigung senden",
        .notifOpenSettings: "Mitteilungs-Einstellungen öffnen …",
        .sectionLanguage: "Sprache",
        .languagePicker: "Anzeigesprache",
        .languageSystem: "System (automatisch)",
        .languageEnglish: "English",
        .languageGerman: "Deutsch",
        .languageNote: "„System“ folgt der macOS-Sprache; ist sie nicht verfügbar, wird Englisch verwendet.",

        .sectionMascot: "Maskottchen",
        .mascotToggle: "Maskottchen zeigen, wenn eine Änderung erkannt wird",
        .mascotDesc: "Wexy erscheint am Bildschirm, wenn sich eine Seite ändert, und ersetzt dabei die macOS-Benachrichtigung. Ist das Maskottchen ausgeschaltet, kommt stattdessen die normale Benachrichtigung. Ein Klick auf die Sprechblase oder auf Wexy selbst öffnet die Seite. Zieh die Figur, um Wexy frei auf dem Bildschirm zu platzieren — dort taucht er beim nächsten Mal wieder auf.",
        .mascotDuration: "Anzeigedauer",
        .mascotDurationManual: "Bis zum Wegklicken",
        .mascotResetPosition: "Position zurücksetzen",
        .mascotPreview: "Maskottchen jetzt zeigen",
        .mascotHint: "Klick öffnet die Seite",
        .mascotPreviewBody: "Hallo, ich bin Wexy! So melde ich mich, wenn sich eine deiner Seiten ändert.",

        .interval30s: "30 Sekunden",
        .interval1m: "1 Minute",
        .interval5m: "5 Minuten",
        .interval15m: "15 Minuten",
        .interval30m: "30 Minuten",
        .interval1h: "1 Stunde",
        .intervalCustom: "%d Sekunden",

        .statusStarting: "Starte …",
        .statusFirstFetch: "Erster Abruf um %@",
        .statusCheckedAt: "Zuletzt geprüft um %@",
        .statusChangeAt: "Änderung erkannt um %@",
        .statusErrorAt: "Fehler um %@: %@",
        .infoBaseline: "Baseline erfasst um %@",
        .infoUnchanged: "Unverändert, geprüft um %@",
        .infoChanged: "Änderung erkannt um %@",
        .infoChangedSnoozed: "Änderung um %@ (Benachrichtigung pausiert)",
        .infoError: "Fehler um %@: %@",
        .infoErrorPrefix: "Fehler: %@",
        .infoChecked: "Zuletzt geprüft %@",
        .infoCheckedChange: "Geprüft %@ · letzte Änderung %@",
        .infoNeverChecked: "Noch nicht geprüft",

        .authAuthorized: "Erlaubt",
        .authDenied: "Abgelehnt — bitte in den Systemeinstellungen erlauben",
        .authNotDetermined: "Noch nicht angefragt",
        .authProvisional: "Eingeschränkt erlaubt",
        .authUnknown: "Unbekannt",

        .addWatchTitle: "Neuen Watch hinzufügen",
        .addWatchNamePrompt: "z. B. Konzertkarten",
        .addWatchNameHint: "Nur ein Anzeigename für die Liste — leer lassen übernimmt die Website-Adresse. Das Keyword (falls gewünscht) legst du danach am Watch selbst fest.",
        .actionCancel: "Abbrechen",
        .actionAdd: "Hinzufügen",
        .keywordSheetTitle: "Wonach soll gesucht werden?",
        .keywordButtonSet: "Keyword festlegen …",
        .keywordButtonChange: "Keyword ändern …",
        .keywordNone: "Kein Keyword festgelegt",

        .badgeActive: "Aktiv",
        .badgePaused: "Pausiert",
        .badgeError: "Fehler",
        .badgeInactive: "Inaktiv",

        .watchNewName: "Neuer Watch",
        .watchExampleName: "Beispiel (example.com)",

        .notifTestBody: "Testbenachrichtigung — so sieht ein Treffer aus.",

        .reasonContentChanged: "Der Inhalt der Seite hat sich geändert.",
        .reasonRelevantChanged: "Der relevante Seiteninhalt hat sich geändert.",
        .reasonKeywordAppeared: "„%@“ ist auf der Seite aufgetaucht.",
        .reasonKeywordDisappeared: "„%@“ ist von der Seite verschwunden.",
        .reasonRegionChanged: "Der überwachte Bereich („%@“) hat sich geändert.",
    ]
}
