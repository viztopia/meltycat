import CoreGraphics

// All rects here use a top-left origin with y down, like CGWindowList and the Windows build.
struct Placement: Equatable {
    var origin: CGPoint
    var scale: CGFloat
    var tailDirection: CGFloat
    var topPadding: CGFloat

    var size: CGSize {
        CGSize(width: CGFloat(CatGeometry.width) * scale, height: CGFloat(CatGeometry.height) * scale + topPadding)
    }

    func localCursor(_ cursor: CGPoint) -> CGPoint {
        CGPoint(x: (cursor.x - origin.x) / scale, y: (cursor.y - origin.y - topPadding) / scale)
    }
}

func covers(_ outer: CGRect, _ inner: CGRect) -> Bool {
    outer.minX <= inner.minX + 1 && outer.minY <= inner.minY + 1
        && outer.maxX >= inner.maxX - 1 && outer.maxY >= inner.maxY - 1
}

// The app's windows, front to back. Field editors and menus such as Chrome's extensions menu are separate
// layer-0 windows lying inside a larger window of the same app; the cat belongs on that one. So are the thin strips as
// wide as the window that Chrome in full screen keeps just above the screen.
func perchWindowIndex(_ frames: [CGRect]) -> Int? {
    let strip: CGFloat = 60
    func belongs(_ part: CGRect, to whole: CGRect) -> Bool {
        guard whole.width * whole.height > part.width * part.height else { return false }
        if covers(whole, part) { return true }
        return part.height < strip && abs(part.minX - whole.minX) <= 1 && abs(part.maxX - whole.maxX) <= 1
            && part.minY < whole.minY && part.minY >= whole.minY - strip
    }
    return frames.indices.first { i in !frames.contains { belongs(frames[i], to: $0) } }
}

struct FrontWindow: Equatable {
    var pid: pid_t
    var id: CGWindowID
    var frame: CGRect
}

// Every app's windows, front to back. The cat moves to the front app's window once that app has raised it above every
// other app's. Clicking the desktop, or dragging a file from it to the Trash, brings Finder forward without raising
// its windows: one of them may show elsewhere on the screen, but the reader is still where they were. Then the cat
// stays on the window it was on if that one's corner still shows, or else takes the top window.
func perchWindow(in windows: [FrontWindow], app pid: pid_t, previous: CGWindowID?) -> FrontWindow? {
    func front(of pid: pid_t) -> FrontWindow? {
        let own = windows.filter { $0.pid == pid }
        return perchWindowIndex(own.map(\.frame)).map { own[$0] }
    }
    func shows(_ window: FrontWindow) -> Bool {
        let corner = CGPoint(x: window.frame.maxX - 2, y: window.frame.minY + 2)
        return !windows.prefix { $0.id != window.id }.contains { $0.pid != window.pid && $0.frame.contains(corner) }
    }
    func raised(_ window: FrontWindow) -> Bool {
        !windows.prefix { $0.id != window.id }.contains { $0.pid != window.pid }
    }
    if let chosen = front(of: pid), raised(chosen) { return chosen }
    if let kept = windows.first(where: { $0.id == previous }), shows(kept) { return kept }
    return windows.first.flatMap { front(of: $0.pid) }
}

// An ordinary window on screen, from the window server's description; titles are never read, so no screen recording
// prompt. Minimised windows and those on other Spaces carry no on-screen flag.
func listedWindow(_ info: [String: Any]) -> FrontWindow? {
    guard info[kCGWindowIsOnscreen as String] as? Bool == true,
          let owner = info[kCGWindowOwnerPID as String] as? pid_t,
          info[kCGWindowLayer as String] as? Int == 0,
          (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
          let id = info[kCGWindowNumber as String] as? CGWindowID,
          let bounds = info[kCGWindowBounds as String],
          let frame = CGRect(dictionaryRepresentation: bounds as! CFDictionary), !frame.isEmpty else { return nil }
    return FrontWindow(pid: owner, id: id, frame: frame)
}

// CGWindowListCreateDescriptionFromArray takes window ids as the array's raw values, not as numbers.
func windowIDArray(_ ids: [CGWindowID]) -> CFArray {
    var values = ids.map { UnsafeRawPointer(bitPattern: UInt($0)) }
    return CFArrayCreate(nil, &values, values.count, nil)
}

// Listing every window on screen each frame kept the window server busy in proportion to how many were open. The
// cat follows the one window it sits on, which is cheap to ask for: every frame while the mouse is held, as when the
// window is dragged, or while the window moves on its own, as when a click on the wallpaper slides every window aside,
// and otherwise 15 times a second. It lists them all only a few times a second (for windows that
// come to cover it), when another app comes forward, or when the followed window has gone. Nil: no need to look.
struct WindowLookup {
    enum Query: Equatable {
        case all
        case one(CGWindowID)
    }

    static let fullInterval = 0.25
    static let followInterval = 1.0 / 15
    static let settleInterval = 0.5
    private var app: pid_t?
    private var seen: FrontWindow?
    private var lastMoved = -Double.infinity
    private var lastFull = -Double.infinity
    private var lastLook = -Double.infinity

    mutating func next(now: Double, app pid: pid_t, tracked: FrontWindow?, holding: Bool) -> Query? {
        if let tracked, let seen, tracked.id == seen.id, tracked.frame != seen.frame { lastMoved = now }
        seen = tracked
        guard let tracked, pid == app, now - lastFull < Self.fullInterval else {
            app = pid
            lastFull = now
            lastLook = now
            return .all
        }
        guard holding || moving(now: now) || now - lastLook >= Self.followInterval else { return nil }
        lastLook = now
        return .one(tracked.id)
    }

    func moving(now: Double) -> Bool { now - lastMoved < Self.settleInterval }

    mutating func lost() { lastFull = -.infinity }
}

// A window sliding on its own, as when a click on the wallpaper moves every window aside, covers a hundred points a
// frame. The answer about it is a frame old by the time the cat is placed, and moving the cat's window takes another,
// so the cat would trail far behind. It is placed instead where the window's corner will be when the frame shows,
// from how fast that corner moved between the last answers. Only a steady slide is led: a window that jumps once,
// turns back or has held still a moment is taken as it is, and no lead is longer than a few frames. Near the end of
// a slide the window server answers late or repeats itself; the lead holds through that rather than drop, it fades as
// the window slows, so the cat settles onto the corner, and the cat never steps back against the slide.
struct WindowMotion {
    static let maxGap = 0.1
    static let maxLead = 2.0 / 60
    static let flingSpeed: CGFloat = 30 * 60
    static let fullLeadSpeed: CGFloat = 30 * 60
    // Each corner the window has shown, when it was first seen there and when last.
    private struct Answer {
        var corner: CGPoint
        var time: Double
        var seen: Double
    }
    private var id: CGWindowID?
    private var answers: [Answer] = []
    // Where the cat was last led to, which way the window was heading, and when.
    private var led: (corner: CGPoint, step: CGPoint, time: Double)?

    mutating func add(_ window: FrontWindow?, at time: Double) {
        guard let window else {
            id = nil
            answers = []
            return
        }
        let corner = CGPoint(x: window.frame.maxX, y: window.frame.minY)
        if window.id != id {
            id = window.id
            answers = [Answer(corner: corner, time: time, seen: time)]
            led = nil
            return
        }
        // The same corner again is either a window at rest or an answer from before the window server moved it.
        if corner == answers.last?.corner {
            answers[answers.count - 1].seen = time
        } else {
            answers = Array((answers + [Answer(corner: corner, time: time, seen: time)]).suffix(3))
        }
    }

    mutating func frame(of window: FrontWindow, at time: Double) -> CGRect {
        guard window.id == id, answers.count == 3,
              answers[2].corner == CGPoint(x: window.frame.maxX, y: window.frame.minY) else {
            led = nil
            return window.frame
        }
        let (a, b, c) = (answers[0], answers[1], answers[2])
        let before = CGPoint(x: b.corner.x - a.corner.x, y: b.corner.y - a.corner.y)
        let step = CGPoint(x: c.corner.x - b.corner.x, y: c.corner.y - b.corner.y)
        let elapsed = c.time - b.time
        guard before.x * step.x + before.y * step.y > 0, elapsed > 0, elapsed < Self.maxGap, b.time - a.time < Self.maxGap,
              time >= c.time, time - c.time < Self.maxGap else {
            led = nil
            return window.frame
        }
        let speed = hypot(step.x, step.y) / elapsed
        let lead = min(time - c.time, Self.maxLead) / elapsed * min(1, speed / Self.fullLeadSpeed)
        var corner = CGPoint(x: c.corner.x + step.x * lead, y: c.corner.y + step.y * lead)
        if let led, time - led.time < Self.maxGap, led.step.x * step.x + led.step.y * step.y > 0,
           (corner.x - led.corner.x) * step.x + (corner.y - led.corner.y) * step.y < 0 {
            corner = led.corner
        }
        led = (corner, step, time)
        return window.frame.offsetBy(dx: corner.x - window.frame.maxX, dy: corner.y - window.frame.minY)
    }

    // Thirty points a frame or more, twice running. A step counts from the last answer still showing the corner it
    // left, so a window that sat still is timed from the moment it set off.
    func flung(at time: Double) -> Bool {
        guard answers.count == 3, time - answers[2].time < Self.maxGap else { return false }
        func fast(_ a: Answer, _ b: Answer) -> Bool {
            let elapsed = b.time - a.seen
            return elapsed > 0 && hypot(b.corner.x - a.corner.x, b.corner.y - a.corner.y) >= Self.flingSpeed * elapsed
        }
        return fast(answers[0], answers[1]) && fast(answers[1], answers[2])
    }
}

// A flung window is gone from under the cat before the cat can tell where it is heading, so the cat hops off rather
// than trail it. Only a fling that starts under the cat does this: a window flung back in while the cat is away is
// ridden once the cat is on it, and a window dragged by hand keeps its cat however fast it goes.
struct Dismount {
    enum Step { case stay, hop, away }

    private var off: CGWindowID?
    private var wasFlung = false

    mutating func update(window: CGWindowID?, flung: Bool, holding: Bool, shown: Bool) -> Step {
        let flying = flung && !holding && window != nil
        defer { wasFlung = flying }
        guard flying else {
            off = nil
            return .stay
        }
        if off == window { return .away }
        guard !wasFlung, shown else { return .stay }
        off = window
        return .hop
    }
}

// The cat's size as the person sets it, 50%–150% of the usual cat. The slider moves in 5% steps and settles on
// a tick it comes close to, so the usual size is easy to find again.
enum CatSize {
    static let range: ClosedRange<CGFloat> = 0.5...1.5
    static let ticks: [CGFloat] = [0.5, 0.75, 1, 1.25, 1.5]
    static let step: CGFloat = 0.05
    static let pull: CGFloat = 0.035

    static func snapped(_ value: CGFloat) -> CGFloat {
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        if let tick = ticks.first(where: { abs($0 - clamped) <= pull }) { return tick }
        // Whole percents, so 85% is exactly 0.85 rather than seventeen steps of 0.05.
        return (clamped / step).rounded() * (step * 100) / 100
    }

    static func stored(_ value: Double?) -> CGFloat {
        guard let value, value.isFinite else { return 1 }
        return snapped(CGFloat(value))
    }

    static func percent(_ value: CGFloat) -> String { "\(Int((value * 100).rounded()))%" }
}

func findPlacement(frame: CGRect, screen: CGRect, work: CGRect, size: CGFloat = 1) -> Placement? {
    // Zoomed Mac windows fill the work area rather than the whole display.
    if covers(frame, screen) || covers(frame, work) { return nil }

    let scale = min(size, work.width / CGFloat(CatGeometry.width), work.height / CGFloat(CatGeometry.height))
    if scale <= 0 { return nil }
    if frame.maxX <= work.minX || frame.minX >= work.maxX || frame.maxY <= work.minY || frame.minY >= work.maxY {
        return nil
    }

    let points = { (value: Int) in CGFloat(value) * scale }
    let desiredX = frame.maxX - points(CatGeometry.cornerX)
    let normalTop = frame.minY - points(CatGeometry.cornerY)
    // A cat pushed back inside the screen would float over the window, so it only appears where it fits on the
    // corner. One point of slack absorbs rounding; the tail may still fold inward and the headroom shrink.
    if frame.maxX > work.maxX + 1 || desiredX < work.minX - 1 || normalTop < work.minY - 1
        || normalTop + points(CatGeometry.height) > work.maxY + 1 {
        return nil
    }
    let tailOutside = desiredX + points(CatGeometry.width) <= work.maxX
    let rightLimit = work.maxX - points(tailOutside ? CatGeometry.width : CatGeometry.foldedRight)
    let topPadding = max(0, min(points(CatGeometry.topPadding), normalTop - work.minY))
    return Placement(origin: CGPoint(x: min(max(desiredX, work.minX), rightLimit), y: normalTop - topPadding),
                     scale: scale, tailDirection: tailOutside ? 1 : -1, topPadding: topPadding)
}

// AppKit puts the origin at the bottom-left of the primary display; flipping is its own inverse.
func flipToTopLeft(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
    CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
}
