import CoreGraphics
import Foundation

private func ease(_ v: CGFloat) -> CGFloat {
    let u = min(max(v, 0), 1)
    return u * u * (3 - 2 * u)
}

// Where it snows, in cat units around the cat: thick over the cat, thinning to nothing on either side, so that neither
// the falling snow nor what lies under it ends in a line.
struct Snowfall {
    static let left: CGFloat = -230, right: CGFloat = 200
    static let window = Snowfall(left: left, fade: 150)
    // The cat's own perch ends not far left of it, and the snow a little past that.
    static let perch = Snowfall(left: ShelfSpec.board.minX - 40, fade: 40)

    let left: CGFloat
    private let fade: CGFloat
    // As wide as this, were it as thick everywhere as over the cat.
    let width: CGFloat

    private init(left: CGFloat, fade: CGFloat) {
        self.left = left
        self.fade = fade
        width = stride(from: left, to: Self.right, by: 1).reduce(0) { $0 + Self.density($1 + 0.5, left, fade) }
    }

    private static func density(_ x: CGFloat, _ left: CGFloat, _ fade: CGFloat) -> CGFloat {
        ease((x - left) / fade) * ease((right - x) / 45)
    }

    func density(_ x: CGFloat) -> CGFloat { Self.density(x, left, fade) }
}

// Weather, not a guest: it takes no stage and asks nothing of whoever is on it. It falls while the cat sleeps and lies
// on the cat only while the stage is empty; the cat clears itself whenever it gets up or the stage opens.
struct Snow: Equatable {
    // How a coat comes off: a thick one is shaken off, a thin one just slides.
    struct Shed: Equatable {
        var coat: SnowBed
        var shakes: Bool
        var lying: Bool
        var age: CGFloat = 0
        var seconds: CGFloat { shakes ? ShakeOff.seconds : 0.9 }
    }

    static let full: CGFloat = 10
    private static let ledgeFull: CGFloat = 6
    // Flakes a second at its thickest, and how long they take to fill the coat and the ledge.
    private static let most: CGFloat = 18
    private static let fillSeconds: CGFloat = 48
    private static let ledgeSeconds: CGFloat = 40
    private static let meltSeconds: CGFloat = 25
    private static let thin: CGFloat = 2
    // Where on the cat its depth is taken.
    private static let back: ClosedRange<CGFloat> = 30...140

    // Snow the pointer has thrown up.
    struct Crumb: Equatable {
        var x, y, vx, vy, r: CGFloat
        // Small bits are gone before they are down.
        var life: CGFloat = .infinity
        var age: CGFloat = 0

        var size: CGFloat { r * min(1, max(0, (life - age) / 0.18)) }
    }
    // How much snow makes one.
    private static let crumb: CGFloat = 5
    private static let mostCrumbs = 60

    // What is drawn follows every quarter of a second, or each flake would have the cat redrawn.
    struct Shown: Equatable {
        var coat = SnowBed.coat
        var ledge = SnowBed.ledge
    }

    private(set) var falling = false
    private(set) var coat = SnowBed.coat
    private(set) var ledge = SnowBed.ledge
    private(set) var shown = Shown()
    private(set) var shed: Shed?
    private(set) var crumbs: [Crumb] = []
    private var brushed: CGFloat = 0
    private var thrown = 0
    // Which ear is in the middle of a flick.
    private var flicked: CGFloat = 0
    // Whether snow stays on the cat: not while it is up, clearing itself, or has a guest.
    private var settles = false
    private var shownFor: CGFloat = 0
    private var fallingFor: CGFloat = 0

    // It starts with a few flakes and thickens.
    var flakesPerSecond: CGFloat { fallingFor > 0 ? Self.most * min(1, max(0.12, fallingFor / 12)) : 0 }

    var depth: CGFloat { coat.mean(Self.back) }
    var ready: Bool { coat.isEmpty && shed == nil }

    mutating func advance(dt: CGFloat, asleep: Bool, alert: CGFloat, stageTaken: Bool, opening: Bool) {
        falling = asleep || (falling && stageTaken)
        fallingFor = falling ? fallingFor + dt : 0
        if var s = shed {
            s.age += dt
            // Woken while clearing itself lying down: it is getting up, not settling back.
            if alert > 0.02 { s.lying = false }
            shed = s.age < s.seconds ? s : nil
        } else if opening || alert > 0.02 {
            if !coat.isEmpty { shed = Shed(coat: coat, shakes: depth >= Self.thin, lying: alert <= 0.02) }
            coat = .coat
            shown.coat = coat
        }
        if !crumbs.isEmpty {
            crumbs = crumbs.compactMap { c in
                var c = c
                c.age += dt
                return c.size > 0 && Flight.fade(Flight.at(c.age, x: c.x, y: c.y, vx: c.vx, vy: c.vy).y) > 0 ? c : nil
            }
        }
        settles = falling && shed == nil && !stageTaken && alert <= 0.02
        if !falling { ledge.melt(dt * Self.ledgeFull / Self.meltSeconds) }
        shownFor += dt
        if shownFor >= 0.25 {
            shownFor = 0
            shown = Shown(coat: coat, ledge: ledge)
        }
    }

    // A flake is down: whatever it fell on grows by just that much. `room` is how far the window reaches left of the cat.
    mutating func land(_ flake: Flake, room: CGFloat) {
        let x = flake.position(flake.life).x
        // What one flake brings for snow `deep` units deep after `seconds` of it.
        let share = { (deep: CGFloat, seconds: CGFloat) in
            deep * Snowfall.window.width / (Self.most * seconds) * flake.radius * flake.radius / Flake.meanSquare
        }
        switch flake.ground {
        case .cat where settles:
            coat.land(x, share(Self.full, Self.fillSeconds * (1 - Flake.inFront))) { _ in Self.full }
        case .ledge:
            ledge.land(x, share(Self.ledgeFull, Self.ledgeSeconds)) { x in
                // Uneven, thinner where less falls, and rounded off at the window's edges.
                Self.ledgeFull * Snowfall.window.density(x) * (1 + 0.13 * sin(x * 0.085 + 0.6) + 0.07 * sin(x * 0.21 + 2))
                    * ease((x + room) / 8) * ease((CGFloat(CatGeometry.cornerX) - x) / 8)
            }
        default:
            break
        }
    }

    // The pointer went from a to b, in cat units, and brushes off what it goes through. Whether it also wakes the cat is
    // the cat's affair. `cat` is the top of the snow on the cat at x and of the cat under it.
    mutating func brush(from a: CGPoint, to b: CGPoint, seconds: CGFloat, cat: (CGFloat) -> (top: CGFloat, floor: CGFloat)?) {
        guard !coat.isEmpty || !ledge.isEmpty, seconds > 0, hypot(b.x - a.x, b.y - a.y) > 0.2 else { return }
        let corner = CGFloat(CatGeometry.cornerY), lying = ledge
        let off = coat.brush(from: a, to: b, seconds: seconds, surface: cat)
            + ledge.brush(from: a, to: b, seconds: seconds) { (corner - lying.height($0), corner) }
        guard !off.isEmpty else { return }
        shown = Shown(coat: coat, ledge: ledge)
        shownFor = 0
        let push = { (v: CGFloat) in min(max(v / seconds * 0.25, -110), 110) }
        for piece in off {
            brushed += piece.area
            guard brushed > Self.crumb else { continue }
            brushed = 0
            thrown += 1
            let seed = thrown * 7, r = { SnowPile.hash(seed + $0) }
            throwUp(Crumb(x: piece.x, y: piece.y, vx: push(b.x - a.x) + 50 * (r(1) - 0.5),
                          vy: -30 - 60 * r(2) + min(0, push(b.y - a.y)), r: 0.8 + 1.5 * r(3) * r(4)))
        }
    }

    // An ear flicks in its sleep: some of the snow around it jumps off, the rest goes along with the ear.
    mutating func twitch(_ ear: CGFloat, _ pile: () -> SnowPile) {
        let side: CGFloat = abs(ear) <= 0.2 ? 0 : ear > 0 ? 1 : -1
        defer { flicked = side }
        guard side != 0, side != flicked, settles, !coat.isEmpty else { return }
        let pile = pile(), shows = pile.heights(coat), loose = pile.ear(side).loose
        let off = coat.loosen(loose.indices.map { shows[$0] >= 0.35 ? loose[$0] : 0 })
        guard off > 0 else { return }
        shown = Shown(coat: coat, ledge: ledge)
        shownFor = 0
        let from = loose.indices.filter { loose[$0] > 0.28 && shows[$0] >= 0.35 }, count = min(5, max(1, Int(off / 6)))
        guard !from.isEmpty else { return }
        for n in 0..<count {
            thrown += 1
            let seed = thrown * 7, u = { SnowPile.hash(seed + $0) }
            let i = from[Int((CGFloat(n) + u(0)) / CGFloat(count) * CGFloat(from.count))]
            throwUp(Crumb(x: SnowPile.x(i), y: pile.floor[i]! - shows[i] * (0.55 + 0.45 * u(1)), vx: side * (24 + 55 * u(2)),
                          vy: -25 - 45 * u(3), r: 0.9 + min(1.1, off / 20) * u(4), life: 0.42 + 0.22 * u(5)))
        }
    }

    private mutating func throwUp(_ crumb: Crumb) {
        crumbs.append(crumb)
        crumbs.removeFirst(max(0, crumbs.count - Self.mostCrumbs))
    }

    mutating func leaveLedge() {
        ledge = .ledge
        shown.ledge = ledge
    }

    mutating func stop() { self = Snow() }
}

// Snow lying along x, heaped up by the flakes that came down on it.
struct SnowBed: Equatable {
    static let ledge = SnowBed(from: Snowfall.left, to: CGFloat(CatGeometry.cornerX), step: 1)
    static let coat = SnowBed(from: SnowPile.left, to: SnowPile.right, step: SnowPile.step)

    // How far around the pointer's tip it brushes, and how long it takes to brush off most of what it touches: a quick
    // crossing, on the way to a menu, leaves a mark; a slow stroke clears it.
    private static let pointer: CGFloat = 7
    private static let brushTime: CGFloat = 0.02

    let left: CGFloat, step: CGFloat
    private(set) var heights: [CGFloat]
    private(set) var isEmpty = true

    private init(from left: CGFloat, to right: CGFloat, step: CGFloat) {
        self.left = left
        self.step = step
        heights = [CGFloat](repeating: 0, count: Int((right - left) / step))
    }

    func x(_ i: Int) -> CGFloat { left + (CGFloat(i) + 0.5) * step }
    private func index(_ x: CGFloat) -> Int { Int(((x - left) / step).rounded(.down)) }

    func height(_ x: CGFloat) -> CGFloat {
        let i = index(x)
        return heights.indices.contains(i) ? heights[i] : 0
    }

    func mean(_ range: ClosedRange<CGFloat>) -> CGFloat {
        let part = heights[index(range.lowerBound)..<index(range.upperBound)]
        return isEmpty ? 0 : part.reduce(0, +) / CGFloat(part.count)
    }

    // `most` is how deep it can get at x.
    mutating func land(_ x: CGFloat, _ area: CGFloat, most: (CGFloat) -> CGFloat) {
        // It tumbles down to the lower side, so heaps even out.
        let x = [x, x - 5, x + 5].min { height($0) < height($1) } ?? x
        let spread: CGFloat = 2.2, middle = index(x), reach = Int(6 / step)
        for i in middle - reach...middle + reach where heights.indices.contains(i) {
            let d = (self.x(i) - x) / spread
            let more = min(area / (spread * 2.507) * exp(-d * d / 2), max(0, most(self.x(i)) - heights[i]))
            heights[i] += more
            if more > 0 { isEmpty = false }
        }
        slump(middle...middle, around: 14)
    }

    // Deep snow slumps smooth, a thin dusting stays as it fell.
    private mutating func slump(_ near: ClosedRange<Int>, around: CGFloat) {
        let around = Int(around / step)
        let from = max(1, near.lowerBound - around), to = min(heights.count - 1, near.upperBound + around + 1)
        guard from < to else { return }
        for _ in 0..<3 {
            let was = heights
            for i in from..<to {
                heights[i] += (was[i - 1] + was[i + 1] - 2 * was[i]) * 0.4 * min(1, was[i] / 2)
            }
        }
    }

    // A pointer goes through from a to b: where it touches the snow, it takes off all above its lowest point, or as much
    // of that as it has time for. Returns what came off, and where.
    mutating func brush(from a: CGPoint, to b: CGPoint, seconds: CGFloat,
                        surface: (CGFloat) -> (top: CGFloat, floor: CGFloat)?) -> [(x: CGFloat, y: CGFloat, area: CGFloat)] {
        guard !isEmpty else { return [] }
        let reach = Self.pointer, steps = max(1, Int(hypot(b.x - a.x, b.y - a.y).rounded(.up)))
        let first = max(0, index(min(a.x, b.x) - reach)), last = min(heights.count - 1, index(max(a.x, b.x) + reach))
        guard first <= last else { return [] }
        var off: [(x: CGFloat, y: CGFloat, area: CGFloat)] = []
        for i in first...last where heights[i] > 0 {
            guard let (top, floor) = surface(x(i)), floor > top else { continue }
            var touches = 0, lowest = top
            for n in 0...steps {
                let u = CGFloat(n) / CGFloat(steps), dx = a.x + (b.x - a.x) * u - x(i), y = a.y + (b.y - a.y) * u
                guard abs(dx) < reach else { continue }
                let half = (reach * reach - dx * dx).squareRoot()
                if y - half < floor && y + half > top {
                    touches += 1
                    lowest = max(lowest, min(floor, y + half))
                }
            }
            guard touches > 0 else { continue }
            let time = seconds * CGFloat(touches) / CGFloat(steps + 1)
            let taken = (lowest - top) / (floor - top) * (1 - exp(-time / Self.brushTime))
            var height = heights[i] * (1 - taken)
            if height < 0.05 { height = 0 }
            off.append((x(i), top, (heights[i] - height) * step))
            heights[i] = height
        }
        if !off.isEmpty {
            slump(first...last, around: 5)
            isEmpty = heights.allSatisfy { $0 == 0 }
        }
        return off
    }

    // Half of what lies there jumps off, at most three units of it, less where `loose` is less. Returns how much.
    mutating func loosen(_ loose: [CGFloat]) -> CGFloat {
        var off: CGFloat = 0
        for i in heights.indices where heights[i] > 0 && loose[i] > 0 {
            let less = min(3, heights[i] * 0.5) * loose[i]
            heights[i] -= less
            off += less * step
        }
        return off
    }

    mutating func melt(_ by: CGFloat) {
        guard !isEmpty else { return }
        heights = heights.map { max(0, $0 - by) }
        isEmpty = heights.allSatisfy { $0 == 0 }
    }
}

// How a loose bit of snow flies: thrown, slowed by the air, falling, gone below the ledge.
enum Flight {
    static func at(_ t: CGFloat, x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat) -> CGPoint {
        CGPoint(x: x + vx * t * (1 - 0.25 * min(t, 1)), y: y + vy * t + 210 * t * t)
    }

    static func fade(_ y: CGFloat) -> CGFloat { min(1, max(0, (118 - y) / 30)) }
}

// Where snow can lie on one sleeping cat, read from its own drawing, so any skin and any hat works.
final class SnowPile {
    static let left: CGFloat = 0, right: CGFloat = 170, step: CGFloat = 0.5
    static let count = Int((right - left) / step)
    static func x(_ i: Int) -> CGFloat { left + (CGFloat(i) + 0.5) * step }

    // The highest painted point in each column, nil where the cat isn't or hangs below the ledge.
    let floor: [CGFloat?]
    let onHead: [Bool]
    let rest: StockHead
    let longhair: Bool
    private let spec: SkinSpec
    private let hold: [CGFloat]
    // Which stretch of the outline a column is on: a new one starts where it drops sheer, as from a hat's bobble to the
    // back, and the snow on one side takes no notice of the other.
    private let part: [Int]
    private var kept: (coat: SnowBed, heights: [CGFloat])?
    private var keptClumps: (coat: SnowBed, clumps: [Clump])?

    init(_ spec: SkinSpec) {
        self.spec = spec
        longhair = spec.isLonghair
        rest = CatRenderer.stockHead(Self.asleep(ear: 0), lift: 0, longhair: spec.isLonghair)
        let (floor, onHead) = Self.outline(spec, ear: 0)
        self.floor = floor
        self.onHead = onHead
        var part = [Int](repeating: 0, count: Self.count)
        for i in 1..<Self.count {
            let sheer = floor[i].flatMap { y in floor[i - 1].map { abs(y - $0) > 9 } } ?? false
            part[i] = part[i - 1] + (sheer ? 1 : 0)
        }
        self.part = part

        // Steep fur holds little, and the coat thins out toward both ends of the cat.
        let reach = 6
        var hold = [CGFloat](repeating: 0, count: Self.count)
        for i in floor.indices where floor[i] != nil {
            let a = floor[max(0, i - reach)] ?? nil, b = floor[min(Self.count - 1, i + reach)] ?? nil
            guard let a, let b else { continue }
            let slope = abs(b - a) / (CGFloat(2 * reach) * Self.step)
            // The back curves away gently, so snow keeps to it further down.
            hold[i] = 1 - ease((slope - 0.55) / (Self.x(i) > 130 ? 1.75 : 1))
        }
        if let first = hold.firstIndex(where: { $0 > 0 }), let last = hold.lastIndex(where: { $0 > 0.5 }) {
            for i in hold.indices {
                hold[i] *= ease(CGFloat(i - first) * Self.step / 10) * ease(CGFloat(last + 11 - i) / 28)
            }
        }
        self.hold = Self.blurred(hold.map { $0 }, radius: { _ in 4 }) { _, _ in true }
    }

    private static func asleep(ear: CGFloat) -> Pose {
        var pose = Pose.awake
        pose.alert = 0
        pose.eyeOpen = 0
        pose.tailMotion = 0
        pose.earTwitch = ear
        return pose
    }

    private static func outline(_ spec: SkinSpec, ear: CGFloat) -> (floor: [CGFloat?], onHead: [Bool]) {
        let pose = asleep(ear: ear)
        // Past the window's edge the rump hangs free, and can be snowed on some way below the ledge.
        let scale: CGFloat = 4, top: CGFloat = -40, ledge = CGFloat(CatGeometry.cornerY), below: CGFloat = 22
        let width = Int((Self.right - Self.left) * scale), height = Int((ledge + below - top) * scale)
        var body = [CGFloat?](repeating: nil, count: Self.count), head = body
        if let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                             space: CGColorSpace(name: CGColorSpace.sRGB)!,
                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = c.data {
            c.translateBy(x: 0, y: CGFloat(height))
            c.scaleBy(x: scale, y: -scale)
            c.translateBy(x: -Self.left, y: -top)
            let pixels = data.assumingMemoryBound(to: UInt8.self)
            let read = { () -> [CGFloat?] in
                (0..<Self.count).map { i in
                    let column = Int((CGFloat(i) + 0.5) * Self.step * scale)
                    let alpha = { (row: Int) in CGFloat(pixels[(row * width + column) * 4 + 3]) / 255 }
                    // The edge runs through its soft pixels, or it would come out in steps.
                    return (1..<height).first { alpha($0) > 0.5 }.map { top + (CGFloat($0) + 1 - alpha($0) - alpha($0 - 1)) / scale }
                }
            }
            CatRenderer.draw(in: c, pose: pose, spec: spec, headroom: CGFloat(CatGeometry.topPadding), overBody: { g in
                body = read()
                g.clear(CGRect(x: Self.left, y: top, width: Self.right - Self.left, height: ledge + below - top))
            }, overHead: { _ in head = read() })
        }
        let floor = body.indices.map { i -> CGFloat? in
            guard let y = [body[i], head[i]].compactMap({ $0 }).min(),
                  y < (Self.x(i) > CGFloat(CatGeometry.cornerX) ? ledge + below : ledge - 2) else { return nil }
            return y
        }
        return (floor, zip(body, head).map { b, h in (h ?? .infinity) <= (b ?? .infinity) })
    }

    private static func blurred(_ values: [CGFloat], radius: (Int) -> CGFloat, _ counts: (Int, Int) -> Bool) -> [CGFloat] {
        values.indices.map { i in
            guard counts(i, i) else { return values[i] }
            let radius = radius(i), reach = Int(radius * 3 / step)
            var sum: CGFloat = 0, total: CGFloat = 0
            for j in max(0, i - reach)...min(values.count - 1, i + reach) where counts(j, i) {
                let d = CGFloat(j - i) * step / radius, weight = exp(-d * d / 2)
                sum += values[j] * weight
                total += weight
            }
            return sum / total
        }
    }

    // The surface is the cat's outline raised by the snow and rounded off, more so the deeper it lies: hollows fill,
    // ear tips poke through.
    func heights(_ coat: SnowBed) -> [CGFloat] {
        if let kept, kept.coat == coat { return kept.heights }
        guard !coat.isEmpty else { return [CGFloat](repeating: 0, count: Self.count) }
        let depth = coat.heights
        let raised = floor.indices.map { (floor[$0] ?? 0) - depth[$0] * hold[$0] }
        let joined = { (j: Int, i: Int) in self.floor[j] != nil && self.part[j] == self.part[i] }
        let surface = Self.blurred(raised, radius: { 1 + depth[$0] * 0.55 }, joined)
        let raw = floor.indices.map { i in
            floor[i].map { max(0, $0 - surface[i]) * min(1, hold[i] * 4 * min(1, depth[i] / 2)) } ?? 0
        }
        let smooth = Self.blurred(floor.indices.map { (floor[$0] ?? 0) - raw[$0] }, radius: { _ in 1.2 }, joined)
        var heights = floor.indices.map { i in floor[i].map { max(0, $0 - smooth[i]) * min(1, raw[i] * 2) } ?? 0 }
        // Too steep and it slides down: against the side of an ear it only fills up from below.
        let steepest = 2 * Self.step
        func settle(_ i: Int, against j: Int) {
            guard let own = floor[i], let other = floor[j] else { return }
            heights[i] = min(heights[i], max(0, own - (other - heights[j] - steepest)))
        }
        for i in heights.indices where heights[i] > 0 { heights[i] = max(0, heights[i] + Self.relief[i] * min(1, heights[i] / 4)) }
        for i in 1..<Self.count { settle(i, against: i - 1) }
        for i in (0..<Self.count - 1).reversed() { settle(i, against: i + 1) }
        kept = (coat, heights)
        return heights
    }

    // Snow doesn't lie smooth: swells, small heaps on them, and grain. It belongs to the place, so it stays put while the
    // snow under it grows.
    private static let relief: [CGFloat] = (0..<count).map { i in
        3.4 * noise(x(i), 8.7, 100) + 2.4 * noise(x(i), 3.3, 200) + 1.2 * noise(x(i), 1.45, 400)
    }

    // How far down over the fur it reaches: here it only sits on the tips, there a small patch comes down over them.
    static func over(_ i: Int, _ height: CGFloat) -> CGFloat { contact[i] * min(1, height / 5) }

    private static func noise(_ x: CGFloat, _ span: CGFloat, _ seed: Int) -> CGFloat {
        let t = x / span, n = Int(t.rounded(.down)), u = ease(t - t.rounded(.down))
        return hash(seed + n) * (1 - u) + hash(seed + n + 1) * u - 0.5
    }

    private static let contact: [CGFloat] = {
        (0..<count).map { (i: Int) -> CGFloat in
            let x = x(i), tuft = ease(0.46 + noise(x, 6.3, 610) + 0.48 * noise(x, 2.7, 720))
            return min(max(0.5 + 2.85 * tuft + 0.95 * noise(x, 1.8, 880), 0.15), 3.8)
        }
    }()

    // How the outline changes while one ear is flicked: its floor then, and how much of the snow the flick reaches.
    struct Ear {
        var floor: [CGFloat?]
        var loose: [CGFloat]
    }
    private var ears: [Bool: Ear] = [:]

    func ear(_ side: CGFloat) -> Ear {
        if let known = ears[side > 0] { return known }
        let flicked = Self.outline(spec, ear: side > 0 ? 1 : -1).floor
        let moved = floor.indices.map { i -> Bool in
            guard onHead[i], let was = floor[i], let now = flicked[i] else { return false }
            return abs(now - was) >= 0.7
        }
        let loose = floor.indices.map { i -> CGFloat in
            guard onHead[i], floor[i] != nil else { return 0 }
            return (max(0, i - 12)...min(Self.count - 1, i + 12)).filter { moved[$0] }.map { ease(1 - CGFloat(abs($0 - i)) / 13) }.max() ?? 0
        }
        let ear = Ear(floor: flicked, loose: loose)
        ears[side > 0] = ear
        return ear
    }

    // The snow while an ear is on its way: it goes down with the ear, and the ear comes up through it.
    func flicked(_ heights: [CGFloat], _ ear: CGFloat) -> (floor: [CGFloat?], heights: [CGFloat]) {
        guard ear != 0 else { return (floor, heights) }
        let flicked = self.ear(ear).floor, part = min(1, abs(ear))
        var ground = floor, snow = heights
        for i in floor.indices {
            guard let was = floor[i], let then = flicked[i], abs(then - was) > 0.05 else { continue }
            let now = was + (then - was) * part
            ground[i] = now
            if now < was { snow[i] = max(0, heights[i] - (was - now)) }
        }
        return (ground, snow)
    }

    // The top of the snow, or of the cat, at x: where a flake lands.
    func surface(_ x: CGFloat, _ coat: SnowBed) -> CGFloat? {
        let i = Int((x - Self.left) / Self.step)
        guard floor.indices.contains(i), let y = floor[i] else { return nil }
        return y - heights(coat)[i]
    }

    // The snow lying on the cat at x: its top and the fur under it.
    func lying(_ x: CGFloat, _ coat: SnowBed) -> (top: CGFloat, floor: CGFloat)? {
        let i = Int((x - Self.left) / Self.step)
        guard floor.indices.contains(i), let y = floor[i] else { return nil }
        return (y - heights(coat)[i], y)
    }

    struct Clump { var x, y, vx, vy, r, at: CGFloat }

    // Neighbours let go together, each patch at its own moment of the shake, easing from one patch to the next. Where
    // the head meets the back the snow goes first: the head is about to leave it behind.
    private(set) lazy var letGo: [CGFloat] = {
        let patch = 16, seam = 24
        return onHead.indices.map { i in
            let u = ease(CGFloat(i % patch) / CGFloat(patch))
            let own = 0.16 + 0.62 * (Self.hash(i / patch + 3) * (1 - u) + Self.hash(i / patch + 4) * u)
            let near = (0...seam).first { d in
                let a = max(0, i - d), b = min(onHead.count - 1, i + d)
                return onHead[a] != onHead[i] || onHead[b] != onHead[i]
            } ?? seam
            return 0.02 + (own - 0.02) * ease(CGFloat(near) / CGFloat(seam))
        }
    }()

    static func hash(_ n: Int) -> CGFloat {
        let v = sin(CGFloat(n) * 127.1 + 11.7) * 43758.5453
        return v - v.rounded(.down)
    }

    func clumps(_ coat: SnowBed) -> [Clump] {
        if let keptClumps, keptClumps.coat == coat { return keptClumps.clumps }
        let heights = heights(coat)
        let made = floor.indices.compactMap { i -> Clump? in
            guard let y = floor[i], heights[i] > 0.8, i % 2 == 0 else { return nil }
            let r = { Self.hash(i * 7 + $0) }
            let at = letGo[i] + 0.05 * r(0), side: CGFloat = sin(2 * .pi * 9.4 * at) > 0 ? 1 : -1
            let head = onHead[i]
            return Clump(x: Self.x(i) - (head ? 4 : 0), y: y - heights[i] * r(1) - (head ? 5 : 0),
                         vx: side * (35 + 120 * r(2)) * (head ? 1.15 : 0.6), vy: -25 - 95 * r(3),
                         r: 0.8 + 2.3 * r(4) * r(5), at: at)
        }
        keptClumps = (coat, made)
        return made
    }
}

// What one frame shows of the snow that lies on things.
struct SnowScene: Equatable {
    var snow: Snow.Shown
    var shed: Snow.Shed?
    var crumbs: [Snow.Crumb]
    // How far left of the cat the ledge's snow reaches, in cat units.
    var reach: CGFloat
    // Snow on the cat itself moves with its head, so the cat keeps still under it; what lies beside it is no matter.
    var onCat: Bool { !snow.coat.isEmpty || shed != nil }

    // The highest a shaken clump flies above the cat's box.
    static let rise: CGFloat = 46

    init?(_ snow: Snow, room: CGFloat) {
        self.snow = snow.shown
        shed = snow.shed
        crumbs = snow.crumbs
        reach = min(max(room, 0), -Snowfall.left)
        if snow.shown.coat.isEmpty && snow.shown.ledge.isEmpty && shed == nil && crumbs.isEmpty { return nil }
    }
}

enum SnowRenderer {
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    private static func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
        Argb(255 * a, CGFloat(hex >> 16 & 255), CGFloat(hex >> 8 & 255), CGFloat(hex & 255)).cg
    }
    // Snow along a line of points: how high it lies at each and how far it reaches down over what bears it. Rim and
    // shade go by the depth at that very spot, so that nothing changes but where snow has come down.
    private static func paint(_ g: CGContext, _ snow: [(x: CGFloat, floor: CGFloat, height: CGFloat, over: CGFloat)], rimBelow: Bool) {
        func band(_ color: CGColor, up: (CGFloat, CGFloat) -> CGFloat, down: (CGFloat) -> CGFloat) {
            let path = CGMutablePath()
            path.addLines(between: snow.map { CGPoint(x: $0.x, y: $0.floor - up($0.height, $0.over)) }
                + snow.reversed().map { CGPoint(x: $0.x, y: $0.floor + $0.over + down($0.height)) })
            path.closeSubpath()
            g.addPath(path)
            g.setFillColor(color)
            g.fillPath()
        }
        let rim = { (h: CGFloat) in min(0.55, h * 0.3) }
        band(color(0x8FA9C4, 0.75), up: { h, _ in h + rim(h) }, down: { rimBelow ? rim($0) : 0 })
        band(color(0xFFFFFF), up: { h, _ in h }, down: { _ in 0 })
        for k in 1...6 {
            let part = CGFloat(k) / 8
            band(color(0xB9CFE6, 0.12), up: { h, over in (h + over) * part + 0.45 * over * (1 - part) - over }, down: { _ in 0 })
        }
    }

    // The window's top edge, behind the cat and whoever walks there.
    static func drawLedge(in g: CGContext, _ scene: SnowScene) {
        let ledge = scene.snow.ledge
        guard !ledge.isEmpty else { return }
        paint(g, ledge.heights.indices.map { (ledge.x($0), CGFloat(CatGeometry.cornerY), ledge.heights[$0], 0) }, rimBelow: false)
    }

    private static func drawCoat(_ g: CGContext, _ floor: [CGFloat?], _ heights: [CGFloat]) {
        var run: [Int] = []
        func flush() {
            if run.count > 4 {
                paint(g, run.map { (SnowPile.x($0), floor[$0]!, heights[$0], SnowPile.over($0, heights[$0])) }, rimBelow: true)
            }
            run = []
        }
        for i in heights.indices {
            guard heights[i] > 0.05, let y = floor[i] else { flush(); continue }
            if let last = run.last, abs(floor[last]! - y) > 9 { flush() }
            run.append(i)
        }
        flush()
    }

    // The cat with whatever lies on it. While the coat comes off, the head carries its own share as it lifts and shakes.
    static func drawCat(in g: CGContext, pose: Pose, spec: SkinSpec, headroom: CGFloat, layers: CatRenderer.Layers?,
                        _ snow: (scene: SnowScene, pile: SnowPile)?) {
        guard let (scene, pile) = snow, !scene.snow.coat.isEmpty || scene.shed != nil else {
            CatRenderer.draw(in: g, pose: pose, spec: spec, headroom: headroom, layers: layers)
            return
        }
        guard let shed = scene.shed else {
            let (floor, heights) = pile.flicked(pile.heights(scene.snow.coat), pose.earTwitch)
            CatRenderer.draw(in: g, pose: pose, spec: spec, headroom: headroom, layers: layers, overBody: { _ in },
                             overHead: { drawCoat($0, floor, heights) })
            return
        }
        let whole = pile.heights(shed.coat)
        let left = whole.indices.map { i in
            whole[i] * (shed.shakes ? 1 - ease((shed.age - pile.letGo[i]) / 0.13)
                                    : 1 - ease(shed.age / shed.seconds * 1.3 - 0.3 * SnowPile.hash(i / 14)))
        }
        CatRenderer.draw(in: g, pose: pose, spec: spec, headroom: headroom, layers: layers, overBody: { g in
            drawCoat(g, pile.floor, left.indices.map { pile.onHead[$0] ? 0 : left[$0] })
        }, overHead: { g in
            let now = CatRenderer.stockHead(pose, lift: 0, longhair: pile.longhair)
            g.saveGState()
            g.translateBy(x: now.center.x, y: now.center.y)
            g.rotate(by: (now.angle - pile.rest.angle) * .pi / 180)
            g.translateBy(x: -pile.rest.center.x, y: -pile.rest.center.y)
            drawCoat(g, pile.floor, left.indices.map { pile.onHead[$0] ? left[$0] : 0 })
            g.restoreGState()
        })
        for (n, c) in pile.clumps(shed.coat).enumerated() where shed.shakes || n % 5 == 0 {
            let t = shed.age - c.at
            guard t > 0 else { continue }
            let push: CGFloat = shed.shakes ? 1 : 0.12
            drawLoose(g, Flight.at(t, x: c.x, y: c.y, vx: push * c.vx, vy: push * c.vy), c.r)
        }
    }

    // What the pointer threw up, in front of everything.
    static func drawCrumbs(in g: CGContext, _ scene: SnowScene) {
        for c in scene.crumbs { drawLoose(g, Flight.at(c.age, x: c.x, y: c.y, vx: c.vx, vy: c.vy), c.size) }
    }

    private static func drawLoose(_ g: CGContext, _ p: CGPoint, _ r: CGFloat) {
        let fade = Flight.fade(p.y)
        guard fade > 0 else { return }
        g.setFillColor(color(0x8FA9C4, 0.35 * fade))
        g.fillEllipse(in: CGRect(x: p.x - r - 0.4, y: p.y - r - 0.4, width: 2 * r + 0.8, height: 2 * r + 0.8))
        g.setFillColor(color(0xFFFFFF, 0.96 * fade))
        g.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
    }
}

struct Flake {
    enum Ground { case cat, ledge, nothing }

    // Mean of the squared radii that SnowSky picks.
    static let meanSquare: CGFloat = 2.16
    // How many of those over the cat fall between it and the reader.
    static let inFront: CGFloat = 0.25

    var x: CGFloat
    var top: CGFloat
    var land: CGFloat
    // What it comes to rest on, if anything: some pass in front of the cat or fall past the window.
    var ground: Ground
    var speed: CGFloat
    var sway: CGFloat
    var phase: CGFloat
    var radius: CGFloat
    var born: TimeInterval

    var life: CGFloat { (land - top) / speed }
    func position(_ age: CGFloat) -> CGPoint {
        CGPoint(x: x + sway * sin(phase + age * 1.3), y: top + speed * age)
    }
}

// The falling flakes. When it stops, those in the air finish falling.
struct SnowSky {
    private var random: AnyGenerator
    private var due: CGFloat = 0
    private var last: TimeInterval?
    private var air: [Flake] = []

    init(random: any RandomNumberGenerator = SystemRandomNumberGenerator()) { self.random = AnyGenerator(base: random) }

    private mutating func pick(_ range: ClosedRange<CGFloat>) -> CGFloat { CGFloat.random(in: range, using: &random) }

    // `perSecond` is for a window's whole width; a narrower fall gets its share. `surface` says how high up a flake at x
    // comes down, and on what.
    mutating func advance(now: TimeInterval, perSecond: CGFloat, top: CGFloat, fall: Snowfall = .window,
                          surface: (CGFloat) -> (y: CGFloat, ground: Flake.Ground)) -> [Flake] {
        let dt = min(max(CGFloat(now - (last ?? now)), 0), 0.3)
        last = now
        due = perSecond > 0 ? due + dt * perSecond * fall.width / Snowfall.window.width : 0
        var born: [Flake] = []
        while due >= 1 {
            due -= 1
            var x = pick(fall.left...Snowfall.right)
            while pick(0...1) > fall.density(x) { x = pick(fall.left...Snowfall.right) }
            let size = pick(0...1), inFront = pick(0...1) < Flake.inFront, sway = pick(2...6), phase = pick(0...2 * .pi)
            var (y, ground) = surface(x)
            if inFront && ground == .cat { (y, ground) = (CGFloat(CatGeometry.cornerY), .nothing) }
            let radius = 0.9 + 1.5 * size * size
            born.append(Flake(x: x, top: top, land: max(y - radius, top + 10), ground: ground, speed: pick(17...34),
                              sway: sway, phase: phase, radius: radius, born: now))
        }
        air += born
        return born
    }

    // The flakes that have come down since it was last asked.
    mutating func landed(now: TimeInterval) -> [Flake] {
        let down = { (f: Flake) in f.born + TimeInterval(f.life) <= now }
        let landed = air.filter(down)
        if !landed.isEmpty { air.removeAll(where: down) }
        return landed
    }

    mutating func clear() { air = [] }
}
