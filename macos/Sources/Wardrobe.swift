import AppKit

// What the app's windows are made of. Sizes, colours and signs are those of the Windows build (skin_window_art.h).
enum Paint {
    static func pair(_ light: UInt32, _ dark: UInt32, _ lightAlpha: CGFloat = 1, _ darkAlpha: CGFloat = 1) -> NSColor {
        let color = { (rgb: UInt32, alpha: CGFloat) in
            NSColor(srgbRed: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255, blue: CGFloat(rgb & 255) / 255,
                    alpha: alpha)
        }
        return NSColor(name: nil) { look in
            look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? color(dark, darkAlpha) : color(light, lightAlpha)
        }
    }

    static let paper = pair(0xFFFDFA, 0x211F2C), ink = pair(0x252238, 0xF5F1FC), muted = pair(0x696478, 0xBCB6CC)
    static let lilac = pair(0xEFEDF7, 0x353146), line = pair(0xE6E1EB, 0x484358), link = pair(0x68578C, 0xC9B6FF)
    static let yellow = pair(0xFFD45E, 0xFFD45E), yellowLit = pair(0xFFDF83, 0xFFDF83), yellowDown = pair(0xEDB72D, 0xEDB72D)
    static let onYellow = pair(0x252238, 0x252238), chosen = pair(0x252238, 0x69538E)
    static let card = pair(0xFFFFFF, 0x292637), button = pair(0xFFFFFF, 0x312D40), buttonLit = pair(0xF7F5FF, 0x44395E)
    static let buttonEdge = pair(0xDAD6E2, 0x595269), veil = pair(0xFFFFFF, 0x69538E, 0.5, 0.125)
    static let drop = pair(0xFAF9FF, 0x292637), dropEdge = pair(0xC7BFDB, 0x655B80), dropSign = pair(0x86799F, 0xB39CD9)
    static let dropLit = pair(0xEEE8FF, 0x40345D), dropLitEdge = pair(0x8164C7, 0xB799FF), dropLitSign = pair(0x6747B1, 0xD8C3FF)
    static let dropLitText = pair(0x563997, 0xE4D6FF)
    static let danger = pair(0xA74350, 0xFF9DA8), dangerLit = pair(0xFFEFF1, 0x503342), error = pair(0xB13141, 0xFF9DA8)
    static let arrow = pair(0xFFFFFF, 0x282438, 0.79, 0.79), arrowLit = pair(0xFFFFFF, 0x494260)
    static let skyTop = pair(0xE3DFFD, 0x343354), skyBottom = pair(0xFFE6D2, 0x714E69), mist = pair(0xFFFFFF, 0x544B78, 0.53, 0.25)
    // The Encounters pictures keep a light sky in the dark too: the crab is lost on a dark one.
    static let tileTop = pair(0xE3DFFD, 0xC4BDE4), tileBottom = pair(0xFFE6D2, 0xE6CBC0)
    static let star = pair(0xFFFFFF, 0xFFFFFF), warmStar = pair(0xFFC467, 0xFFC467), moon = pair(0xFFCD62, 0xFFCD62)
    static let page = pair(0xFCFBFF, 0x322E45), pageEdge = pair(0xD1CBE3, 0x68607D), pageLine = pair(0xE9E5F1, 0x50485E)
    static let pageShade = pair(0x392F67, 0x000000, 0.07, 0.12), paw = pair(0xEFEDF7, 0x454060)
}

func roundedPath(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    let r = min(radius, rect.width / 2, rect.height / 2)
    return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
}

private func dot(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
    g.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}

private func starPath(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat) -> CGPath {
    let a = size * 0.23, path = CGMutablePath()
    path.addLines(between: [CGPoint(x: x, y: y - size), CGPoint(x: x + a, y: y - a), CGPoint(x: x + size * 0.82, y: y),
                            CGPoint(x: x + a, y: y + a), CGPoint(x: x, y: y + size), CGPoint(x: x - a, y: y + a),
                            CGPoint(x: x - size * 0.82, y: y), CGPoint(x: x - a, y: y - a)])
    path.closeSubpath()
    return path
}

// Signs on a 20-unit grid, drawn with one round pen.
enum Sign {
    case cat, shelf, folder, clipboard, sparkles, back, forward, down, external, trash, drop, play

    func draw(in g: CGContext, _ color: NSColor, at center: CGPoint, scale: CGFloat = 1) {
        g.saveGState()
        g.translateBy(x: center.x - 10 * scale, y: center.y - 10 * scale)
        g.scaleBy(x: scale, y: scale)
        g.setStrokeColor(color.cgColor)
        g.setFillColor(color.cgColor)
        g.setLineWidth(1.65)
        g.setLineCap(.round)
        g.setLineJoin(.round)
        let line = { (points: [(CGFloat, CGFloat)]) in
            g.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
            g.strokePath()
        }
        switch self {
        case .cat:
            let face = CGMutablePath()
            face.move(to: CGPoint(x: 3, y: 10))
            face.addCurve(to: CGPoint(x: 4, y: 3), control1: CGPoint(x: 2, y: 7), control2: CGPoint(x: 3, y: 3))
            face.addLine(to: CGPoint(x: 8, y: 6))
            face.addLine(to: CGPoint(x: 12, y: 6))
            face.addLine(to: CGPoint(x: 16, y: 3))
            face.addCurve(to: CGPoint(x: 17, y: 10), control1: CGPoint(x: 17, y: 3), control2: CGPoint(x: 18, y: 7))
            face.addCurve(to: CGPoint(x: 3, y: 10), control1: CGPoint(x: 20, y: 20), control2: CGPoint(x: 0, y: 20))
            g.addPath(face)
            g.strokePath()
            dot(g, 7, 11, 1)
            dot(g, 13, 11, 1)
        case .shelf:
            g.stroke(CGRect(x: 2, y: 13, width: 16, height: 3))
            line([(4, 12), (5, 5)])
            line([(16, 12), (15, 5)])
            dot(g, 5, 4, 2)
            dot(g, 15, 4, 2)
        case .folder:
            line([(2, 15), (2, 4), (8, 4), (10, 6), (17, 6), (17, 9)])
            line([(2, 16), (5, 9), (19, 9), (16, 16), (2, 16)])
        case .clipboard:
            line([(6, 5), (4, 5), (4, 18), (16, 18), (16, 5), (14, 5)])
            g.stroke(CGRect(x: 7, y: 3, width: 6, height: 4))
            line([(7, 11), (13, 11)])
            line([(7, 14), (11, 14)])
        case .sparkles:
            line([(8, 5), (10, 10), (15, 12), (10, 14), (8, 19), (6, 14), (1, 12), (6, 10), (8, 5)])
            g.addPath(starPath(15, 4.5, 4.5))
            g.fillPath()
        case .back: line([(12, 5), (7, 10), (12, 15)])
        case .forward: line([(8, 5), (13, 10), (8, 15)])
        case .down: line([(6, 8), (10, 12), (14, 8)])
        case .external:
            line([(5, 15), (15, 5)])
            line([(6, 5), (15, 5), (15, 14)])
        case .trash:
            line([(3, 5), (17, 5)])
            line([(8, 2), (12, 2)])
            line([(5, 8), (6, 17), (14, 17), (15, 8)])
        case .drop:
            line([(10, 2), (10, 12)])
            line([(6, 8), (10, 12), (14, 8)])
            line([(2, 12), (2, 17), (18, 17), (18, 12)])
        case .play: line([(6, 4), (15.5, 10), (6, 16), (6, 4)])
        }
        g.restoreGState()
    }
}

// A dusk with stars, a moon and two banks of cloud, 480 x 222 units stretched over the given box.
enum Sky {
    static func draw(in g: CGContext, _ box: CGRect, radius: CGFloat, plain: Bool = false) {
        g.saveGState()
        g.addPath(roundedPath(box, radius))
        g.clip()
        let dusk = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                              colors: (plain ? [Paint.tileTop.cgColor, Paint.tileBottom.cgColor] : [Paint.skyTop.cgColor, Paint.skyBottom.cgColor]) as CFArray, locations: [0, 1])
        dusk.map { g.drawLinearGradient($0, start: CGPoint(x: 0, y: box.minY), end: CGPoint(x: 0, y: box.maxY), options: []) }
        if !plain {
            g.translateBy(x: box.minX, y: box.minY)
            g.scaleBy(x: box.width / 480, y: box.height / 222)
            let moon = CGMutablePath()
            moon.move(to: CGPoint(x: 386, y: 32))
            moon.addCurve(to: CGPoint(x: 386, y: 68), control1: CGPoint(x: 362, y: 32), control2: CGPoint(x: 361, y: 68))
            moon.addCurve(to: CGPoint(x: 403, y: 55), control1: CGPoint(x: 395, y: 68), control2: CGPoint(x: 401, y: 62))
            moon.addCurve(to: CGPoint(x: 386, y: 32), control1: CGPoint(x: 386, y: 60), control2: CGPoint(x: 377, y: 42))
            g.setFillColor(Paint.moon.cgColor)
            g.addPath(moon)
            g.fillPath()
            g.setFillColor(Paint.star.cgColor)
            for (x, y, size) in [(91, 47, 9), (109, 36, 4), (355, 98, 6), (418, 75, 4)] as [(CGFloat, CGFloat, CGFloat)] {
                g.addPath(starPath(x, y, size))
            }
            g.fillPath()
            // Clear of everything a perch may draw, from its cups to the ends of its board.
            for (x, y) in [(42, 52), (102, 76), (348, 20), (391, 127), (445, 38)] as [(CGFloat, CGFloat)] { dot(g, x, y, 1.8) }
            g.setFillColor(Paint.warmStar.cgColor)
            g.addPath(starPath(63, 149, 5))
            g.fillPath()
            let clouds = CGMutablePath()
            for (x, y) in [(-8, 173), (41, 196), (80, 212), (402, 217), (448, 189), (490, 167)] as [(CGFloat, CGFloat)] {
                clouds.addEllipse(in: CGRect(x: x - 38, y: y - 34, width: 76, height: 85))
            }
            g.setFillColor(Paint.mist.cgColor)
            g.addPath(clouds)
            g.fillPath(using: .winding)
        }
        g.restoreGState()
    }
}

// The cat on the corner of a small window, or on a perch, against the sky.
final class SkinScene: NSView {
    static let box = CGRect(x: 0, y: 0, width: 432, height: 208)

    var spec: SkinSpec? { didSet { needsDisplay = true } }
    // Given, the cat lies on this instead of a window.
    var shelf: ShelfSpec? { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    static func pose(_ spec: SkinSpec) -> Pose {
        var pose = Pose(cursor: CGPoint(x: 54, y: 47))
        pose.swing = 0.12
        pose.tailMotion = spec.isLonghair ? 0.26 : 0.65
        return pose
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let spec, let g = NSGraphicsContext.current?.cgContext else { return }
        Sky.draw(in: g, Self.box, radius: 16)
        g.addPath(roundedPath(Self.box, 16))
        g.clip()
        let corner = CGPoint(x: CatGeometry.cornerX, y: CatGeometry.cornerY)
        if let shelf {
            // As large as its hangers above and the longest tail below allow.
            let scale = (Self.box.height - 6) / (CGFloat(CatGeometry.height) - ShelfSpec.area.minY)
            g.translateBy(x: Self.box.midX - 60 * scale, y: 3 - ShelfSpec.area.minY * scale)
            g.scaleBy(x: scale, y: scale)
            ShelfRenderer.draw(in: g, shelf)
        } else {
            let window = CGRect(x: 66, y: 88, width: 220, height: 148)
            g.setFillColor(Paint.pageShade.cgColor)
            g.addPath(roundedPath(CGRect(x: 64, y: 92, width: 224, height: 148), 14))
            g.fillPath()
            g.setFillColor(Paint.page.cgColor)
            g.setStrokeColor(Paint.pageEdge.cgColor)
            g.addPath(roundedPath(window, 12))
            g.drawPath(using: .fillStroke)
            g.setFillColor(Paint.pageLine.cgColor)
            g.fill(CGRect(x: window.minX + 0.5, y: window.minY + 26.5, width: window.width - 1, height: 1))
            for (x, color) in zip([82, 94, 106] as [CGFloat], [0xFFA99A, 0xFFCF6A, 0x9AD5BF] as [UInt32]) {
                g.setFillColor(Paint.pair(color, color).cgColor)
                dot(g, x, 102, 3.5)
            }
            g.setFillColor(Paint.paw.cgColor)
            for toe in [CGRect(x: 149, y: 150, width: 6, height: 9), CGRect(x: 157, y: 143, width: 7, height: 10),
                        CGRect(x: 167, y: 143, width: 7, height: 10), CGRect(x: 176, y: 150, width: 6, height: 9)] {
                g.fillEllipse(in: toe)
            }
            let pad = CGMutablePath()
            pad.move(to: CGPoint(x: 154, y: 167))
            pad.addCurve(to: CGPoint(x: 165, y: 156), control1: CGPoint(x: 154, y: 163), control2: CGPoint(x: 161, y: 156))
            pad.addCurve(to: CGPoint(x: 177, y: 167), control1: CGPoint(x: 170, y: 156), control2: CGPoint(x: 177, y: 163))
            pad.addCurve(to: CGPoint(x: 165, y: 171), control1: CGPoint(x: 177, y: 175), control2: CGPoint(x: 170, y: 171))
            pad.addCurve(to: CGPoint(x: 154, y: 167), control1: CGPoint(x: 161, y: 171), control2: CGPoint(x: 154, y: 175))
            g.addPath(pad)
            g.fillPath()
            g.translateBy(x: window.maxX - corner.x, y: window.minY - corner.y)
        }
        CatRenderer.draw(in: g, pose: Self.pose(spec), spec: spec, headroom: CGFloat(CatGeometry.topPadding))
    }
}

func label(_ text: String, _ size: CGFloat, _ color: NSColor, semibold: Bool = false, centered: Bool = false) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = centered ? .center : .natural
    return NSAttributedString(string: text, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: semibold ? .semibold : .regular), .foregroundColor: color,
        .paragraphStyle: paragraph,
    ])
}

extension NSAttributedString {
    func size(within width: CGFloat) -> NSSize {
        let box = boundingRect(with: NSSize(width: width, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading])
        return NSSize(width: ceil(box.width), height: ceil(box.height))
    }
}

// A button with the look of the window: a sign and a word on a pill.
final class PillButton: NSButton {
    enum Look { case tab, arrow, name, primary, plain, danger, link }

    private let look: Look
    private let sign: Sign
    private let textSize: CGFloat
    var chosen = false {
        didSet {
            needsDisplay = true
            setAccessibilityValue(chosen ? 1 : 0)
        }
    }
    private var hot = false { didSet { needsDisplay = true } }

    init(_ look: Look, _ sign: Sign, size: CGFloat? = nil, _ target: AnyObject?, _ action: Selector) {
        self.look = look
        self.sign = sign
        textSize = size ?? (look == .name ? 16 : look == .link || look == .danger ? 12 : 13)
        super.init(frame: .zero)
        title = ""
        isBordered = false
        self.target = target
        self.action = action
        if look == .tab { setAccessibilityRole(.radioButton) }
        if look == .link { setAccessibilityRole(.link) }
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override var title: String { didSet { needsDisplay = true } }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hot = true }
    override func mouseExited(with event: NSEvent) { hot = false }
    override func resetCursorRects() { if isEnabled { addCursorRect(bounds, cursor: .pointingHand) } }

    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2).fill() }

    private var color: NSColor {
        switch look {
        case .primary: Paint.onYellow
        case .tab: chosen ? .white : hot ? Paint.ink : Paint.muted
        case .danger: Paint.danger
        case .link: hot ? Paint.ink : Paint.link
        case .arrow, .name, .plain: Paint.ink
        }
    }

    // The word keeps its size as long as the sign can make room for it, then shrinks a little.
    private func fitted() -> (text: NSAttributedString, width: CGFloat, sign: Bool) {
        let bold = look == .primary || look == .name || look == .tab && chosen
        var size = textSize, shows = true
        while true {
            let text = label(title, size, color, semibold: bold), width = ceil(text.size().width)
            if look == .name || width <= bounds.width - 44 { return (text, min(width, bounds.width - 44), shows) }
            shows = false
            if width <= bounds.width - 18 || size <= 11 { return (text, min(width, bounds.width - 18), false) }
            size -= 1
        }
    }

    // How wide the button likes to be round its word and sign.
    var fittingWidth: CGFloat { ceil(label(title, textSize, color).size().width) + 46 }

    override func draw(_ dirtyRect: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        g.setAlpha(isEnabled ? 1 : 0.45)
        let down = isHighlighted, box = bounds
        let pill = { (color: NSColor, rect: CGRect) in
            g.setFillColor(color.cgColor)
            g.addPath(roundedPath(rect, rect.height / 2))
            g.fillPath()
        }
        switch look {
        case .arrow:
            pill(down ? Paint.lilac : hot ? Paint.arrowLit : Paint.arrow, box.insetBy(dx: 2, dy: 2))
            return sign.draw(in: g, color, at: CGPoint(x: box.midX, y: box.midY))
        case .tab: if chosen { pill(Paint.chosen, box) } else if hot { pill(Paint.veil, box.insetBy(dx: 1, dy: 1)) }
        case .primary: pill(down ? Paint.yellowDown : hot ? Paint.yellowLit : Paint.yellow, box)
        case .plain:
            let edge = box.insetBy(dx: 0.5, dy: 0.5)
            pill(down ? Paint.lilac : hot && isEnabled ? Paint.buttonLit : Paint.button, edge)
            g.setStrokeColor(Paint.buttonEdge.cgColor)
            g.addPath(roundedPath(edge, edge.height / 2))
            g.strokePath()
        case .name: if hot { pill(Paint.lilac, box) }
        case .danger: if hot { pill(Paint.dangerLit, box) }
        case .link: break
        }
        let (text, width, shows) = fitted()
        let trailing = look == .name || look == .link, padding: CGFloat = shows ? 26 : 0
        let start = (box.width - width - padding) / 2, middle = box.midY + (down ? 1 : 0), height = ceil(text.size().height)
        text.draw(with: CGRect(x: trailing ? start : start + padding, y: middle - height / 2, width: width + 1, height: height),
                  options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        if shows { sign.draw(in: g, color, at: CGPoint(x: trailing ? start + width + 16 : start + 10, y: middle)) }
    }
}

// Two tabs on one track.
final class TabTrack: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        g.setFillColor(Paint.lilac.cgColor)
        g.addPath(roundedPath(bounds, bounds.height / 2))
        g.fillPath()
    }
}

// Where to drop a file, lit while a drag is over the window. The whole window takes the drop; this only shows where it
// goes, and for a while says what came of it.
final class DropStrip: NSView {
    var hint = "" { didSet { changed() } }
    var lit = false { didSet { needsDisplay = true } }
    private var said: (text: String, error: Bool)?
    private var clear: Timer?

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) { nil }

    var message: String { said?.text ?? "" }

    func say(_ text: String, error: Bool = false) {
        clear?.invalidate()
        said = text.isEmpty ? nil : (text, error)
        changed()
        guard said != nil else { return }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        clear = Timer.scheduledTimer(withTimeInterval: error ? 12 : 7, repeats: false) { [weak self] _ in self?.say("") }
    }

    private func changed() {
        setAccessibilityValue(said?.text ?? hint)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        let width: CGFloat = lit ? 2 : 1, box = roundedPath(bounds.insetBy(dx: 1, dy: 1), 12)
        g.setFillColor((lit ? Paint.dropLit : Paint.drop).cgColor)
        g.addPath(box)
        g.fillPath()
        g.setStrokeColor((lit ? Paint.dropLitEdge : Paint.dropEdge).cgColor)
        g.setLineWidth(width)
        g.setLineDash(phase: 0, lengths: [3 * width, 3 * width])
        g.addPath(box)
        g.strokePath()
        g.setLineDash(phase: 0, lengths: [])
        let hints = said == nil || lit
        if hints { Sign.drop.draw(in: g, lit ? Paint.dropLitSign : Paint.dropSign, at: CGPoint(x: 22, y: bounds.midY)) }
        let left: CGFloat = hints ? 36 : 8, space = bounds.width - left - (hints ? 26 : 8)
        let color = lit ? Paint.dropLitText : hints ? Paint.muted : said?.error == true ? Paint.error : Paint.ink
        var text = label(hints ? hint : said!.text, 12, color, centered: true), size = text.size(within: space)
        if size.height > bounds.height - 4 {
            text = label(text.string, 11, color, centered: true)
            size = text.size(within: space)
        }
        let height = min(size.height, bounds.height - 4)
        text.draw(with: CGRect(x: left, y: (bounds.height - height) / 2, width: space, height: height),
                  options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine])
    }
}
