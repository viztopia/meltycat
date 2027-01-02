import AppKit

// The falling flakes, in a click-through panel of their own above the cat. Each flake's whole fall is handed to Core
// Animation once, so a snowing night costs the app nothing per frame and the cat is redrawn no more often than before.
final class SnowWindow: NSPanel {
    // Around the cat's box, in cat units.
    static let left = Snowfall.left - 10, right = Snowfall.right + 10, bottom: CGFloat = 124
    // How far above the ledge the flakes start, less where the screen ends sooner.
    static let height: CGFloat = 170

    private var sky = SnowSky()
    private var placement: Placement?
    private var idle: [CALayer] = []
    private var inAir = 0
    private var waitsSince: TimeInterval?
    private let host = NSView()

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        animationBehavior = .none
        let layer = CALayer()
        layer.masksToBounds = true
        host.layer = layer
        host.wantsLayer = true
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // A soft white dot with a faint blue rim, so it shows over a white desktop too.
    private static let dot: CGImage = {
        let size = 24
        let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(srgbRed: 0.5, green: 0.6, blue: 0.72, alpha: 0.4))
        c.fillEllipse(in: CGRect(x: 1, y: 1, width: 22, height: 22))
        c.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96))
        c.fillEllipse(in: CGRect(x: 3.5, y: 3.5, width: 17, height: 17))
        return c.makeImage()!
    }()

    // `screenTop` is the top of the screen's usable area in top-left coordinates. Returns the flakes that just came down.
    func update(now: TimeInterval, perSecond: CGFloat, fall: Snowfall, placement: Placement, screenTop: CGFloat, raise: Bool,
                inFront: CGFloat = Flake.inFront,
                surface: (CGFloat) -> (y: CGFloat, ground: Flake.Ground)) -> [Flake] {
        let scale = placement.scale
        let origin = CGPoint(x: placement.origin.x, y: placement.origin.y + placement.topPadding)
        if placement.scale != self.placement?.scale { clear() }
        self.placement = placement
        let top = max(CGFloat(CatGeometry.cornerY) - Self.height, (screenTop - origin.y) / scale)
        goOn(now: now)
        let born = sky.advance(now: now, perSecond: perSecond, top: top, fall: fall, inFront: inFront, surface: surface)
        let landed = sky.landed(now: now)
        guard inAir > 0 || !born.isEmpty else {
            if isVisible { orderOut(nil) }
            return landed
        }
        let area = CGRect(x: origin.x + Self.left * scale, y: origin.y + top * scale,
                          width: (Self.right - Self.left) * scale, height: (Self.bottom - top) * scale)
        let frame = flipToTopLeft(area, primaryHeight: primaryScreenHeight)
        if self.frame != frame { setFrame(frame, display: false) }
        for flake in born { drop(flake, scale: scale) }
        if raise || !isVisible { orderFrontRegardless() }
        return landed
    }

    // The cat is off somewhere: the snow stands still, out of sight, and goes on falling where the cat comes back.
    func wait(now: TimeInterval) {
        guard waitsSince == nil, isVisible, let layer = host.layer else { return }
        waitsSince = now
        layer.timeOffset = layer.convertTime(CACurrentMediaTime(), from: nil)
        layer.speed = 0
        orderOut(nil)
    }

    private func goOn(now: TimeInterval) {
        guard let since = waitsSince, let layer = host.layer else { return }
        waitsSince = nil
        sky.shift(by: now - since)
        let stood = layer.timeOffset
        layer.speed = 1
        layer.timeOffset = 0
        layer.beginTime = 0
        layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - stood
    }

    func clear() {
        waitsSince = nil
        host.layer?.speed = 1
        host.layer?.timeOffset = 0
        host.layer?.beginTime = 0
        host.layer?.sublayers?.forEach { $0.removeAllAnimations(); $0.removeFromSuperlayer() }
        idle = []
        inAir = 0
        sky.clear()
        if isVisible { orderOut(nil) }
    }

    private func drop(_ flake: Flake, scale: CGFloat) {
        let layer = idle.popLast() ?? CALayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let size = 2 * flake.radius * scale * 24 / 17
        layer.contents = Self.dot
        layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        layer.opacity = 0
        if layer.superlayer == nil { host.layer?.addSublayer(layer) }
        CATransaction.commit()

        let steps = 14
        let path = CAKeyframeAnimation(keyPath: "position")
        path.values = (0...steps).map { i -> NSValue in
            let p = flake.position(flake.life * CGFloat(i) / CGFloat(steps))
            return NSValue(point: NSPoint(x: (p.x - Self.left) * scale, y: (Self.bottom - p.y) * scale))
        }
        path.calculationMode = .cubic
        path.duration = TimeInterval(flake.life)
        path.fillMode = .forwards
        // Down, it stays a moment while what it lies on takes it in; with nothing under it it is gone before that.
        let rest: CGFloat = flake.ground == .nothing ? 0 : 0.6, whole = flake.life + rest
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, 0.09, NSNumber(value: Double(1 - 0.35 / whole)), 1]
        let fall = CAAnimationGroup()
        fall.animations = [path, fade]
        fall.duration = TimeInterval(whole)
        inAir += 1
        let landed = Landing { [weak self, weak layer] in
            guard let self, let layer, layer.superlayer != nil else { return }
            inAir -= 1
            idle.append(layer)
        }
        fall.delegate = landed
        layer.add(fall, forKey: "fall")
    }

    private final class Landing: NSObject, CAAnimationDelegate {
        let done: () -> Void
        init(_ done: @escaping () -> Void) { self.done = done }
        func animationDidStop(_ anim: CAAnimation, finished flag: Bool) { done() }
    }
}
