import SwiftUI
import WexydCore

/// Auswahl an Prüfintervallen für die Picker. Die Labels kommen aus dem
/// LocalizationManager (Sprachvokabular gehört in die Shell, nicht in den Core).
enum Intervals {
    static let choices: [TimeInterval] = [30, 60, 300, 900, 1800, 3600]
}

/// Icon + Farbe je Regeltyp — gibt der Oberfläche auf einen Blick Kontext,
/// welche Art von Überwachung ein Watch nutzt.
struct RuleStyle {
    let symbol: String
    let tint: Color

    init(_ rule: DetectionRule) {
        switch rule {
        case .smartContent:
            symbol = "wand.and.stars"
            tint = .purple
        case .anyChange:
            symbol = "arrow.triangle.2.circlepath"
            tint = .gray
        case .keywordAppears:
            symbol = "text.badge.plus"
            tint = .green
        case .keywordDisappears:
            symbol = "text.badge.minus"
            tint = .orange
        case .cssSelector:
            symbol = "chevron.left.forwardslash.chevron.right"
            tint = .blue
        }
    }
}

/// Das Regel-Icon in einem dezent getönten, abgerundeten Quadrat.
struct RuleIcon: View {
    let rule: DetectionRule
    var size: CGFloat = 26

    var body: some View {
        let style = RuleStyle(rule)
        Image(systemName: style.symbol)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(style.tint)
            .frame(width: size, height: size)
            .background(style.tint.opacity(0.15), in: RoundedRectangle(cornerRadius: size * 0.26))
    }
}

/// Das Verwaltungsfenster: Watches anlegen/bearbeiten/löschen plus
/// allgemeine Einstellungen (Sprache, Intervall, Autostart, Benachrichtigungen).
struct ManageView: View {
    @EnvironmentObject private var loc: LocalizationManager

    var body: some View {
        TabView {
            WatchesTab()
                .tabItem { Label(loc.t(.tabWatches), systemImage: "list.bullet") }
            GeneralTab()
                .tabItem { Label(loc.t(.tabGeneral), systemImage: "gearshape") }
        }
        .frame(minWidth: 660, minHeight: 460)
    }
}

// MARK: - Watches-Tab

struct WatchesTab: View {
    @EnvironmentObject private var controller: AppController
    @EnvironmentObject private var loc: LocalizationManager
    @State private var selection: UUID?
    @State private var showingAddSheet = false

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(controller.watches) { watch in
                        HStack(spacing: 10) {
                            RuleIcon(rule: watch.rule)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(watch.name)
                                    .lineLimit(1)
                                Text(controller.checkInfo[watch.id] ?? loc.t(.infoNeverChecked))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            if controller.erroredWatchIDs.contains(watch.id) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.red)
                                    .help(loc.t(.errorBadgeHelp))
                            } else if watch.isSnoozed() {
                                Image(systemName: "moon.zzz.fill")
                                    .foregroundStyle(.orange)
                                    .help(loc.t(.snoozeBadgeHelp))
                            }
                        }
                        .padding(.vertical, 3)
                        .opacity(watch.isEnabled ? 1 : 0.5)
                        .tag(watch.id)
                    }
                }
                Divider()
                HStack(spacing: 8) {
                    Button {
                        showingAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help(loc.t(.watchAddHelp))

                    Button {
                        if let id = selection {
                            controller.removeWatch(id: id)
                            selection = nil
                        }
                    } label: {
                        Image(systemName: "minus")
                    }
                    .disabled(selection == nil)
                    .help(loc.t(.watchRemoveHelp))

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
                VStack(spacing: 12) {
                    Image(systemName: "binoculars")
                        .font(.system(size: 44))
                        .foregroundStyle(.tertiary)
                    Text(loc.t(.watchesEmpty))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.background)
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            AddWatchSheet { name, url in
                selection = controller.createWatch(name: name, url: url)
            }
            .environmentObject(loc)
        }
    }
}

// MARK: - Hinzufügen-Dialog

/// Popup zum Anlegen eines Watches: fragt URL (Pflicht) und optionalen Namen ab.
struct AddWatchSheet: View {
    @EnvironmentObject private var loc: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var urlString = ""

    /// Wird mit gültigem Namen + URL aufgerufen, wenn der User bestätigt.
    let onAdd: (String, URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(loc.t(.addWatchTitle))
                .font(.headline)

            VStack(alignment: .leading, spacing: 10) {
                TextField(loc.t(.fieldURL), text: $urlString, prompt: Text(verbatim: "https://…"))
                    .textFieldStyle(.roundedBorder)
                VStack(alignment: .leading, spacing: 4) {
                    TextField(loc.t(.fieldName), text: $name, prompt: Text(loc.t(.addWatchNamePrompt)))
                        .textFieldStyle(.roundedBorder)
                    Text(loc.t(.addWatchNameHint))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack {
                Spacer()
                Button(loc.t(.actionCancel)) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(loc.t(.actionAdd)) { confirm() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(resolvedURL == nil)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private var resolvedURL: URL? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            return nil
        }
        return url
    }

    private func confirm() {
        guard let url = resolvedURL else { return }
        onAdd(name.trimmingCharacters(in: .whitespacesAndNewlines), url)
        dismiss()
    }
}

// MARK: - Keyword-Dialog

/// Popup zum Eingeben/Ändern des Keywords, nach dem gesucht werden soll.
struct KeywordSheet: View {
    @EnvironmentObject private var loc: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    let appears: Bool
    @State private var keyword: String
    let onSave: (String) -> Void

    init(initial: String, appears: Bool, onSave: @escaping (String) -> Void) {
        self.appears = appears
        self.onSave = onSave
        _keyword = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(loc.t(.keywordSheetTitle))
                .font(.headline)

            TextField(
                loc.t(.fieldKeyword),
                text: $keyword,
                prompt: Text(appears ? loc.t(.keywordAppearsPrompt) : loc.t(.keywordDisappearsPrompt))
            )
            .textFieldStyle(.roundedBorder)

            Text(appears ? loc.t(.ruleKeywordAppearsDesc) : loc.t(.ruleKeywordDisappearsDesc))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Spacer()
                Button(loc.t(.actionCancel)) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(loc.t(.actionSave)) {
                    onSave(keyword.trimmingCharacters(in: .whitespacesAndNewlines))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

// MARK: - Watch-Editor

struct WatchEditor: View {
    @EnvironmentObject private var controller: AppController
    @EnvironmentObject private var loc: LocalizationManager

    private enum RuleKind: Hashable {
        case smartContent
        case anyChange
        case keywordDisappears
        case keywordAppears
        case cssSelector
    }

    /// Welches Einzelfeld gerade in einem eigenen Fenster bearbeitet wird.
    private enum EditorSheet: Int, Identifiable {
        case name, url, keyword, selector
        var id: Int { rawValue }
    }

    private let watch: Watch
    @State private var name: String
    @State private var urlString: String
    @State private var isEnabled: Bool
    @State private var interval: TimeInterval?
    @State private var ruleKind: RuleKind
    @State private var keyword: String
    @State private var selector: String
    @State private var activeSheet: EditorSheet?
    /// Zuletzt gespeicherter Stand — verhindert doppelte Saves (jeder Save löst
    /// über die Engine einen frischen Check aus).
    @State private var lastPersisted: Watch

    init(watch: Watch) {
        self.watch = watch
        _lastPersisted = State(initialValue: watch)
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
        VStack(spacing: 0) {
            header
            Divider()
            editorForm
        }
        .sheet(item: $activeSheet) { sheet in
            editSheet(for: sheet).environmentObject(loc)
        }
    }

    /// Baut das Bearbeiten-Fenster für das jeweilige Feld. Jedes Fenster
    /// speichert genau sein Feld über den Callback und übernimmt es sofort.
    @ViewBuilder
    private func editSheet(for sheet: EditorSheet) -> some View {
        switch sheet {
        case .name:
            SingleFieldSheet(
                title: loc.t(.fieldName),
                fieldLabel: loc.t(.fieldName),
                prompt: loc.t(.fieldName),
                initial: name,
                validate: { $0.isEmpty ? loc.t(.validationName) : nil }
            ) { value in
                name = value
                persist()
            }
        case .url:
            SingleFieldSheet(
                title: loc.t(.fieldURL),
                fieldLabel: loc.t(.fieldURL),
                prompt: "https://…",
                initial: urlString,
                validate: { Self.isValidURL($0) ? nil : loc.t(.validationURL) }
            ) { value in
                urlString = value
                persist()
            }
        case .keyword:
            KeywordSheet(initial: keyword, appears: ruleKind == .keywordAppears) { newKeyword in
                keyword = newKeyword
                persist()
            }
        case .selector:
            SingleFieldSheet(
                title: loc.t(.fieldCSSSelector),
                fieldLabel: loc.t(.fieldCSSSelector),
                prompt: loc.t(.cssPrompt),
                monospaced: true,
                initial: selector,
                validate: { $0.isEmpty ? loc.t(.validationSelector) : nil }
            ) { value in
                selector = value
                persist()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            RuleIcon(rule: liveWatch.rule, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(name.isEmpty ? loc.t(.watchNewName) : name)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                urlSubtitle
            }
            Spacer(minLength: 8)
            statusBadge
        }
        .padding(16)
        .background(RuleStyle(liveWatch.rule).tint.opacity(0.08))
    }

    @ViewBuilder
    private var urlSubtitle: some View {
        if let url = URL(string: trimmedURL), let host = url.host {
            Link(destination: url) {
                HStack(spacing: 3) {
                    Image(systemName: "link").font(.caption2)
                    Text(host).font(.callout)
                }
            }
            .foregroundStyle(.secondary)
        } else {
            Text(trimmedURL.isEmpty ? " " : trimmedURL)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var statusBadge: some View {
        let info = badgeInfo
        return HStack(spacing: 4) {
            Image(systemName: info.symbol).font(.caption2)
            Text(info.text).font(.caption).fontWeight(.medium)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(info.color)
        .background(info.color.opacity(0.15), in: Capsule())
    }

    private var badgeInfo: (text: String, color: Color, symbol: String) {
        if controller.erroredWatchIDs.contains(watch.id) {
            return (loc.t(.badgeError), .red, "exclamationmark.triangle.fill")
        }
        if liveWatch.isSnoozed() {
            return (loc.t(.badgePaused), .orange, "moon.zzz.fill")
        }
        if !liveWatch.isEnabled {
            return (loc.t(.badgeInactive), .gray, "pause.circle.fill")
        }
        return (loc.t(.badgeActive), .green, "checkmark.circle.fill")
    }

    private var editorForm: some View {
        Form {
            Section(loc.t(.sectionPage)) {
                fieldRow(label: loc.t(.fieldName),
                         value: name.isEmpty ? loc.t(.watchNewName) : name) {
                    activeSheet = .name
                }
                fieldRow(label: loc.t(.fieldURL), value: trimmedURL) {
                    activeSheet = .url
                }
                Toggle(loc.t(.fieldActive), isOn: $isEnabled)
                    .onChange(of: isEnabled) { _, _ in persist() }
                Picker(loc.t(.fieldInterval), selection: $interval) {
                    Text(loc.t(.intervalDefault)).tag(TimeInterval?.none)
                    ForEach(Intervals.choices, id: \.self) { value in
                        Text(loc.intervalLabel(value)).tag(TimeInterval?.some(value))
                    }
                }
                .onChange(of: interval) { _, _ in persist() }
            }

            Section(loc.t(.sectionWatchWhat)) {
                Picker(loc.t(.fieldRule), selection: $ruleKind) {
                    Text(loc.t(.ruleSmart)).tag(RuleKind.smartContent)
                    Text(loc.t(.ruleAny)).tag(RuleKind.anyChange)
                    Text(loc.t(.ruleKeywordDisappears)).tag(RuleKind.keywordDisappears)
                    Text(loc.t(.ruleKeywordAppears)).tag(RuleKind.keywordAppears)
                    Text(loc.t(.ruleCSS)).tag(RuleKind.cssSelector)
                }
                .onChange(of: ruleKind) { _, _ in persist() }
                switch ruleKind {
                case .smartContent:
                    Text(loc.t(.ruleSmartDesc))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                case .anyChange:
                    Text(loc.t(.ruleAnyDesc))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                case .keywordDisappears, .keywordAppears:
                    fieldRow(label: loc.t(.fieldKeyword),
                             value: keyword.isEmpty ? loc.t(.keywordNone) : keyword) {
                        activeSheet = .keyword
                    }
                    Text(ruleKind == .keywordDisappears ? loc.t(.ruleKeywordDisappearsDesc) : loc.t(.ruleKeywordAppearsDesc))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(loc.t(.validationKeyword))
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                case .cssSelector:
                    fieldRow(label: loc.t(.fieldCSSSelector),
                             value: selector.isEmpty ? loc.t(.keywordNone) : selector,
                             monospaced: true) {
                        activeSheet = .selector
                    }
                    Text(loc.t(.ruleCSSDesc))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if selector.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(loc.t(.validationSelector))
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }

            Section(loc.t(.sectionStatus)) {
                LabeledContent(loc.t(.statusLastCheck), value: controller.checkInfo[watch.id] ?? loc.t(.infoNeverChecked))
                if let change = controller.lastChange[watch.id] {
                    if let previous = change.previousExcerpt, !previous.isEmpty {
                        excerptRow(label: loc.t(.diffBefore), text: previous)
                    }
                    if let current = change.currentExcerpt, !current.isEmpty {
                        excerptRow(label: loc.t(.diffAfter), text: current)
                    }
                }
            }

            Section(loc.t(.sectionNotifications)) {
                if let until = liveWatch.snoozedUntil, until > Date() {
                    LabeledContent(loc.t(.snoozeUntil), value: until.formatted(date: .abbreviated, time: .shortened))
                    Button(loc.t(.snoozeEnd)) {
                        controller.endSnooze(liveWatch)
                    }
                } else {
                    Menu(loc.t(.snoozeMenu)) {
                        Button(loc.t(.snooze1h)) { controller.snooze(liveWatch, for: 3600) }
                        Button(loc.t(.snooze4h)) { controller.snooze(liveWatch, for: 4 * 3600) }
                        Button(loc.t(.snooze24h)) { controller.snooze(liveWatch, for: 24 * 3600) }
                    }
                }
            }

        }
        .formStyle(.grouped)
    }

    /// Eine Formular-Zeile, die den aktuellen Wert eines Feldes zeigt und per
    /// Stift-Button ein eigenes Bearbeiten-Fenster öffnet.
    @ViewBuilder
    private func fieldRow(label: String, value: String, monospaced: Bool = false,
                          edit: @escaping () -> Void) -> some View {
        LabeledContent(label) {
            HStack(spacing: 8) {
                Text(value)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .font(monospaced ? .system(.body, design: .monospaced) : .body)
                Button(action: edit) {
                    Image(systemName: "square.and.pencil")
                }
                .buttonStyle(.borderless)
                .help(label)
            }
        }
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

    /// http/https-URL mit Host? (Validierung im URL-Fenster.)
    private static func isValidURL(_ string: String) -> Bool {
        guard let url = URL(string: string),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else {
            return false
        }
        return true
    }

    /// Baut aus dem aktuellen Editor-Stand einen gültigen Watch — oder nil,
    /// wenn etwas fehlt (z. B. Keyword/Selektor noch nicht gesetzt).
    private func validatedWatch() -> Watch? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, Self.isValidURL(trimmedURL),
              let url = URL(string: trimmedURL) else {
            return nil
        }
        let trimmedKeyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSelector = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        let rule: DetectionRule
        switch ruleKind {
        case .smartContent:
            rule = .smartContent
        case .anyChange:
            rule = .anyChange
        case .keywordDisappears:
            guard !trimmedKeyword.isEmpty else { return nil }
            rule = .keywordDisappears(trimmedKeyword)
        case .keywordAppears:
            guard !trimmedKeyword.isEmpty else { return nil }
            rule = .keywordAppears(trimmedKeyword)
        case .cssSelector:
            guard !trimmedSelector.isEmpty else { return nil }
            rule = .cssSelector(trimmedSelector)
        }
        // Vom Live-Stand ausgehen, damit extern gesetzte Felder (z. B. Snooze)
        // erhalten bleiben.
        var updated = liveWatch
        updated.name = trimmedName
        updated.url = url
        updated.isEnabled = isEnabled
        updated.checkInterval = interval
        updated.rule = rule
        return updated
    }

    /// Übernimmt Änderungen automatisch — aber nur bei gültigem Stand und nur,
    /// wenn sich an den bearbeitbaren Feldern gegenüber dem zuletzt gespeicherten
    /// Watch wirklich etwas geändert hat (sonst überflüssige Checks).
    private func persist() {
        guard let updated = validatedWatch() else { return }
        guard updated.name != lastPersisted.name
            || updated.url != lastPersisted.url
            || updated.isEnabled != lastPersisted.isEnabled
            || updated.checkInterval != lastPersisted.checkInterval
            || updated.rule != lastPersisted.rule else {
            return
        }
        lastPersisted = updated
        controller.save(updated)
    }
}

/// Kleines Fenster zum Bearbeiten eines einzelnen Textfeldes (Name, URL,
/// Selektor). Speichert genau dieses Feld über den `onSave`-Callback.
struct SingleFieldSheet: View {
    @EnvironmentObject private var loc: LocalizationManager
    @Environment(\.dismiss) private var dismiss

    let title: String
    let fieldLabel: String
    let prompt: String
    var monospaced = false
    let initial: String
    /// Liefert nil, wenn der getrimmte Wert gültig ist, sonst eine Meldung.
    let validate: (String) -> String?
    let onSave: (String) -> Void

    @State private var value: String

    init(title: String, fieldLabel: String, prompt: String, monospaced: Bool = false,
         initial: String, validate: @escaping (String) -> String?,
         onSave: @escaping (String) -> Void) {
        self.title = title
        self.fieldLabel = fieldLabel
        self.prompt = prompt
        self.monospaced = monospaced
        self.initial = initial
        self.validate = validate
        self.onSave = onSave
        _value = State(initialValue: initial)
    }

    private var trimmed: String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var error: String? { validate(trimmed) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.headline)

            TextField(fieldLabel, text: $value, prompt: Text(prompt))
                .textFieldStyle(.roundedBorder)
                .font(monospaced ? .system(.body, design: .monospaced) : .body)
                .onSubmit(commit)

            if let error, !trimmed.isEmpty {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button(loc.t(.actionCancel)) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(loc.t(.actionSave), action: commit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(error != nil)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func commit() {
        guard error == nil else { return }
        onSave(trimmed)
        dismiss()
    }
}

// MARK: - Allgemein-Tab

struct GeneralTab: View {
    @EnvironmentObject private var controller: AppController
    @EnvironmentObject private var loc: LocalizationManager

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
            Section(loc.t(.sectionLanguage)) {
                Picker(loc.t(.languagePicker), selection: $loc.language) {
                    Text(loc.t(.languageSystem)).tag(AppLanguage.system)
                    Text(loc.t(.languageEnglish)).tag(AppLanguage.english)
                    Text(loc.t(.languageGerman)).tag(AppLanguage.german)
                }
                Text(loc.t(.languageNote))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(loc.t(.sectionChecking)) {
                Picker(loc.t(.defaultInterval), selection: $controller.defaultInterval) {
                    ForEach(intervalChoices, id: \.self) { value in
                        Text(loc.intervalLabel(value)).tag(value)
                    }
                }
                Text(loc.t(.defaultIntervalDesc))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section(loc.t(.sectionStart)) {
                Toggle(loc.t(.menuLaunchAtLogin), isOn: $controller.launchAtLogin)
            }

            Section(loc.t(.sectionNotifications)) {
                LabeledContent(loc.t(.notifPermission), value: controller.notificationStatus)
                HStack {
                    Button(loc.t(.notifSendTest)) {
                        controller.sendTestNotification()
                    }
                    Button(loc.t(.notifOpenSettings)) {
                        controller.openNotificationSettings()
                    }
                }
            }

            Section(loc.t(.sectionMascot)) {
                Toggle(loc.t(.mascotToggle), isOn: $controller.mascotEnabled)
                Picker(loc.t(.mascotDuration), selection: $controller.mascotDuration) {
                    Text(loc.t(.mascotDurationManual)).tag(TimeInterval(0))
                    Text(loc.t(.intervalCustom, 10)).tag(TimeInterval(10))
                    Text(loc.t(.interval30s)).tag(TimeInterval(30))
                    Text(loc.t(.interval1m)).tag(TimeInterval(60))
                }
                .disabled(!controller.mascotEnabled)
                HStack {
                    Button(loc.t(.mascotPreview)) {
                        controller.previewMascot()
                    }
                    Button(loc.t(.mascotResetPosition)) {
                        controller.resetMascotPosition()
                    }
                }
                Text(loc.t(.mascotDesc))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            controller.refreshNotificationStatus()
        }
    }
}
