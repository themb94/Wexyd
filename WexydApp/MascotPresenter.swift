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
/// am Bildschirm, wenn eine Änderung erkannt wurde — zusätzlich zur nativen
/// Notification. Bewusst reine Shell-Sache: der Core weiß nichts von UI.
@MainActor
final class MascotPresenter {
    private static let displayDuration: TimeInterval = 12
    private static let hideAnimationDuration: TimeInterval = 0.4
    private static let screenMargin: CGFloat = 8

    private let model = MascotModel()
    private var panel: NSPanel?
    private var hostingView: NSHostingView<MascotView>?
    private var autoHideTask: Task<Void, Never>?
    private var orderOutTask: Task<Void, Never>?

    func show(_ announcement: MascotAnnouncement) {
        autoHideTask?.cancel()
        orderOutTask?.cancel()

        let panel = ensurePanel()
        model.announcement = announcement
        layout(panel)
        panel.orderFrontRegardless()

        // Sichtbarkeit erst im nächsten Runloop-Durchlauf setzen, damit die
        // Einblendung auch beim allerersten Anzeigen animiert.
        Task { @MainActor [model] in
            model.visible = true
        }

        autoHideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.displayDuration))
            guard !Task.isCancelled else { return }
            self?.hide()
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

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }

        let view = MascotView(
            model: model,
            onOpen: { [weak self] in self?.openAnnouncement() },
            onClose: { [weak self] in self?.hide() }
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

    /// Oben rechts am Hauptbildschirm, direkt unter der Menüleiste — dort,
    /// wo auch System-Notifications erscheinen.
    private func layout(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let size = hostingView?.fittingSize ?? NSSize(width: 400, height: 150)
        let visible = screen.visibleFrame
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

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            bubble
            // 90×105 = exakt 5 pt pro Sprite-Pixel (18 breit, 20 hoch + 1 Wipp-Zeile).
            MascotFigure()
                .frame(width: 90, height: 105)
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
        .frame(width: 260, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.quaternary))
        .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onTapGesture(perform: onOpen)
    }
}

/// „Wexy“ als Pixelart — der Sprite ist als Zeichen-Raster direkt im Code
/// definiert (keine Bild-Assets) und wird per `Canvas` mit ganzzahligen
/// Pixelgrößen gerendert, damit die Kanten gestochen scharf bleiben.
/// Animiert im klassischen Zwei-Frame-Stil: pixelweises Wippen + Blinzeln,
/// bewusst ohne weiche Übergänge.
struct MascotFigure: View {
    /// 18×20-Raster. Zeichen → Farbe siehe `PixelSpriteView.palette`;
    /// `.` ist transparent.
    static let idleFrame: [String] = [
        "........YY........",
        "........YY........",
        "........DD........",
        "......DDDDDD......",
        ".....DPPPPPPD.....",
        "....DPLLPPPPPD....",
        "...DPLPPPPPPPPD...",
        "..DPWWWPPPPWWWPD..",
        "..DPWBWPPPPWBWPD..",
        "..DPWWWPPPPWWWPD..",
        "..DPKKPPPPPPKKPD..",
        "..DPPPBPPPPBPPPD..",
        "..DPPPPBBBBPPPPD..",
        "..DPPYYYPPYYYPPD..",
        "..DPPYOYPPYOYPPD..",
        "..DPPYYYPPYYYPPD..",
        "...DPPPPPPPPPPD...",
        "....DPPPPPPPPD....",
        ".....DDPPPPDD.....",
        ".......DDDD.......",
    ]

    /// Blinzel-Frame: identisch, nur die Augenzeilen sind geschlossen.
    static let blinkFrame: [String] = {
        var rows = idleFrame
        rows[7] = "..DPPPPPPPPPPPPD.."
        rows[8] = "..DPBBBPPPPBBBPD.."
        rows[9] = "..DPPPPPPPPPPPPD.."
        return rows
    }()

    private static let frameDuration: TimeInterval = 0.55

    var body: some View {
        TimelineView(.periodic(from: .now, by: Self.frameDuration)) { context in
            let tick = Int(context.date.timeIntervalSinceReferenceDate / Self.frameDuration)
            PixelSpriteView(
                rows: tick % 7 == 0 ? Self.blinkFrame : Self.idleFrame,
                bobbed: tick % 2 == 1
            )
        }
    }
}

/// Rendert ein Zeichen-Raster als Pixelgrafik. Die Pixelgröße wird auf ganze
/// Punkte abgerundet und das Raster zentriert — so gibt es keine Subpixel-
/// Kanten und keine Fugen zwischen benachbarten Pixeln.
struct PixelSpriteView: View {
    let rows: [String]
    /// Um einen Pixel nach unten versetzt zeichnen (Idle-Wippen).
    let bobbed: Bool

    static let palette: [Character: Color] = [
        "D": Color(red: 0.16, green: 0.09, blue: 0.30),  // Umriss, dunkles Lila
        "P": Color(red: 0.55, green: 0.36, blue: 0.85),  // Körper
        "L": Color(red: 0.73, green: 0.58, blue: 0.96),  // Glanzlicht
        "W": Color.white,                                // Augen
        "B": Color(red: 0.10, green: 0.08, blue: 0.15),  // Pupillen/Mund
        "Y": Color(red: 1.00, green: 0.80, blue: 0.25),  // Fernglas, Antenne
        "O": Color(red: 0.80, green: 0.55, blue: 0.10),  // Fernglas-Schattierung
        "K": Color(red: 0.97, green: 0.56, blue: 0.66),  // Wangen
    ]

    var body: some View {
        Canvas { context, size in
            let gridWidth = rows.first?.count ?? 0
            let gridHeight = rows.count
            guard gridWidth > 0, gridHeight > 0 else { return }
            // +1 Zeile Luft, damit das Wippen nicht unten anstößt.
            let pixel = max(1, min(
                (size.width / CGFloat(gridWidth)).rounded(.down),
                (size.height / CGFloat(gridHeight + 1)).rounded(.down)
            ))
            let xOrigin = ((size.width - pixel * CGFloat(gridWidth)) / 2).rounded(.down)
            let yOrigin = bobbed ? pixel : 0

            for (y, row) in rows.enumerated() {
                for (x, character) in row.enumerated() {
                    guard let color = Self.palette[character] else { continue }
                    let rect = CGRect(
                        x: xOrigin + CGFloat(x) * pixel,
                        y: yOrigin + CGFloat(y) * pixel,
                        width: pixel,
                        height: pixel
                    )
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
    }
}
