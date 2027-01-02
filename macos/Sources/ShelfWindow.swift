import AppKit

// The perch under the cat, in a panel of its own just behind the cat's, so a still board costs nothing while the cat
// moves. It can be taken anywhere on the perch and dragged, and the cat goes with it.
final class ShelfWindow: NSPanel {
    var spec: ShelfSpec? {
        didSet {
            board.needsDisplay = true
            snow = spec.map(SnowShelf.init)
        }
    }
    // Where snow lies on it.
    private(set) var snow: SnowShelf?
    // The corner the cat lies over, in top-left coordinates, as the hand moves it.
    var onDrag: ((CGPoint) -> Void)?
    private(set) var dragging = false

    private let board = Board()
    private var scale: CGFloat = 0
    private var grab = CGPoint.zero
    private var leaving: (start: TimeInterval, cloud: Bool)?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        // A level of its own under the cat's: entering full screen can shuffle panels that share one.
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        animationBehavior = .none
        contentView = board
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // Over a full screen window the space under the hidden menu bar counts too; AppKit would push the panel below it.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func show(at placement: Placement, alpha: CGFloat) {
        leaving = nil
        let area = ShelfSpec.area, scale = placement.scale
        let box = CGRect(x: placement.origin.x + area.minX * scale, y: placement.origin.y + placement.topPadding + area.minY * scale,
                         width: area.width * scale, height: area.height * scale)
        let frame = flipToTopLeft(box, primaryHeight: primaryScreenHeight)
        if scale != self.scale { board.needsDisplay = true }
        self.scale = scale
        if self.frame != frame { setFrame(frame, display: false) }
        if alphaValue != alpha { alphaValue = alpha }
        if !isVisible { orderFrontRegardless() }
    }

    // Goes as the cat on it goes: in the same cloud, or at once.
    // True while it is on its way out.
    func leave(now: TimeInterval, style: PoofStyle) -> Bool {
        dragging = false
        ignoresMouseEvents = true
        guard style != .none else {
            orderOut(nil)
            return false
        }
        leaving = (now, style == .cloud)
        return true
    }

    func advance(to now: TimeInterval) -> Bool {
        guard let leaving else { return false }
        let progress = CGFloat((now - leaving.start) / poofDuration)
        if progress >= 1 {
            self.leaving = nil
            orderOut(nil)
            return false
        }
        alphaValue = leaving.cloud ? poofCatAlpha(appearing: false, progress: max(0, progress)) : 1 - max(0, progress)
        return true
    }

    // The panel lets the mouse through everywhere but the perch itself. The cursor is in cat units.
    func updateHit(_ cursor: CGPoint) {
        // The button came up where the panel never heard it, as when a drag left for another Space.
        if dragging && NSEvent.pressedMouseButtons & 1 == 0 { dragging = false }
        let take = leaving == nil && (dragging || spec.map { ShelfRenderer.hits($0, cursor) } == true)
        if ignoresMouseEvents == take { ignoresMouseEvents = !take }
    }

    private static var mouse: CGPoint {
        CGPoint(x: NSEvent.mouseLocation.x, y: primaryScreenHeight - NSEvent.mouseLocation.y)
    }

    private var corner: CGPoint {
        let box = flipToTopLeft(frame, primaryHeight: primaryScreenHeight), area = ShelfSpec.area
        return CGPoint(x: box.minX + (CGFloat(CatGeometry.cornerX) - area.minX) * scale,
                       y: box.minY + (CGFloat(CatGeometry.cornerY) - area.minY) * scale)
    }

    fileprivate func take() {
        let mouse = Self.mouse, corner = corner
        grab = CGPoint(x: corner.x - mouse.x, y: corner.y - mouse.y)
        dragging = true
    }

    fileprivate func pull() {
        guard dragging else { return }
        let mouse = Self.mouse
        onDrag?(CGPoint(x: mouse.x + grab.x, y: mouse.y + grab.y))
    }

    fileprivate func letGo() { dragging = false }

    private final class Board: NSView {
        override var isFlipped: Bool { true }

        override func draw(_ dirtyRect: NSRect) {
            guard let window = window as? ShelfWindow, let spec = window.spec, let g = NSGraphicsContext.current?.cgContext else { return }
            g.clear(bounds)
            g.scaleBy(x: window.scale, y: window.scale)
            g.translateBy(x: -ShelfSpec.area.minX, y: -ShelfSpec.area.minY)
            ShelfRenderer.draw(in: g, spec)
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { (window as? ShelfWindow)?.take() }
        override func mouseDragged(with event: NSEvent) { (window as? ShelfWindow)?.pull() }
        override func mouseUp(with event: NSEvent) { (window as? ShelfWindow)?.letGo() }
    }
}
