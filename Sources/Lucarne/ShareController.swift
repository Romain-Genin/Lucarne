import AppKit
import CoreMedia
import CoreVideo
import IOSurface
import QuartzCore
@preconcurrency import ScreenCaptureKit

/// Autorisation « Enregistrement de l'écran »
enum ScreenPermission {
    static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    static func request() {
        _ = CGRequestScreenCaptureAccess()
    }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// Capture en continu une zone d'un écran (ScreenCaptureKit), sans les fenêtres de Lucarne.
/// `@unchecked Sendable` : l'état (stream, generation, callbacks) n'est lu et modifié
/// que sur la file principale ; la file de capture ne fait que transmettre les images.
final class ScreenStreamer: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    var onFrame: ((IOSurface) -> Void)?
    /// Échec au démarrage
    var onError: ((Error) -> Void)?
    /// Arrêt imprévu (par exemple depuis le Centre de contrôle de macOS)
    var onStop: (() -> Void)?

    private var stream: SCStream?
    private var generation = 0
    private let queue = DispatchQueue(label: "lucarne.capture", qos: .userInteractive)

    static func configuration(sourceRect: CGRect, outputSize: CGSize, showsCursor: Bool) -> SCStreamConfiguration {
        let config = SCStreamConfiguration()
        config.sourceRect = sourceRect
        config.width = max(2, Int(outputSize.width))
        config.height = max(2, Int(outputSize.height))
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = showsCursor
        config.queueDepth = 5
        return config
    }

    func start(displayID: CGDirectDisplayID, sourceRect: CGRect, outputSize: CGSize, showsCursor: Bool) {
        generation += 1
        let token = generation
        let config = ScreenStreamer.configuration(sourceRect: sourceRect, outputSize: outputSize, showsCursor: showsCursor)

        Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
                    throw NSError(domain: "Lucarne", code: 1,
                                  userInfo: [NSLocalizedDescriptionKey: "Écran introuvable pour la capture."])
                }
                // On exclut toutes les fenêtres de Lucarne (cadre, miroir, éditeur…)
                let ownApp = content.applications.filter { $0.processID == getpid() }
                let filter = SCContentFilter(display: display, excludingApplications: ownApp, exceptingWindows: [])
                let stream = SCStream(filter: filter, configuration: config, delegate: self)
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: self.queue)
                try await stream.startCapture()
                DispatchQueue.main.async {
                    if token == self.generation {
                        self.stream = stream
                    } else {
                        Task { try? await stream.stopCapture() }
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    if token == self.generation { self.onError?(error) }
                }
            }
        }
    }

    func update(sourceRect: CGRect, outputSize: CGSize, showsCursor: Bool) {
        guard let stream = stream else { return }
        let config = ScreenStreamer.configuration(sourceRect: sourceRect, outputSize: outputSize, showsCursor: showsCursor)
        Task { try? await stream.updateConfiguration(config) }
    }

    func stop() {
        generation += 1
        guard let stream = stream else { return }
        self.stream = nil
        Task { try? await stream.stopCapture() }
    }

    // MARK: SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let rawStatus = attachments.first?[SCStreamFrameInfo.status] as? Int,
              let status = SCFrameStatus(rawValue: rawStatus), status == .complete,
              let pixelBuffer = sampleBuffer.imageBuffer,
              let surfaceRef = CVPixelBufferGetIOSurface(pixelBuffer)?.takeUnretainedValue() else { return }
        let surface = unsafeBitCast(surfaceRef, to: IOSurface.self)
        DispatchQueue.main.async { [weak self] in
            self?.onFrame?(surface)
        }
    }

    // MARK: SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.stream === stream else { return }
            self.stream = nil
            self.onStop?()
        }
    }
}

/// Affiche les images capturées (calque « hébergé », sans dessin AppKit)
final class MirrorView: PassthroughView {
    private let hostLayer = CALayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        hostLayer.contentsGravity = .resize
        hostLayer.actions = ["contents": NSNull()]
        layer = hostLayer
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    func show(_ surface: IOSurface) {
        hostLayer.contents = surface
    }
}

/// Cadre rouge autour de la zone (visible de toi seul : Lucarne est exclue de la capture)
final class ZoneRingView: PassthroughView {
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 6, yRadius: 6)
        path.lineWidth = 3
        NSColor.systemRed.setStroke()
        path.stroke()
    }
}

/// Partage d'une zone de l'écran : la zone est recopiée en direct dans une fenêtre
/// « Lucarne – Zone partagée », qu'on présente dans Meet comme n'importe quelle fenêtre.
/// Cette fenêtre est placée derrière toutes les autres, exactement sous la zone :
/// invisible en pratique, mais capturée par Meet en pleine résolution.
final class ShareController: NSObject {
    static let shared = ShareController()
    static let windowTitle = "Lucarne – Zone partagée"

    private let streamer = ScreenStreamer()
    private let editor = ZoneEditorController()
    private var ringWindow: NSWindow?
    private var mirrorWindow: NSWindow?
    private var mirrorView: MirrorView?
    private var activity: NSObjectProtocol?
    private var currentDisplayID: CGDirectDisplayID = 0

    private override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(zoneChanged), name: ShareZone.didChange, object: nil)
        center.addObserver(self, selector: #selector(appActivated),
                           name: NSApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(screensChanged),
                           name: NSApplication.didChangeScreenParametersNotification, object: nil)

        streamer.onFrame = { [weak self] surface in
            self?.mirrorView?.show(surface)
        }
        streamer.onError = { [weak self] error in
            self?.stop()
            Dialogs.message("Impossible de partager la zone", error.localizedDescription)
        }
        streamer.onStop = { [weak self] in
            self?.stop()
        }
    }

    var isSharing: Bool { ShareZone.shared.isSharing }

    func toggle() {
        if isSharing { stop() } else { start() }
    }

    func start() {
        guard !isSharing else { return }
        guard ScreenPermission.isGranted else {
            ScreenPermission.request()
            if Dialogs.confirm(title: "Autorisation « Enregistrement de l'écran » requise",
                               message: "Activez Lucarne dans Réglages Système → Confidentialité et sécurité → Enregistrement de l'écran, puis quittez et relancez Lucarne.",
                               button: "Ouvrir les réglages") {
                ScreenPermission.openSettings()
            }
            return
        }
        let zone = ShareZone.shared
        guard let screen = zone.screen, !zone.rect.isEmpty else {
            NSSound.beep()
            return
        }

        createWindows()
        layoutWindows()
        currentDisplayID = screen.displayID
        streamer.start(displayID: screen.displayID,
                       sourceRect: ShareController.sourceRect(zone.rect, on: screen),
                       outputSize: ShareController.outputSize(zone.rect, on: screen),
                       showsCursor: zone.showCursor)
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical],
                                                         reason: "Partage de la zone d'écran")
        zone.isSharing = true
    }

    func stop() {
        streamer.stop()
        ringWindow?.orderOut(nil)
        ringWindow = nil
        mirrorWindow?.orderOut(nil)
        mirrorWindow = nil
        mirrorView = nil
        if let activity = activity {
            ProcessInfo.processInfo.endActivity(activity)
        }
        activity = nil
        ShareZone.shared.isSharing = false
    }

    func editZone() {
        editor.onCommit = { rect in
            ShareZone.shared.setRect(rect)
        }
        editor.show(current: ShareZone.shared.rect)
    }

    /// Met la fenêtre active exactement dans la zone (nécessite l'accès « Accessibilité »)
    func placeFocusedWindow() {
        guard AXPermission.isTrusted else {
            AXPermission.prompt()
            return
        }
        guard let window = ManagedWindow.focused() else {
            NSSound.beep()
            return
        }
        window.setFrame(ScreenMath.toAX(ShareZone.shared.rect))
        window.raise()
    }

    // MARK: Fenêtres

    private func createWindows() {
        let view = MirrorView(frame: .zero)
        let mirror = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        mirror.title = ShareController.windowTitle
        mirror.isOpaque = false
        mirror.backgroundColor = .clear
        mirror.hasShadow = false
        mirror.ignoresMouseEvents = true
        mirror.isReleasedWhenClosed = false
        mirror.isExcludedFromWindowsMenu = true
        mirror.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        mirror.contentView = view
        mirrorWindow = mirror
        mirrorView = view

        let ring = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        ring.isOpaque = false
        ring.backgroundColor = .clear
        ring.hasShadow = false
        ring.ignoresMouseEvents = true
        ring.isReleasedWhenClosed = false
        ring.isExcludedFromWindowsMenu = true
        ring.level = .floating
        ring.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        ring.contentView = ZoneRingView(frame: .zero)
        ringWindow = ring
    }

    private func layoutWindows() {
        let zone = ShareZone.shared
        mirrorWindow?.setFrame(zone.rect, display: true)
        mirrorWindow?.orderBack(nil)

        ringWindow?.setFrame(zone.rect.insetBy(dx: -4, dy: -4), display: true)
        ringWindow?.contentView?.needsDisplay = true
        if zone.showBorder && !zone.isAdjusting {
            ringWindow?.orderFrontRegardless()
        } else {
            ringWindow?.orderOut(nil)
        }
    }

    @objc private func zoneChanged() {
        guard isSharing else { return }
        layoutWindows()
        scheduleStreamUpdate()
    }

    /// Pendant un glissement, la zone change à chaque mouvement de souris :
    /// on regroupe les mises à jour de la capture (20 par seconde au plus).
    private var streamUpdatePending = false

    private func scheduleStreamUpdate() {
        guard !streamUpdatePending else { return }
        streamUpdatePending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self = self else { return }
            self.streamUpdatePending = false
            self.applyStreamConfiguration()
        }
    }

    private func applyStreamConfiguration() {
        let zone = ShareZone.shared
        guard isSharing, let screen = zone.screen else { return }
        let source = ShareController.sourceRect(zone.rect, on: screen)
        let size = ShareController.outputSize(zone.rect, on: screen)
        if screen.displayID != currentDisplayID {
            // Zone déplacée sur un autre écran : nouvelle capture
            streamer.stop()
            currentDisplayID = screen.displayID
            streamer.start(displayID: screen.displayID, sourceRect: source, outputSize: size, showsCursor: zone.showCursor)
        } else {
            streamer.update(sourceRect: source, outputSize: size, showsCursor: zone.showCursor)
        }
    }

    /// Activer Lucarne ramène toutes ses fenêtres devant : on renvoie le miroir à l'arrière-plan.
    @objc private func appActivated() {
        mirrorWindow?.orderBack(nil)
    }

    @objc private func screensChanged() {
        ShareZone.shared.reload()
    }

    // MARK: Géométrie

    /// Zone en points, relative à l'écran, origine en haut à gauche (attendu par ScreenCaptureKit)
    static func sourceRect(_ rect: CGRect, on screen: NSScreen) -> CGRect {
        let f = screen.frame
        return CGRect(x: rect.minX - f.minX, y: f.maxY - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Résolution de capture : pixels réels de la zone, plafonnés à 3840 de large
    static func outputSize(_ rect: CGRect, on screen: NSScreen) -> CGSize {
        let scale = screen.backingScaleFactor
        var width = rect.width * scale
        var height = rect.height * scale
        let maxWidth: CGFloat = 3840
        if width > maxWidth {
            height = height * maxWidth / width
            width = maxWidth
        }
        return CGSize(width: (width / 2).rounded() * 2, height: (height / 2).rounded() * 2)
    }
}
