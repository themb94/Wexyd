import SwiftUI
import WexydCore

/// Auswahl an Prüfintervallen für die Picker (GUI-Vokabular, gehört daher
/// in die Shell, nicht in den Core).
enum Intervals {
    static let choices: [TimeInterval] = [30, 60, 300, 900, 1800, 3600]

    static func label(for interval: TimeInterval) -> String {
        switch interval {
        case 30: return "30 Sekunden"
        case 60: return "1 Minute"
        case 300: return "5 Minuten"
        case 900: return "15 Minuten"
        case 1800: return "30 Minuten"
        case 3600: return "1 Stunde"
        default: return "\(Int(interval)) Sekunden"
        }
    }
}

/// Das Verwaltungsfenster: Watches anlegen/bearbeiten/löschen plus
/// allgemeine Einstellungen (Intervall, Autostart, Benachrichtigungen).
struct ManageView: View {
    var body: some View {
        TabView {
            WatchesTab()
                .tabItem { Label("Watches", systemImage: "list.bullet") }
            GeneralTab()
                .tabItem { Label("Allgemein", systemImage: "gearshape") }
        }
        .frame(minWidth: 660, minHeight: 440)
    }
}

// MARK: - Watches-Tab

struct WatchesTab: View {
    @EnvironmentObject private var controller: AppController
    @State private var selection: UUID?

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(controller.watches) { watch in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(watch.isEnabled ? Color.green : Color.secondary)
                                    .frame(width: 8, height: 8)
                                Text(watch.name)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                if controller.erroredWatchIDs.contains(watch.id) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.red)
                                        .help("Letzter Check fehlgeschlagen")
                                }
                                if watch.isSnoozed() {
                                    Image(systemName: "moon.zzz.fill")
                                        .foregroundStyle(.secondary)
                                        .help("Benachrichtigungen pausiert")
                                }
                            }
                            Text(controller.checkInfo[watch.id] ?? "Noch nicht geprüft")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .padding(.vertical, 2)
                        .tag(watch.id)
                    }
                }
                Divider()
                HStack(spacing: 8) {
                    Button {
                        selection = controller.createWatch()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help("Neuen Watch anlegen")

                    Button {
                        if let id = selection {
                            controller.removeWatch(id: id)
                            selection = nil
                        }
                    } label: {
                        Image(systemName: "minus")
                    }
                    .disabled(selection == nil)
                    .help("Ausgewählten Watch löschen")

                    Spacer()
                }
                .buttonStyle(.borderless)
                .padding(8)
            }
            .frame(width: 240)

            Divider()

            if let id = selection, let watch = controller.watches.first(where: { $0.id == id }) {
                WatchEditor(watch: watch)
                    .id(watch.id) // Editor-State pro Auswahl zurücksetzen
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "binoculars")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Wähle links einen Watch aus\noder lege mit + einen neuen an.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

// MARK: - Watch-Editor

struct WatchEditor: View {
    @EnvironmentObject private var controller: AppController

    private enum RuleKind: Hashable {
        case smartContent
        case anyChange
        case keywordDisappears
        case keywordAppears
        case cssSelector
    }

    private let watch: Watch
    @State private var name: String
    @State private var urlString: String
    @State private var isEnabled: Bool
    @State private var interval: TimeInterval?
    @State private var ruleKind: RuleKind
    @State private var keyword: String
    @State private var selector: String

    init(watch: Watch) {
        self.watch = watch
        _name = State(initialValue: watch.name)
        _urlString = State(initialValue: watch.url.absoluteString)
        _isEnabled = State(initialValue: watch.isEnabled)
        _interval = State(initialValue: watch.checkInterval)
        switch watch.rule {
        case .smartContent:
            _ruleKind = State(initialValue: .smartContent)
            _keyword = State(initialValue: "")
            _selector = State(initialValue: "")
        case .anyChange:
            _ruleKind = State(initialValue: .anyChange)
            _keyword = State(initialValue: "")
            _selector = State(initialValue: "")
        case .keywordDisappears(let keyword):
            _ruleKind = State(initialValue: .keywordDisappears)
            _keyword = State(initialValue: keyword)
            _selector = State(initialValue: "")
        case .keywordAppears(let keyword):
            _ruleKind = State(initialValue: .keywordAppears)
            _keyword = State(initialValue: keyword)
            _selector = State(initialValue: "")
        case .cssSelector(let selector):
            _ruleKind = State(initialValue: .cssSelector)
            _keyword = State(initialValue: "")
            _selector = State(initialValue: selector)
        }
    }

    var body: some View {
        Form {
            Section("Seite") {
                TextField("Name", text: $name)
                TextField("URL", text: $urlString, prompt: Text("https://…"))
                Toggle("Aktiv", isOn: $isEnabled)
                Picker("Intervall", selection: $interval) {
                    Text("Standard (aus „Allgemein“)").tag(TimeInterval?.none)
                    ForEach(Intervals.choices, id: \.self) { value in
                        Text(Intervals.label(for: value)).tag(TimeInterval?.some(value))
                    }
                }
            }

            Section("Worauf achten?") {
                Picker("Regel", selection: $ruleKind) {
                    Text("Automatisch (empfohlen)").tag(RuleKind.smartContent)
                    Text("Jede Änderung").tag(RuleKind.anyChange)
                    Text("Keyword verschwindet").tag(RuleKind.keywordDisappears)
                    Text("Keyword erscheint").tag(RuleKind.keywordAppears)
                    Text("CSS-Selektor").tag(RuleKind.cssSelector)
                }
                switch ruleKind {
                case .smartContent:
                    Text("Wexyd erkennt selbst den relevanten Textinhalt und ignoriert Rauschen wie Datum, Uhrzeit, Zähler und Session-IDs. Ideal, wenn du keinen bestimmten Begriff angeben willst.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                case .anyChange:
                    Text("Vergleicht die komplette Antwort — auf Seiten mit dynamischen Inhalten (Datum, Werbung) kann das häufig auslösen.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                case .keywordDisappears, .keywordAppears:
                    TextField(
                        "Keyword",
                        text: $keyword,
                        prompt: Text(ruleKind == .keywordDisappears ? "z. B. ausverkauft" : "z. B. verfügbar")
                    )
                    Text(ruleKind == .keywordDisappears
                         ? "Benachrichtigt, sobald das Keyword nicht mehr im sichtbaren Text der Seite steht — z. B. wenn „ausverkauft“ verschwindet."
                         : "Benachrichtigt, sobald das Keyword im sichtbaren Text der Seite auftaucht — z. B. wenn „verfügbar“ erscheint.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                case .cssSelector:
                    TextField("CSS-Selektor", text: $selector, prompt: Text("z. B. #stock oder .availability"))
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                    Text("Überwacht nur den Textinhalt der Elemente, die auf den Selektor passen. Für erfahrene Nutzer: den Selektor findest du über „Rechtsklick → Untersuchen“ im Browser. Zahlen werden hier bewusst nicht als Rauschen behandelt.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Status") {
                LabeledContent("Letzter Check", value: controller.checkInfo[watch.id] ?? "Noch nicht geprüft")
                if let change = controller.lastChange[watch.id] {
                    if let previous = change.previousExcerpt, !previous.isEmpty {
                        excerptRow(label: "Vorher", text: previous)
                    }
                    if let current = change.currentExcerpt, !current.isEmpty {
                        excerptRow(label: "Nachher", text: current)
                    }
                }
            }

            Section("Benachrichtigungen") {
                if let until = liveWatch.snoozedUntil, until > Date() {
                    LabeledContent("Pausiert bis", value: until.formatted(date: .abbreviated, time: .shortened))
                    Button("Pause aufheben") {
                        controller.endSnooze(liveWatch)
                    }
                } else {
                    Menu("Benachrichtigungen pausieren …") {
                        Button("1 Stunde") { controller.snooze(liveWatch, for: 3600) }
                        Button("4 Stunden") { controller.snooze(liveWatch, for: 4 * 3600) }
                        Button("24 Stunden") { controller.snooze(liveWatch, for: 24 * 3600) }
                    }
                }
            }

            Section {
                HStack {
                    if let message = validationMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    Spacer()
                    Button("Sichern", action: save)
                        .keyboardShortcut(.defaultAction)
                        .disabled(validationMessage != nil)
                }
            }
        }
        .formStyle(.grouped)
    }

    /// Der aktuelle Stand des Watches aus dem Controller — nötig, weil Snooze
    /// extern gesetzt wird und der beim Init eingefrorene `watch` das nicht
    /// mitbekäme.
    private var liveWatch: Watch {
        controller.watches.first(where: { $0.id == watch.id }) ?? watch
    }

    @ViewBuilder
    private func excerptRow(label: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.callout)
                .lineLimit(4)
                .textSelection(.enabled)
        }
    }

    private var trimmedURL: String {
        urlString.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var validationMessage: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Bitte einen Namen angeben."
        }
        guard let url = URL(string: trimmedURL),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            return "Bitte eine vollständige http(s)-URL angeben."
        }
        let needsKeyword = ruleKind == .keywordDisappears || ruleKind == .keywordAppears
        if needsKeyword, keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Bitte ein Keyword angeben."
        }
        if ruleKind == .cssSelector, selector.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Bitte einen CSS-Selektor angeben."
        }
        return nil
    }

    private func save() {
        guard validationMessage == nil, let url = URL(string: trimmedURL) else { return }
        // Vom Live-Stand ausgehen, damit extern gesetzte Felder (z. B. Snooze)
        // beim Sichern der bearbeiteten Felder erhalten bleiben.
        var updated = liveWatch
        updated.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.url = url
        updated.isEnabled = isEnabled
        updated.checkInterval = interval
        let trimmedKeyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSelector = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        switch ruleKind {
        case .smartContent:
            updated.rule = .smartContent
        case .anyChange:
            updated.rule = .anyChange
        case .keywordDisappears:
            updated.rule = .keywordDisappears(trimmedKeyword)
        case .keywordAppears:
            updated.rule = .keywordAppears(trimmedKeyword)
        case .cssSelector:
            updated.rule = .cssSelector(trimmedSelector)
        }
        controller.save(updated)
    }
}

// MARK: - Allgemein-Tab

struct GeneralTab: View {
    @EnvironmentObject private var controller: AppController

    private var intervalChoices: [TimeInterval] {
        var choices = Intervals.choices
        if !choices.contains(controller.defaultInterval) {
            choices.append(controller.defaultInterval)
            choices.sort()
        }
        return choices
    }

    var body: some View {
        Form {
            Section("Prüfung") {
                Picker("Standard-Intervall", selection: $controller.defaultInterval) {
                    ForEach(intervalChoices, id: \.self) { value in
                        Text(Intervals.label(for: value)).tag(value)
                    }
                }
                Text("Gilt für alle Watches ohne eigenes Intervall.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Start") {
                Toggle("Beim Anmelden starten", isOn: $controller.launchAtLogin)
            }

            Section("Benachrichtigungen") {
                LabeledContent("Berechtigung", value: controller.notificationStatus)
                HStack {
                    Button("Testbenachrichtigung senden") {
                        controller.sendTestNotification()
                    }
                    Button("Mitteilungs-Einstellungen öffnen …") {
                        controller.openNotificationSettings()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            controller.refreshNotificationStatus()
        }
    }
}
