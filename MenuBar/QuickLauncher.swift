import AppKit
import QuartzCore

/// The Mac's quick launcher: one round blob that floats above every window (browsers and other
/// apps included), with a button for each tab around it (Alarms, Timers, Notes, To-Do) and a hub
/// in the middle that spins it like a fidget spinner. Drag anywhere to move it (the spot is
/// remembered).
final class QuickLauncher {
    private var panel: NSPanel?
    private var observers: [NSObjectProtocol] = []
    private let open: (URL) -> Void

    init(open: @escaping (URL) -> Void) { self.open = open }

    var isShown: Bool { panel != nil }

    func show() {
        guard panel == nil else { return }
        let size = LauncherView.size
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: size, height: size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        // Above ordinary windows of every app (the status bar level, like menu bar extras), on
        // every Space and over full-screen apps too.
        panel.level = .statusBar
        panel.isFloatingPanel = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false                  // the view draws its own soft shadow
        panel.hidesOnDeactivate = false          // stays when you switch to another app
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.contentView = LauncherView(frame: NSRect(x: 0, y: 0, width: size, height: size), open: open)
        panel.setFrameAutosaveName("AlarmieQuickLauncher")
        if !panel.setFrameUsingName("AlarmieQuickLauncher"), let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.maxX - size - 40, y: screen.maxY - size - 40))
        }
        panel.orderFrontRegardless()
        self.panel = panel

        // Back in front whenever Swiss Alarm goes to the background or the Space changes.
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak panel] _ in
                panel?.orderFrontRegardless()
            },
            NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak panel] _ in
                panel?.orderFrontRegardless()
            },
        ]
    }

    func hide() {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        observers = []
        panel?.orderOut(nil)
        panel = nil
    }
}

private final class LauncherView: NSView {
    static let size: CGFloat = 132
    private static let blobRadius: CGFloat = 56
    private static let hubRadius: CGFloat = 16

    /// Around the blob: top, right, bottom, left (angles in degrees, counterclockwise from right).
    private static let buttons: [(symbol: String, label: String, url: String, angle: CGFloat)] = [
        ("alarm.fill", "Alarms", "alarmapp://alarms", 90),
        ("timer", "Timers", "alarmapp://timers", 0),
        ("note.text", "Notes", "alarmapp://notes", 270),
        ("checklist", "To-Do", "alarmapp://todos", 180),
    ]

    private let open: (URL) -> Void
    private let spinner = CALayer()
    private var mouseDownPoint: NSPoint?
    private var dragged = false

    init(frame: NSRect, open: @escaping (URL) -> Void) {
        self.open = open
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = .clear
        buildLayers()
        toolTip = "Swiss Alarm: click an icon to open that tab, drag to move, click the middle to spin"
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var center: CGPoint { CGPoint(x: Self.size / 2, y: Self.size / 2) }

    private func iconCenter(_ angle: CGFloat) -> CGPoint {
        let r = Self.blobRadius * 0.62, a = angle * .pi / 180
        return CGPoint(x: center.x + r * cos(a), y: center.y + r * sin(a))
    }

    private func buildLayers() {
        spinner.frame = bounds
        layer?.addSublayer(spinner)

        // The blob: one soft orange disc with a gentle gradient and shadow.
        let r = Self.blobRadius
        let blobRect = CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)
        let blob = CAGradientLayer()
        blob.frame = blobRect
        blob.cornerRadius = r
        blob.colors = [NSColor(red: 1, green: 0.62, blue: 0.2, alpha: 1).cgColor, NSColor(red: 1, green: 0.42, blue: 0.08, alpha: 1).cgColor]
        blob.startPoint = CGPoint(x: 0.5, y: 1)
        blob.endPoint = CGPoint(x: 0.5, y: 0)
        blob.borderColor = NSColor.white.withAlphaComponent(0.55).cgColor
        blob.borderWidth = 1.5
        blob.shadowColor = NSColor.black.cgColor
        blob.shadowOpacity = 0.3
        blob.shadowRadius = 8
        blob.shadowOffset = CGSize(width: 0, height: -3)
        spinner.addSublayer(blob)

        // A white icon for each tab around it.
        let config = NSImage.SymbolConfiguration(pointSize: 18, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        for button in Self.buttons {
            guard let image = NSImage(systemSymbolName: button.symbol, accessibilityDescription: button.label)?
                .withSymbolConfiguration(config) else { continue }
            let p = iconCenter(button.angle), side: CGFloat = 24
            let icon = CALayer()
            icon.frame = CGRect(x: p.x - side / 2, y: p.y - side / 2, width: side, height: side)
            icon.contents = image
            icon.contentsGravity = .resizeAspect
            spinner.addSublayer(icon)
        }

        // The hub in the middle.
        let hub = CAShapeLayer()
        let h = Self.hubRadius
        hub.path = CGPath(ellipseIn: CGRect(x: center.x - h, y: center.y - h, width: 2 * h, height: 2 * h), transform: nil)
        hub.fillColor = NSColor(white: 0.12, alpha: 0.9).cgColor
        hub.strokeColor = NSColor.white.withAlphaComponent(0.8).cgColor
        hub.lineWidth = 1.5
        spinner.addSublayer(hub)
        let dot = CAShapeLayer()
        dot.path = CGPath(ellipseIn: CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8), transform: nil)
        dot.fillColor = NSColor.systemOrange.cgColor
        spinner.addSublayer(dot)
    }

    // MARK: Clicks and dragging

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        dragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard !dragged, let start = mouseDownPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        if hypot(point.x - start.x, point.y - start.y) > 3 {
            dragged = true
            window?.performDrag(with: event) // the window follows the mouse until it's released
        }
    }

    override func mouseUp(with event: NSEvent) {
        defer { mouseDownPoint = nil }
        guard !dragged else { return }
        let point = convert(event.locationInWindow, from: nil)
        let dx = point.x - center.x, dy = point.y - center.y
        let distance = hypot(dx, dy)
        if distance <= Self.hubRadius + 4 {
            spin()
            return
        }
        guard distance <= Self.blobRadius + 4 else { return }
        // Which quarter of the blob: the nearest icon's direction.
        let angle = (atan2(dy, dx) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        let nearest = Self.buttons.min { abs(angleBetween($0.angle, angle)) < abs(angleBetween($1.angle, angle)) }
        if let nearest, let url = URL(string: nearest.url) {
            pulse()
            open(url)
        }
    }

    private func angleBetween(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
        let d = (a - b).truncatingRemainder(dividingBy: 360)
        return d > 180 ? d - 360 : (d < -180 ? d + 360 : d)
    }

    /// Two turns that slow to a stop, like a flicked fidget spinner.
    private func spin() {
        spinner.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        spinner.position = CGPoint(x: bounds.midX, y: bounds.midY)
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = 0
        turn.toValue = CGFloat.pi * 4
        turn.duration = 1.4
        turn.timingFunction = CAMediaTimingFunction(controlPoints: 0.15, 0.85, 0.3, 1)
        spinner.add(turn, forKey: "spin")
    }

    /// A small bounce when a tab opens.
    private func pulse() {
        let bounce = CAKeyframeAnimation(keyPath: "transform.scale")
        bounce.values = [1, 0.92, 1.04, 1]
        bounce.duration = 0.25
        spinner.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        spinner.position = CGPoint(x: bounds.midX, y: bounds.midY)
        spinner.add(bounce, forKey: "pulse")
    }
}
