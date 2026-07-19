import AppKit
import SwiftUI

/// Inhalt einer Maskottchen-Einblendung. Wie beim NotificationPresenter kommen
/// hier fertige, bereits lokalisierte Texte an — der Presenter bleibt
/// sprachneutral.
struct MascotAnnouncement {
    var title: String
    var message: String
    var hint: String
    /// Ziel beim Klick auf die Sprechblase; `nil` (z. B. Vorschau) schließt nur.
    var url: URL?
}

/// Beobachtbarer Zustand fürs Maskottchen-Panel: was gezeigt wird und ob es
/// gerade sichtbar ist (steuert die Ein-/Ausblend-Animation).
@MainActor
final class MascotModel: ObservableObject {
    @Published var visible = false
    @Published var announcement = MascotAnnouncement(title: "", message: "", hint: "", url: nil)
}

/// Zeigt das Maskottchen „Wexy“ als schwebendes, rahmenloses Panel oben rechts
/// am Bildschirm, wenn eine Änderung erkannt wurde — anstelle der nativen
/// Notification (bei ausgeschaltetem Maskottchen kommt stattdessen diese).
/// Bewusst reine Shell-Sache: der Core weiß nichts von UI.
@MainActor
final class MascotPresenter {
    private static let hideAnimationDuration: TimeInterval = 0.4
    private static let screenMargin: CGFloat = 8
    private static let positionKey = "WexydMascotPosition"

    private let model = MascotModel()
    private var panel: NSPanel?
    private var hostingView: NSHostingView<MascotView>?
    private var autoHideTask: Task<Void, Never>?
    private var orderOutTask: Task<Void, Never>?
    /// Auto-Hide-Dauer der aktuellen Einblendung — zum Wieder-Scharfstellen
    /// nach einem Verschieben.
    private var currentAutoHide: TimeInterval?
    /// Ab dieser Distanz (pt, in Screen-Koordinaten) gilt die Geste als
    /// Verschieben, nicht mehr als Klick.
    private static let dragThreshold: CGFloat = 4

    /// Startpunkte des laufenden Verschiebe-Vorgangs (Maus in Screen-
    /// Koordinaten + Panel-Origin), gesetzt beim ersten Drag-Event.
    private var dragMouseStart: NSPoint?
    private var dragOriginStart: NSPoint?
    /// Wurde der Schwellwert während dieser Geste überschritten? Muss hier im
    /// Presenter über die globale Mausposition ermittelt werden: die Gesten-
    /// Translation der View misst im Panel-Koordinatensystem, und das Panel
    /// wandert beim Verschieben mit der Maus mit — die Translation bliebe
    /// also nahe null und jede Verschiebung sähe wie ein Klick aus.
    private var dragDidMove = false

    /// `autoHideAfter` in Sekunden; `nil` lässt das Maskottchen stehen, bis
    /// der User es wegklickt (Standard-Einstellung).
    func show(_ announcement: MascotAnnouncement, autoHideAfter: TimeInterval?) {
        autoHideTask?.cancel()
        orderOutTask?.cancel()
        currentAutoHide = autoHideAfter

        let panel = ensurePanel()
        model.announcement = announcement
        layout(panel)
        panel.orderFrontRegardless()

        // Sichtbarkeit erst im nächsten Runloop-Durchlauf setzen, damit die
        // Einblendung auch beim allerersten Anzeigen animiert.
        Task { @MainActor [model] in
            model.visible = true
        }

        armAutoHide()
    }

    /// Vergisst die vom User gewählte Position — Wexy erscheint wieder oben
    /// rechts. Ein gerade sichtbares Panel springt sofort zurück.
    func resetPosition() {
        UserDefaults.standard.removeObject(forKey: Self.positionKey)
        if let panel, panel.isVisible {
            layout(panel)
        }
    }

    func hide() {
        autoHideTask?.cancel()
        guard model.visible else { return }
        model.visible = false
        // Panel erst nach der Ausblend-Animation aus der Fensterliste nehmen.
        orderOutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.hideAnimationDuration))
            guard let self, !Task.isCancelled, !self.model.visible else { return }
            self.panel?.orderOut(nil)
        }
    }

    // MARK: - Private

    private func openAnnouncement() {
        if let url = model.announcement.url {
            NSWorkspace.shared.open(url)
        }
        hide()
    }

    /// Läuft bei jedem Drag-Event der Figur: verschiebt das Panel anhand der
    /// globalen Mausposition — nicht der Gesten-Translation, denn die Geste
    /// sitzt im Panel und würde beim Mitbewegen des Fensters rückkoppeln.
    /// Bewegt wird erst ab dem Schwellwert, damit ein Klick das Panel nicht
    /// um ein paar Pixel verrutscht.
    private func figureDragChanged() {
        guard let panel else { return }
        let mouse = NSEvent.mouseLocation
        guard let mouseStart = dragMouseStart, let originStart = dragOriginStart else {
            dragMouseStart = mouse
            dragOriginStart = panel.frame.origin
            dragDidMove = false
            // Während des Verschiebens nicht unterm Cursor wegblenden.
            autoHideTask?.cancel()
            return
        }
        let delta = NSPoint(x: mouse.x - mouseStart.x, y: mouse.y - mouseStart.y)
        if !dragDidMove, hypot(delta.x, delta.y) >= Self.dragThreshold {
            dragDidMove = true
        }
        guard dragDidMove else { return }
        panel.setFrameOrigin(NSPoint(x: originStart.x + delta.x, y: originStart.y + delta.y))
    }

    /// Drag-Ende: ohne Überschreiten des Schwellwerts war es ein Klick auf
    /// Wexy (öffnet wie die Sprechblase), sonst die neue Position merken.
    private func figureDragEnded() {
        let moved = dragDidMove
        dragMouseStart = nil
        dragOriginStart = nil
        dragDidMove = false
        if moved {
            if let panel {
                saveTopLeft(NSPoint(x: panel.frame.minX, y: panel.frame.maxY))
            }
            armAutoHide()
        } else {
            openAnnouncement()
        }
    }

    private func armAutoHide() {
        guard let duration = currentAutoHide else { return }
        autoHideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    /// Als oberer linker Eckpunkt gespeichert: die Panelgröße hängt von der
    /// Textlänge ab, so bleibt die Verankerung trotzdem stabil.
    private func saveTopLeft(_ point: NSPoint) {
        UserDefaults.standard.set(["x": point.x, "y": point.y], forKey: Self.positionKey)
    }

    private func storedTopLeft() -> NSPoint? {
        guard let dict = UserDefaults.standard.dictionary(forKey: Self.positionKey),
              let x = dict["x"] as? Double,
              let y = dict["y"] as? Double else {
            return nil
        }
        return NSPoint(x: x, y: y)
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }

        let view = MascotView(
            model: model,
            onOpen: { [weak self] in self?.openAnnouncement() },
            onClose: { [weak self] in self?.hide() },
            onFigureDrag: { [weak self] in self?.figureDragChanged() },
            onFigureDragEnd: { [weak self] in self?.figureDragEnded() }
        )
        let hosting = NSHostingView(rootView: view)

        // Rahmenlos und non-activating: das Panel schwebt über allem, klaut
        // aber keiner anderen App den Fokus — wie ein Notification-Banner.
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = hosting

        self.panel = panel
        self.hostingView = hosting
        return panel
    }

    /// Platziert das Panel an der vom User gewählten Position (oberer linker
    /// Eckpunkt); ohne gespeicherte Position oben rechts am Hauptbildschirm,
    /// direkt unter der Menüleiste — dort, wo auch System-Notifications
    /// erscheinen.
    private func layout(_ panel: NSPanel) {
        let size = hostingView?.fittingSize ?? NSSize(width: 400, height: 150)

        if let topLeft = storedTopLeft() {
            // Auf den sichtbaren Bereich klemmen, falls sich Auflösung oder
            // Bildschirm-Setup seit dem Speichern geändert haben.
            let screen = NSScreen.screens.first { $0.frame.contains(topLeft) } ?? NSScreen.main
            if let visible = screen?.visibleFrame {
                var origin = NSPoint(x: topLeft.x, y: topLeft.y - size.height)
                origin.x = min(max(origin.x, visible.minX), visible.maxX - size.width)
                origin.y = min(max(origin.y, visible.minY), visible.maxY - size.height)
                panel.setFrame(NSRect(origin: origin, size: size), display: true)
                return
            }
        }

        guard let visible = NSScreen.main?.visibleFrame else { return }
        let origin = NSPoint(
            x: visible.maxX - size.width - Self.screenMargin,
            y: visible.maxY - size.height - Self.screenMargin
        )
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }
}

// MARK: - Views

/// Sprechblase + Figur; blendet sich mit einer kleinen Feder-Animation ein.
struct MascotView: View {
    @ObservedObject var model: MascotModel
    let onOpen: () -> Void
    let onClose: () -> Void
    let onFigureDrag: () -> Void
    /// Ob es Klick oder Verschieben war, entscheidet der Presenter anhand der
    /// globalen Mausposition — die Gesten-Translation taugt dafür nicht, weil
    /// das Panel unter der Geste mitwandert.
    let onFigureDragEnd: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            bubble
            // 84×108 = exakt 6 pt pro Sprite-Pixel (14 breit, 18 hoch).
            MascotFigure()
                .frame(width: 84, height: 108)
                .contentShape(Rectangle())
                // minimumDistance 0 fasst Klick und Verschieben in einer Geste
                // zusammen; die Unterscheidung trifft der Presenter.
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in onFigureDrag() }
                        .onEnded { _ in onFigureDragEnd() }
                )
        }
        .padding(14)
        .opacity(model.visible ? 1 : 0)
        .scaleEffect(model.visible ? 1 : 0.8, anchor: .topTrailing)
        .offset(y: model.visible ? 0 : -20)
        .animation(.spring(response: 0.45, dampingFraction: 0.7), value: model.visible)
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.announcement.title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Text(model.announcement.message)
                .font(.callout)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            if model.announcement.url != nil {
                Text(model.announcement.hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        // Rechts Platz für den Zipfel lassen, damit der Text nicht hineinläuft.
        .padding(.trailing, SpeechBubbleShape.tailLength)
        .frame(width: 260 + SpeechBubbleShape.tailLength, alignment: .leading)
        .background(.regularMaterial, in: SpeechBubbleShape())
        .overlay(SpeechBubbleShape().stroke(.quaternary, lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
        .contentShape(SpeechBubbleShape())
        .onTapGesture(perform: onOpen)
    }
}

/// Sprechblase mit Zipfel am rechten Rand, der auf Wexy zeigt. Eine einzige
/// durchgehende Kontur (statt Rechteck + aufgesetztem Dreieck), damit der
/// Rand-Stroke keine Naht an der Zipfel-Basis zeichnet und Material wie
/// Klickfläche exakt der sichtbaren Form entsprechen.
struct SpeechBubbleShape: Shape {
    static let tailLength: CGFloat = 12
    static let tailWidth: CGFloat = 18
    static let cornerRadius: CGFloat = 14

    func path(in rect: CGRect) -> Path {
        let radius = Self.cornerRadius
        let bodyMaxX = rect.maxX - Self.tailLength
        let tipY = rect.midY

        var path = Path()
        path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
        // Oberkante + Ecke oben rechts
        path.addArc(
            tangent1End: CGPoint(x: bodyMaxX, y: rect.minY),
            tangent2End: CGPoint(x: bodyMaxX, y: rect.minY + radius),
            radius: radius
        )
        // Rechte Kante mit Zipfel Richtung Wexy
        path.addLine(to: CGPoint(x: bodyMaxX, y: tipY - Self.tailWidth / 2))
        path.addLine(to: CGPoint(x: rect.maxX, y: tipY))
        path.addLine(to: CGPoint(x: bodyMaxX, y: tipY + Self.tailWidth / 2))
        // Ecke unten rechts, Unterkante, Ecke unten links
        path.addArc(
            tangent1End: CGPoint(x: bodyMaxX, y: rect.maxY),
            tangent2End: CGPoint(x: bodyMaxX - radius, y: rect.maxY),
            radius: radius
        )
        path.addArc(
            tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
            tangent2End: CGPoint(x: rect.minX, y: rect.maxY - radius),
            radius: radius
        )
        // Linke Kante + Ecke oben links
        path.addArc(
            tangent1End: CGPoint(x: rect.minX, y: rect.minY),
            tangent2End: CGPoint(x: rect.minX + radius, y: rect.minY),
            radius: radius
        )
        path.closeSubpath()
        return path
    }
}

/// „Wexy“ als Pixelart-Ausrufezeichen — passend zur Rolle als
/// Benachrichtigungs-Bote. Der Sprite ist als Zeichen-Raster direkt im Code
/// definiert (keine Bild-Assets) und wird per `Canvas` mit ganzzahligen
/// Pixelgrößen gerendert, damit die Kanten gestochen scharf bleiben.
/// Animiert im klassischen Zwei-Frame-Stil: der Balken hüpft pixelweise
/// Richtung Punkt (der Punkt bleibt stehen) und blinzelt regelmäßig —
/// bewusst ohne weiche Übergänge.
struct MascotFigure: View {
    /// Balken des Ausrufezeichens (14 Spalten breit), Gesicht im oberen Teil.
    /// Zeichen → Farbe siehe `PixelSpriteView.palette`; `.` ist transparent.
    static let bar: [String] = [
        "...DDDDDDDD...",
        "..DPLLPPPPPD..",
        "..DPWWPPWWPD..",
        "..DPWBPPBWPD..",
        "..DPWWPPWWPD..",
        "..DKPPPPPPKD..",
        "..DPPBPPBPPD..",
        "..DPPPBBPPPD..",
        "..DDPPPPPPDD..",
        "...DPPPPPPD...",
        "...DDPPPPDD...",
        "....DPPPPD....",
        ".....DDDD.....",
    ]

    /// Balken mit geschlossenen Augen (Blinzeln).
    static let barBlinking: [String] = {
        var rows = bar
        rows[2] = "..DPPPPPPPPD.."
        rows[3] = "..DPBBPPBBPD.."
        rows[4] = "..DPPPPPPPPD.."
        return rows
    }()

    /// Punkt des Ausrufezeichens.
    static let dot: [String] = [
        ".....DDDD.....",
        "....DLPPPD....",
        "....DPPPPD....",
        ".....DDDD.....",
    ]

    private static let gapRow = ".............."
    private static let frameDuration: TimeInterval = 0.55

    /// Setzt den kompletten Frame zusammen. Beim Wippen rutscht der Balken
    /// einen Pixel nach unten auf den Punkt zu — der Punkt bleibt an Ort und
    /// Stelle, die Gesamthöhe (18 Zeilen) ändert sich nicht.
    static func sprite(bobbed: Bool, blinking: Bool) -> [String] {
        let bar = blinking ? barBlinking : self.bar
        return bobbed ? [gapRow] + bar + dot : bar + [gapRow] + dot
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: Self.frameDuration)) { context in
            let tick = Int(context.date.timeIntervalSinceReferenceDate / Self.frameDuration)
            PixelSpriteView(rows: Self.sprite(bobbed: tick % 2 == 1, blinking: tick % 7 == 0))
        }
    }
}

/// Rendert ein Zeichen-Raster als Pixelgrafik. Die Pixelgröße wird auf ganze
/// Punkte abgerundet und das Raster zentriert — so gibt es keine Subpixel-
/// Kanten und keine Fugen zwischen benachbarten Pixeln.
struct PixelSpriteView: View {
    let rows: [String]

    static let palette: [Character: Color] = [
        "D": Color(red: 0.42, green: 0.18, blue: 0.05),  // Umriss, dunkles Rostbraun
        "P": Color(red: 0.96, green: 0.55, blue: 0.12),  // Körper, Orange
        "L": Color(red: 1.00, green: 0.75, blue: 0.38),  // Glanzlicht
        "W": Color.white,                                // Augen
        "B": Color(red: 0.15, green: 0.09, blue: 0.05),  // Pupillen/Mund
        "K": Color(red: 0.93, green: 0.35, blue: 0.22),  // Wangen
    ]

    var body: some View {
        Canvas { context, size in
            let gridWidth = rows.first?.count ?? 0
            let gridHeight = rows.count
            guard gridWidth > 0, gridHeight > 0 else { return }
            let pixel = max(1, min(
                (size.width / CGFloat(gridWidth)).rounded(.down),
                (size.height / CGFloat(gridHeight)).rounded(.down)
            ))
            let xOrigin = ((size.width - pixel * CGFloat(gridWidth)) / 2).rounded(.down)

            for (y, row) in rows.enumerated() {
                for (x, character) in row.enumerated() {
                    guard let color = Self.palette[character] else { continue }
                    let rect = CGRect(
                        x: xOrigin + CGFloat(x) * pixel,
                        y: CGFloat(y) * pixel,
                        width: pixel,
                        height: pixel
                    )
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
    }
}
