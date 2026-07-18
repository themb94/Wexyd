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
            MascotFigure()
                .frame(width: 88, height: 100)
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

/// „Wexy“ — komplett aus SwiftUI-Formen gezeichnet (keine Bild-Assets nötig):
/// ein lila Kerlchen mit großen Augen und Fernglas, das sanft hin- und
/// herwippt und mit dem Fernglas wedelt.
struct MascotFigure: View {
    @State private var isBobbing = false
    @State private var isWaving = false

    private let bodyGradient = LinearGradient(
        colors: [Color.purple.opacity(0.75), Color.purple],
        startPoint: .top,
        endPoint: .bottom
    )

    var body: some View {
        ZStack {
            // Antenne
            VStack(spacing: 0) {
                Circle()
                    .fill(.yellow)
                    .frame(width: 10, height: 10)
                Rectangle()
                    .fill(Color.purple)
                    .frame(width: 3, height: 10)
            }
            .offset(y: -46)

            // Körper
            Ellipse()
                .fill(bodyGradient)
                .frame(width: 74, height: 82)
                .overlay(Ellipse().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 5, y: 2)

            // Augen
            HStack(spacing: 12) {
                MascotEye()
                MascotEye()
            }
            .offset(y: -12)

            // Wangen
            HStack(spacing: 42) {
                Circle().fill(Color.pink.opacity(0.55)).frame(width: 9, height: 9)
                Circle().fill(Color.pink.opacity(0.55)).frame(width: 9, height: 9)
            }
            .offset(y: 2)

            // Lächeln
            MascotSmile()
                .stroke(Color.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .frame(width: 22, height: 9)
                .offset(y: 8)

            // Fernglas — das Markenzeichen der App, fröhlich geschwenkt.
            Image(systemName: "binoculars.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.yellow)
                .rotationEffect(.degrees(isWaving ? -16 : 10), anchor: .bottomLeading)
                .offset(x: 30, y: 24)
                .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: isWaving)
        }
        .rotationEffect(.degrees(isBobbing ? 2.5 : -2.5), anchor: .bottom)
        .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: isBobbing)
        .onAppear {
            isBobbing = true
            isWaving = true
        }
    }
}

struct MascotEye: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(.white)
                .frame(width: 18, height: 18)
            Circle()
                .fill(Color.black.opacity(0.85))
                .frame(width: 8, height: 8)
                .offset(x: 1, y: 1)
            // Glanzpunkt
            Circle()
                .fill(.white)
                .frame(width: 3, height: 3)
                .offset(x: -1, y: -1)
        }
    }
}

struct MascotSmile: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.maxY)
        )
        return path
    }
}
