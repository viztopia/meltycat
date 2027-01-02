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

// Weather, not a guest: it takes no stage and asks nothing of whoever is on it. It falls while the cat sleeps, or all
// the time, and lies on the cat only while the stage is empty; the cat clears itself whenever the stage opens, and when
// it gets up: of everything, or where it always snows, of a thick coat only.
struct Snow: Equatable {
    // How a coat comes off: a thick one is shaken off, a thin one just slides.
    struct Shed: Equatable {
        var coat: SnowBed
        var cheek = SnowBed.coat
        var shakes: Bool
        var lying: Bool
        var age: CGFloat = 0
        var seconds: CGFloat { shakes ? ShakeOff.seconds : 0.9 }
    }

    static let full: CGFloat = 10
    static let ledgeFull: CGFloat = 6
    // Flakes a second at its thickest, and how long they take to fill the coat and the ledge.
    private static let most: CGFloat = 18
    private static let fillSeconds: CGFloat = 48
    private static let ledgeSeconds: CGFloat = 40
    private static let meltSeconds: CGFloat = 25
    private static let thin: CGFloat = 2
    // Where it always snows: what may lie on a cat that is up, how much is worth a shake, how much slower it heaps up
    // while the cat is up, and how long after it has lain down it does so at full pace.
    static let light: CGFloat = 3
    static let deep: CGFloat = 6
    static let cheekFull: CGFloat = 2.25
    private static let slow: CGFloat = 1.0 / 3
    private static let settling: CGFloat = 20
    // Where on the cat its depth is taken.
    private static let back: ClosedRange<CGFloat> = 30...140

    // Snow the pointer has thrown up.
    struct Crumb: Equatable {
        var x, y, vx, vy, r: CGFloat
        // Small bits are gone before they are down.
        var life: CGFloat = .infinity
        var going: CGFloat = 0.18
        var age: CGFloat = 0

        var size: CGFloat { r * min(1, max(0, (life - age) / going)) }
    }
    // How much snow makes one.
    private static let crumb: CGFloat = 5
    private static let mostCrumbs = 60

    // What is drawn follows every quarter of a second, or each flake would have the cat redrawn.
    struct Shown: Equatable {
        var coat = SnowBed.coat
        var ledge = SnowBed.ledge
        var cheek = SnowBed.coat
    }

    private(set) var falling = false
    private(set) var coat = SnowBed.coat
    private(set) var ledge = SnowBed.ledge
    // On the cheek of a cat that is up, in the cheek's own columns.
    private(set) var cheek = SnowBed.coat
    private(set) var shown = Shown()
    private(set) var shed: Shed?
    private(set) var crumbs: [Crumb] = []
    private var loosened: CGFloat = 0
    private var thrown = 0
    // Which ear is in the middle of a flick.
    private var flicked: CGFloat = 0
    // How much of the cheek's snow still held a moment ago.
    private var held: CGFloat = 0
    // Whether snow stays on the cat: not while it is up, clearing itself, or has a guest.
    private var settles = false
    private var shownFor: CGFloat = 0
    private var fallingFor: CGFloat = 0
    private var always = false
    private var up = false
    private var lyingFor: CGFloat = 0
    private var pace: CGFloat { !always ? 1 : up ? Self.slow : Self.slow + (1 - Self.slow) * min(1, lyingFor / Self.settling) }

    // It starts with a few flakes and thickens.
    var flakesPerSecond: CGFloat { fallingFor > 0 ? Self.most * min(1, max(0.12, fallingFor / 12)) : 0 }

    var depth: CGFloat { coat.mean(Self.back) }
    var ready: Bool { coat.isEmpty && cheek.isEmpty && shed == nil }
    // More than the cat can get up with: it clears itself before anything else.
    var burdens: Bool { shed != nil || (always ? depth >= Self.deep : !shown.coat.isEmpty) }

    mutating func advance(dt: CGFloat, asleep: Bool, alert: CGFloat, hunt: CGFloat = 0, stageTaken: Bool, opening: Bool,
                          always: Bool = false) {
        self.always = always
        falling = always || asleep || (falling && stageTaken)
        fallingFor = falling ? fallingFor + dt : 0
        up = alert > 0.02
        lyingFor = up ? 0 : lyingFor + dt
        if var s = shed {
            s.age += dt
            // Woken while clearing itself lying down: it is getting up, not settling back.
            if alert > 0.02 { s.lying = false }
            shed = s.age < s.seconds ? s : nil
        } else if opening || up && (!always || hunt > 0.02 || depth >= Self.deep) {
            if !coat.isEmpty || !cheek.isEmpty { shed = Shed(coat: coat, cheek: cheek, shakes: depth >= (always ? Self.deep : Self.thin), lying: !up) }
            coat = .coat
            cheek = .coat
            shown.coat = coat
            shown.cheek = cheek
        } else if up {
            coat.lower(to: Self.light, by: dt * 4)
        }
        if !up { cheek.melt(dt * 4) }
        if !crumbs.isEmpty {
            crumbs = crumbs.compactMap { c in
                var c = c
                c.age += dt
                return c.size > 0 && Flight.fade(Flight.at(c.age, x: c.x, y: c.y, vx: c.vx, vy: c.vy).y) > 0 ? c : nil
            }
        }
        settles = falling && shed == nil && !stageTaken && (!up || always && hunt <= 0.02)
        if !falling { ledge.melt(dt * Self.ledgeFull / Self.meltSeconds) }
        shownFor += dt
        if shownFor >= 0.25 {
            shownFor = 0
            shown = Shown(coat: coat, ledge: ledge, cheek: cheek)
        }
    }

    // A flake is down: whatever it fell on grows by just that much. `room` is how far the window reaches left of the cat,
    // `place` what of the cat is now at x, where its head may have carried it.
    mutating func land(_ flake: Flake, room: CGFloat, shelf: SnowShelf? = nil,
                       place: (CGFloat) -> SnowPile.Spot? = { SnowPile.Spot(y: 0, column: $0) }) {
        let x = flake.position(flake.life).x
        // What one flake brings for snow `deep` units deep after `seconds` of it.
        let pace = pace, most = up ? Self.light : Self.full
        let share = { (deep: CGFloat, seconds: CGFloat) in
            pace * deep * Snowfall.window.width / (Self.most * seconds) * flake.radius * flake.radius / Flake.meanSquare
        }
        switch flake.ground {
        case .cat where settles:
            guard let spot = place(x) else { break }
            let more = share(Self.full, Self.fillSeconds * (1 - Flake.inFront))
            if spot.cheek { cheek.land(spot.column, more) { _ in Self.cheekFull } } else { coat.land(spot.column, more) { _ in most } }
        case .ledge:
            ledge.land(x, share(Self.ledgeFull, Self.ledgeSeconds)) { Self.deepest($0, room, shelf) }
        default:
            break
        }
    }

    // How deep it lies on the ledge at most: uneven, thinner where less falls, and rounded off at the window's edges.
    private static func deepest(_ x: CGFloat, _ room: CGFloat, _ shelf: SnowShelf?) -> CGFloat {
        ledgeFull * Snowfall.window.density(x) * (1 + 0.13 * sin(x * 0.085 + 0.6) + 0.07 * sin(x * 0.21 + 2))
            * hold(x, room, shelf)
    }

    private static func hold(_ x: CGFloat, _ room: CGFloat, _ shelf: SnowShelf?) -> CGFloat {
        shelf?.hold(x) ?? ease((x + room) / 8) * ease((CGFloat(CatGeometry.cornerX) - x) / 8)
    }

    // The cat is on another ledge and has brought its snow along: what has no place there is gone.
    mutating func moveLedge(room: CGFloat, shelf: SnowShelf?) {
        ledge.cap { Self.hold($0, room, shelf) < 1 ? Self.deepest($0, room, shelf) : .infinity }
        shown.ledge = ledge
    }

    // The pointer went from a to b, in cat units, and brushes off what it goes through. Whether it also wakes the cat is
    // the cat's affair. `cat` is the top of the snow on the cat at x and of the cat under it.
    // `carried` says which columns the head has taken along, and where; `face` is the cheek's own snow.
    mutating func brush(from a: CGPoint, to b: CGPoint, seconds: CGFloat, shelf: SnowShelf? = nil,
                        carried: (moved: SnowPile.Carried, head: (CGFloat) -> Bool, face: (CGFloat) -> (top: CGFloat, floor: CGFloat)?)? = nil,
                        cat: (CGFloat) -> (top: CGFloat, floor: CGFloat)?) {
        guard !coat.isEmpty || !ledge.isEmpty || !cheek.isEmpty, seconds > 0, hypot(b.x - a.x, b.y - a.y) > 0.2 else { return }
        let lying = ledge
        func brushed(_ bed: inout SnowBed, _ move: CGAffineTransform, _ surface: (CGFloat) -> (top: CGFloat, floor: CGFloat)?) -> [(x: CGFloat, y: CGFloat, area: CGFloat)] {
            let back = move.inverted()
            return bed.brush(from: a.applying(back), to: b.applying(back), seconds: seconds, surface: surface).map {
                let p = CGPoint(x: $0.x, y: $0.y).applying(move)
                return (p.x, p.y, $0.area)
            }
        }
        var off = coat.brush(from: a, to: b, seconds: seconds) { carried?.head($0) == true ? nil : cat($0) }
        if let (moved, head, face) = carried {
            off += brushed(&coat, moved.head) { head($0) ? cat($0) : nil }
            if moved.shows > 0 { off += brushed(&cheek, moved.cheek, face) }
        }
        off += ledge.brush(from: a, to: b, seconds: seconds) { x in
            (shelf == nil ? CGFloat(CatGeometry.cornerY) : shelf!.top(x)).map { ($0 - lying.height(x), $0) }
        }
        guard !off.isEmpty else { return }
        shown = Shown(coat: coat, ledge: ledge, cheek: cheek)
        shownFor = 0
        let push = { (v: CGFloat) in min(max(v / seconds * 0.25, -110), 110) }
        for piece in off {
            loosened += piece.area
            guard loosened > Self.crumb else { continue }
            loosened = 0
            thrown += 1
            let seed = thrown * 7, r = { SnowPile.hash(seed + $0) }
            throwUp(Crumb(x: piece.x, y: piece.y, vx: push(b.x - a.x) + 50 * (r(1) - 0.5),
                          vy: -30 - 60 * r(2) + min(0, push(b.y - a.y)), r: 0.8 + 1.5 * r(3) * r(4)))
        }
    }

    // An ear flicks in its sleep: some of the snow around it jumps off, the rest goes along with the ear.
    mutating func twitch(_ ear: CGFloat, move: CGAffineTransform = .identity, _ pile: () -> SnowPile) {
        let side: CGFloat = abs(ear) <= 0.2 ? 0 : ear > 0 ? 1 : -1
        defer { flicked = side }
        guard side != 0, side != flicked, settles, !coat.isEmpty else { return }
        let pile = pile(), shows = pile.heights(coat), loose = pile.ear(side).loose
        let off = coat.loosen(loose.indices.map { shows[$0] >= 0.35 ? loose[$0] : 0 })
        guard off > 0 else { return }
        shown = Shown(coat: coat, ledge: ledge, cheek: cheek)
        shownFor = 0
        let from = loose.indices.filter { loose[$0] > 0.28 && shows[$0] >= 0.35 }, count = min(5, max(1, Int(off / 6)))
        guard !from.isEmpty else { return }
        for n in 0..<count {
            thrown += 1
            let seed = thrown * 7, u = { SnowPile.hash(seed + $0) }
            let i = from[Int((CGFloat(n) + u(0)) / CGFloat(count) * CGFloat(from.count))]
            let p = CGPoint(x: SnowPile.x(i), y: pile.floor[i]! - shows[i] * (0.55 + 0.45 * u(1))).applying(move)
            throwUp(Crumb(x: p.x, y: p.y, vx: side * (24 + 55 * u(2)),
                          vy: -25 - 45 * u(3), r: 0.9 + min(1.1, off / 20) * u(4), life: 0.42 + 0.22 * u(5)))
        }
    }

    // The head goes down and the cheek's snow slides off it: bit by bit, the lowest first.
    mutating func slide(_ moved: SnowPile.Carried, _ pile: () -> SnowPile) {
        let was = held
        held = moved.shows
        guard held < was, !cheek.isEmpty, shed == nil else { return }
        let bits = pile().cheekBits(cheek, moved)
        for (n, bit) in bits.enumerated() {
            let level = 1 - (CGFloat(n) + 0.5) / CGFloat(bits.count)
            guard let bit, held <= level, level < was else { continue }
            thrown += 1
            let seed = thrown * 7, u = { SnowPile.hash(seed + $0) }
            throwUp(Crumb(x: bit.at.x, y: bit.at.y, vx: -10 - 16 * u(1), vy: 14 + 24 * u(2), r: min(1.8, 0.6 + 0.4 * bit.depth) * (0.65 + 0.6 * u(3)),
                          life: 0.51, going: 0.32))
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

    mutating func cap(_ most: (CGFloat) -> CGFloat) {
        guard !isEmpty else { return }
        for i in heights.indices { heights[i] = min(heights[i], most(x(i))) }
        isEmpty = heights.allSatisfy { $0 == 0 }
    }

    // What is deeper than `to` sinks.
    mutating func lower(to: CGFloat, by: CGFloat) {
        guard !isEmpty else { return }
        for i in heights.indices where heights[i] > to { heights[i] = max(to, heights[i] - by) }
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

// Where snow lies on the cat's own perch, read from its drawing, so any perch works: on whatever has open sky above it,
// every level a heap of its own. What hangs there, cups, cords, knots and leaves, is passed over.
final class SnowShelf {
    private static let left = Int(ShelfSpec.area.minX), high: CGFloat = 20, scale: CGFloat = 4
    // A step between two levels, the widest thing that is passed over, and the least level stretch that bears snow.
    private static let step: CGFloat = 4, paw = 22, least = 12
    private let tops: [CGFloat?]
    private let holds: [CGFloat]
    private let pieces: [Int]

    init(_ spec: ShelfSpec) {
        // nil where there is nothing, 0 where it is painted from higher up.
        var top = Self.read(spec)
        let count = top.count
        func runs() -> [Range<Int>] {
            var all: [Range<Int>] = [], from = 0
            for i in 1...count {
                if i < count, let a = top[i - 1], let b = top[i], (a == 0) == (b == 0), abs(a - b) <= Self.step { continue }
                if top[from] != nil { all.append(from..<i) }
                from = i
            }
            return all
        }
        // A back wall has the board before it, whose top is the ledge.
        for run in runs() where top[run.lowerBound] == 0 && run.count > Self.paw {
            run.forEach { top[$0] = CGFloat(CatGeometry.cornerY) }
        }
        // A cord that comes down to something, and its knot and leaves: what it comes down to goes on behind them.
        func bridge() -> Bool {
            let solid = runs().filter { top[$0.lowerBound] != 0 }
            for (n, a) in solid.enumerated() {
                for b in solid[(n + 1)...] where b.lowerBound - a.upperBound <= Self.paw {
                    // Its foot can be a little wider than itself: from close by, where either side is nearly level.
                    let ends = a.suffix(4).reversed().flatMap { i in b.prefix(4).map { (i, $0) } }
                    let apart = { (i: Int, j: Int) in abs(top[i]! - top[j]!) + CGFloat(j - i) * 0.5 }
                    let (foot, next) = ends.min { apart($0.0, $0.1) < apart($1.0, $1.1) }!
                    let gap = foot + 1..<next, from = top[foot]!, to = top[next]!
                    guard a.upperBound < b.lowerBound, max(a.count, b.count) >= Self.least, abs(from - to) <= Self.step, gap.allSatisfy({ top[$0] != nil }),
                          gap.contains(where: { top[$0]! < min(from, to) - 10 }) else { continue }
                    for i in gap { top[i] = from + (to - from) * CGFloat(i - foot) / CGFloat(next - foot) }
                    return true
                }
            }
            return false
        }
        while bridge() {}

        var tops = [CGFloat?](repeating: nil, count: count), holds = [CGFloat](repeating: 0, count: count)
        var pieces = [Int](repeating: -1, count: count)
        for (n, run) in runs().enumerated() where top[run.lowerBound] != 0 {
            let last = run.upperBound - 1
            func mean(_ i: Int, _ reach: Int) -> CGFloat {
                let near = max(run.lowerBound, i - reach)...min(last, i + reach)
                return near.reduce(0) { $0 + top[$1]! } / CGFloat(near.count)
            }
            let flat = run.map { i -> CGFloat in
                let a = max(run.lowerBound, i - 3), b = min(last, i + 3)
                return 1 - ease(abs(top[b]! - top[a]!) / CGFloat(max(1, b - a)) - 0.55)
            }
            guard flat.filter({ $0 > 0.5 }).count >= Self.least else { continue }
            // Rounded off at an edge, but up against whatever rises there.
            func round(_ beside: Int, _ end: Int) -> CGFloat {
                guard top.indices.contains(beside), let y = top[beside] else { return 8 }
                return y < top[end]! ? 4 : 8
            }
            let before = round(run.lowerBound - 1, run.lowerBound), after = round(run.upperBound, last)
            for i in run {
                tops[i] = mean(i, 2)
                pieces[i] = n
                holds[i] = flat[i - run.lowerBound] * ease(CGFloat(i - run.lowerBound) / before) * ease(CGFloat(last - i) / after)
            }
        }
        self.tops = tops
        self.holds = holds
        self.pieces = pieces
    }

    static func read(_ spec: ShelfSpec) -> [CGFloat?] {
        let columns = CatGeometry.cornerX - left
        let width = columns * Int(scale), height = Int((ShelfSpec.board.maxY - high) * scale)
        var found = [CGFloat?](repeating: nil, count: columns)
        guard let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = c.data else { return found }
        c.translateBy(x: 0, y: CGFloat(height))
        c.scaleBy(x: scale, y: -scale)
        c.translateBy(x: -CGFloat(left), y: -high)
        ShelfRenderer.draw(in: c, spec)
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        for i in 0..<columns {
            let column = Int((CGFloat(i) + 0.5) * scale)
            if let row = (0..<height).first(where: { pixels[($0 * width + column) * 4 + 3] > 127 }) {
                found[i] = row == 0 ? 0 : high + CGFloat(row) / scale
            }
        }
        return found
    }

    private func index(_ x: CGFloat) -> Int? {
        let i = Int(x.rounded(.down)) - Self.left
        return tops.indices.contains(i) ? i : nil
    }

    func top(_ x: CGFloat) -> CGFloat? { index(x).flatMap { tops[$0] } }
    func hold(_ x: CGFloat) -> CGFloat { index(x).map { holds[$0] } ?? 0 }
    func piece(_ x: CGFloat) -> Int { index(x).map { pieces[$0] } ?? -1 }
}

// Where snow can lie on one sleeping cat, read from its own drawing, so any skin and any hat works.
final class SnowPile {
    static let left: CGFloat = 0, right: CGFloat = 170, step: CGFloat = 0.5
    static let count = Int((right - left) / step)
    static func x(_ i: Int) -> CGFloat { left + (CGFloat(i) + 0.5) * step }

    // The highest painted point in each column, nil where the cat isn't or hangs below the ledge.
    let floor: [CGFloat?]
    let onHead: [Bool]
    // The body's own top, also where the head hides it.
    private let body: [CGFloat?]
    // For a column of the head close to where it meets the back: the nearest one of the back.
    private let edge: [Int?]
    let longhair: Bool
    private let cheek: (floor: [CGFloat?], hold: [CGFloat])
    private let spec: SkinSpec
    private let hold: [CGFloat]
    // What is worn goes on past the coat's right end.
    private let overruns: Bool
    // The same at the very spot: none on the back of an ear.
    private let level: [CGFloat]
    private let facesBack: [Bool]
    // Which stretch of the outline a column is on: a new one starts where it drops sheer, as from a hat's bobble to the
    // back, and the snow on one side takes no notice of the other.
    private let part: [Int]
    private var kept: (coat: SnowBed, heights: [CGFloat])?
    private var keptParts: (coat: SnowBed, parts: Parts)?
    private var keptClumps: (coat: SnowBed, clumps: [Clump])?

    init(_ spec: SkinSpec) {
        self.spec = spec
        longhair = spec.isLonghair
        let (floor, onHead, body) = Self.outline(spec, ear: 0)
        self.floor = floor
        self.onHead = onHead
        self.body = body
        edge = onHead.indices.map { i in
            guard onHead[i] else { return nil }
            return (1...Self.tuck).lazy.flatMap { [i - $0, i + $0] }
                .first { floor.indices.contains($0) && floor[$0] != nil && !onHead[$0] }
        }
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
        level = hold
        overruns = (hold.lastIndex { $0 > 0.5 } ?? 0) + 11 >= Self.count
        if let first = hold.firstIndex(where: { $0 > 0 }), let last = hold.lastIndex(where: { $0 > 0.5 }) {
            for i in hold.indices {
                hold[i] *= ease(CGFloat(i - first) * Self.step / 10) * ease(CGFloat(last + 11 - i) / 28)
            }
        }
        self.hold = Self.blurred(hold.map { $0 }, radius: { _ in 4 }) { _, _ in true }
        cheek = Self.cheek(spec, beside: floor, self.hold)
        facesBack = edge.indices.map { [edge] i in
            guard let edge = edge[i] else { return false }
            let on = edge > i ? 4 : -4, a = i - on, b = on > 0 ? min(i + on, edge) : max(i + on, edge)
            guard floor.indices.contains(a), let a = floor[a], let b = floor[b] else { return false }
            return a < b
        }
    }

    // How many columns of the back's snow run on under the head: enough for the way the head goes.
    private static let tuck = 32

    static func asleep(ear: CGFloat) -> Pose {
        var pose = Pose.awake
        pose.alert = 0
        pose.eyeOpen = 0
        pose.tailMotion = 0
        pose.earTwitch = ear
        return pose
    }

    // Past the window's edge the rump hangs free, and can be snowed on some way below the ledge.
    private static let below: CGFloat = 22

    // The highest painted point in each column: of the body, and of the head alone. `turned` is laid over the cat first.
    static func tops(_ spec: SkinSpec, _ pose: Pose, turned: CGAffineTransform = .identity, scale: CGFloat = 4) -> (body: [CGFloat?], head: [CGFloat?]) {
        let top: CGFloat = -40
        let width = Int((Self.right - Self.left) * scale), height = Int((CGFloat(CatGeometry.cornerY) + below - top) * scale)
        var body = [CGFloat?](repeating: nil, count: Self.count), head = body
        if let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                             space: CGColorSpace(name: CGColorSpace.sRGB)!,
                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = c.data {
            c.translateBy(x: 0, y: CGFloat(height))
            c.scaleBy(x: scale, y: -scale)
            c.translateBy(x: -Self.left, y: -top)
            c.concatenate(turned)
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
                g.clear(CGRect(x: -400, y: -400, width: 1000, height: 1000))
            }, overHead: { _ in head = read() })
        }
        return (body, head)
    }

    private static func outline(_ spec: SkinSpec, ear: CGFloat) -> (floor: [CGFloat?], onHead: [Bool], body: [CGFloat?]) {
        let (body, head) = tops(spec, asleep(ear: ear)), ledge = CGFloat(CatGeometry.cornerY)
        let floor = body.indices.map { i -> CGFloat? in
            guard let y = [body[i], head[i]].compactMap({ $0 }).min(),
                  y < (Self.x(i) > CGFloat(CatGeometry.cornerX) ? ledge + below : ledge - 2) else { return nil }
            return y
        }
        return (floor, zip(body, head).map { b, h in (h ?? .infinity) <= (b ?? .infinity) }, body)
    }

    // The head turned until the slope of its far cheek is level.
    private static let leveled = CGAffineTransform(translationX: -CatRenderer.faceCenter.x, y: -CatRenderer.faceCenter.y)
        .concatenating(CGAffineTransform(rotationAngle: .pi / 4))
        .concatenating(CGAffineTransform(translationX: (left + right) / 2, y: CatRenderer.faceCenter.y))

    // Asleep the far ear lies over that cheek; with the head up it sticks out, and a little snow keeps to it. Seen turned,
    // it is the longest stretch that is neither steep, as the side of the ear is, nor snowed on from above already; of a
    // hood's long side only the foot.
    private static func cheek(_ spec: SkinSpec, beside main: [CGFloat?], _ taken: [CGFloat]) -> (floor: [CGFloat?], hold: [CGFloat]) {
        let floor = tops(spec, .awake, turned: leveled).head, reach = 6, ends: CGFloat = 10
        let up = CatRenderer.headMove(.awake, from: asleep(ear: 0), headroom: CGFloat(CatGeometry.topPadding), longhair: spec.isLonghair)
        let back = leveled.inverted().concatenating(up.inverted())
        var hold = floor.indices.map { i -> CGFloat in
            guard i >= reach, i + reach < count, let y = floor[i], let a = floor[i - reach], let b = floor[i + reach] else { return 0 }
            let p = CGPoint(x: x(i), y: y).applying(back), j = Int((p.x - left) / step)
            if main.indices.contains(j), taken[j] > 0.2, let own = main[j], abs(own - p.y) < 3 { return 0 }
            return 1 - ease((abs(a - b) / (CGFloat(2 * reach) * step) - 0.25) / 0.4)
        }
        var longest = 0..<0, start = 0
        for i in 0...count where i == count || hold[i] < 0.1 {
            if i - start > longest.count { longest = start..<i }
            start = i + 1
        }
        longest = longest.prefix(Int(18 / step))
        for i in hold.indices {
            hold[i] *= longest.contains(i) ? ease(CGFloat(i - longest.lowerBound) / ends) * ease(CGFloat(longest.upperBound - 1 - i) / ends) : 0
        }
        return (floor, hold)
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
        if overruns { for i in heights.indices.suffix(28) { heights[i] *= ease(CGFloat(Self.count - 1 - i) / 28) } }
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

    // Where the head has carried its snow, and its cheek's. That slides off on the way down: first it moves, then it thins.
    struct Carried {
        var head: CGAffineTransform
        var cheek: CGAffineTransform
        var shows: CGFloat
        // How far off that each column's spot of the outline is.
        var headFit: [CGVector]?
        var cheekFit: [CGVector]?

        // All of it in a row, to tell whether it has changed.
        var values: [CGFloat] {
            let moves = [head, cheek].flatMap { [$0.a, $0.b, $0.c, $0.d, $0.tx, $0.ty] }
            return moves + [shows] + ((headFit ?? []) + (cheekFit ?? [])).flatMap { [$0.dx, $0.dy] }
        }

        var isIdentity: Bool { head.isIdentity && shows == 0 }
    }

    func carried(_ pose: Pose, _ headroom: CGFloat) -> Carried {
        var moved = carried(steady: CatRenderer.steady(pose), headroom)
        let sway = CatRenderer.headSway(pose, headroom: headroom, spec: spec)
        moved.head = moved.head.concatenating(sway)
        moved.cheek = moved.cheek.concatenating(sway)
        return moved
    }

    // The same but for music and a guest's nudge, which move and turn the head as a whole.
    func carried(steady pose: Pose, _ headroom: CGFloat) -> Carried {
        let gaze = CatRenderer.headGaze(pose, headroom: headroom, longhair: longhair)
        var ahead = CGAffineTransform.identity, fits: (head: [CGVector], cheek: [CGVector])?
        if pose.alert > 0, let turns {
            let x = abs(gaze.x), y = abs(gaze.y), a = gaze.x < 0 ? turns.left : turns.right, b = gaze.y < 0 ? turns.up : turns.down
            let straight = pose.alert - x - y
            func mix(_ part: (Turn) -> [CGVector]) -> [CGVector] {
                let front = part(turns.ahead), across = part(a), upright = part(b)
                return front.indices.map { i in
                    let dx = straight * front[i].dx + x * across[i].dx + y * upright[i].dx
                    let dy = straight * front[i].dy + x * across[i].dy + y * upright[i].dy
                    return CGVector(dx: dx, dy: dy)
                }
            }
            ahead = CGAffineTransform(translationX: x * a.shift.dx + y * b.shift.dx, y: x * a.shift.dy + y * b.shift.dy)
            fits = (mix { $0.head }, mix { $0.cheek })
        }
        let move = { (rest: Pose) in
            CatRenderer.headMove(pose, from: rest, headroom: headroom, longhair: self.longhair).concatenating(ahead)
        }
        let down = min(1, max(0, (1 - pose.alert) * 2)), slid = CGAffineTransform(translationX: -3 * down * down, y: 6 * down * down)
        return Carried(head: move(Self.asleep(ear: 0)), cheek: Self.leveled.inverted().concatenating(move(.awake)).concatenating(slid),
                       shows: ease((pose.alert - 0.5) / 0.23), headFit: fits?.head, cheekFit: fits?.cheek)
    }

    // What a cat wears on its head may sit otherwise once it is up, and a hood goes further than the head when the cat looks
    // round. The snow keeps to it: how far it all goes at a full look each way, and how far off that each spot still is.
    private struct Turn {
        var shift = CGVector.zero
        var head: [CGVector]
        var cheek: [CGVector]
    }

    private lazy var turns: (ahead: Turn, left: Turn, right: Turn, up: Turn, down: Turn)? = {
        guard spec.accessories.contains(where: { $0.mark.part == .head }) else { return nil }
        let headroom = CGFloat(CatGeometry.topPadding), scale: CGFloat = 2
        let up = CatRenderer.headMove(.awake, from: Self.asleep(ear: 0), headroom: headroom, longhair: longhair), face = Self.leveled.inverted()
        // Every spot that holds snow, where it is on a cat that is up and looks straight ahead.
        func spots(_ floor: [CGFloat?], _ holds: [CGFloat], _ move: CGAffineTransform) -> [CGPoint?] {
            floor.indices.map { i in floor[i].flatMap { holds[i] > 0.05 ? CGPoint(x: Self.x(i), y: $0).applying(move) : nil } }
        }
        var even = SnowBed.coat
        for i in 0..<Self.count { even.land(Self.x(i), 40) { _ in 4 } }
        let onTop = spots(floor, zip(heights(even), onHead).map { $1 ? $0 : 0 }, up), onCheek = spots(cheek.floor, cheek.hold, face), rest = Self.tops(spec, .awake, scale: scale).head

        // From each of them to the nearest point of the outline, in the columns' own directions.
        func fit(_ spots: [CGPoint?], _ outline: [CGFloat?], _ shift: CGVector, _ move: CGAffineTransform) -> [CGVector] {
            let reach = 10, back = CGAffineTransform(a: move.a, b: move.b, c: move.c, d: move.d, tx: 0, ty: 0).inverted()
            var off = spots.map { spot -> CGVector? in
                guard let spot else { return nil }
                let p = CGPoint(x: spot.x + shift.dx, y: spot.y + shift.dy), middle = Int((p.x - Self.left) / Self.step)
                var best: CGVector?
                for j in middle - reach..<middle + reach where outline.indices.contains(j) && outline.indices.contains(j + 1) {
                    guard let a = outline[j], let b = outline[j + 1] else { continue }
                    let dx = Self.step, dy = b - a, x = p.x - Self.x(j), y = p.y - a
                    let t = min(1, max(0, (x * dx + y * dy) / (dx * dx + dy * dy))), way = CGVector(dx: t * dx - x, dy: t * dy - y)
                    if hypot(way.dx, way.dy) < best.map({ hypot($0.dx, $0.dy) }) ?? 5 { best = way }
                }
                return best.map { let q = CGPoint(x: $0.dx, y: $0.dy).applying(back); return CGVector(dx: q.x, dy: q.y) }
            }
            let found = off
            for i in off.indices.dropFirst() { off[i] = off[i] ?? off[i - 1] }
            for i in off.indices.dropLast().reversed() { off[i] = off[i] ?? off[i + 1] }
            let smooth = { (part: (CGVector) -> CGFloat) in Self.blurred(off.map { $0.map(part) ?? 0 }, radius: { _ in 1.5 }) { _, _ in true } }
            var fit = zip(smooth(\.dx), smooth(\.dy)).map { CGVector(dx: $0, dy: $1) }
            // A small heap moves as one: spot by spot it would be bent out of shape.
            var start = 0
            while start < spots.count {
                let end = spots[start...].firstIndex { ($0 == nil) != (spots[start] == nil) } ?? spots.count
                let ways = found[start..<end].compactMap { $0 }
                if spots[start] != nil, end - start < 40, !ways.isEmpty {
                    let dx = ways.map(\.dx).sorted()[ways.count / 2], dy = ways.map(\.dy).sorted()[ways.count / 2]
                    for i in start..<end { fit[i] = CGVector(dx: dx, dy: dy) }
                }
                start = end
            }
            return fit
        }
        func turn(_ x: CGFloat, _ y: CGFloat) -> Turn {
            var pose = Pose.awake
            pose.cursor.x += x
            pose.cursor.y += y
            let gaze = CatRenderer.headGaze(pose, headroom: headroom, longhair: longhair), full = max(abs(gaze.x), abs(gaze.y))
            let back = CatRenderer.headMove(pose, from: .awake, headroom: headroom, longhair: longhair).inverted()
            let now = Self.tops(spec, pose, turned: back, scale: scale).head
            var best = (shift: CGVector.zero, off: CGFloat.infinity)
            for n in (-12...12).sorted(by: { abs($0) < abs($1) }) {
                let apart = onTop.compactMap { spot -> CGFloat? in
                    guard let spot, case let i = Int((spot.x - Self.left) / Self.step), rest.indices.contains(i), now.indices.contains(i + n),
                          let a = rest[i], let b = now[i + n] else { return nil }
                    return b - a
                }.sorted()
                guard !apart.isEmpty else { continue }
                let down = apart[apart.count / 2], off = apart.map { min(4, abs($0 - down)) }.reduce(0, +) / CGFloat(apart.count)
                if off < best.off * 0.95 { best = (CGVector(dx: CGFloat(n) * Self.step, dy: down), off) }
            }
            return Turn(shift: CGVector(dx: best.shift.dx / full, dy: best.shift.dy / full),
                        head: fit(onTop, now, best.shift, up), cheek: fit(onCheek, now, best.shift, face))
        }
        return (Turn(head: fit(onTop, rest, .zero, up), cheek: fit(onCheek, rest, .zero, face)),
                turn(-300, 0), turn(300, 0), turn(0, -300), turn(0, 300))
    }()

    // What lies on the back, which runs on a little way under the head, and what lies on the head.
    struct Parts {
        var ground: [CGFloat?]
        var back: [CGFloat]
        var head: [CGFloat]
    }

    // The back's goes by the back alone: the head moves in front of it, and must not have it rise and fall.
    func parted(_ floor: [CGFloat?], _ heights: [CGFloat]) -> Parts {
        var parts = Parts(ground: floor, back: heights, head: heights)
        for i in heights.indices {
            guard onHead[i] else { parts.head[i] = 0; continue }
            guard let edge = edge[i], floor[i] != nil, let under = body[i] else { parts.back[i] = 0; continue }
            let far = CGFloat(abs(edge - i)) * Self.step
            parts.ground[i] = under
            parts.back[i] = heights[edge] * (1 - ease((far - 12) / 4))
            parts.head[i] *= ease((far - 6) / 6) * (facesBack[i] ? level[i] : 1)
        }
        return parts
    }

    private func parts(_ coat: SnowBed) -> Parts {
        if let keptParts, keptParts.coat == coat { return keptParts.parts }
        let parts = parted(floor, heights(coat))
        keptParts = (coat, parts)
        return parts
    }

    func cheekHeights(_ bed: SnowBed) -> [CGFloat] {
        bed.heights.indices.map { i in
            let depth = bed.heights[i] * cheek.hold[i]
            return max(0, depth + Self.relief[i] * min(1, depth / 4))
        }
    }

    // What a flake comes down on: how high up that is now, and the column it belongs to.
    struct Spot {
        var y: CGFloat
        var column: CGFloat
        var cheek = false
    }

    // The top of the snow, or of the cat, at x, wherever the head is.
    func place(_ x: CGFloat, _ snow: Snow.Shown, _ moved: Carried) -> Spot? {
        let parts = parts(snow.coat), i = Int((x - Self.left) / Self.step)
        var best: Spot?
        func meet(_ y: CGFloat, _ column: CGFloat, cheek: Bool = false) {
            if y < best?.y ?? .infinity { best = Spot(y: y, column: column, cheek: cheek) }
        }
        if floor.indices.contains(i), let y = onHead[i] ? body[i] : floor[i] { meet(y - parts.back[i], x) }
        if moved.head.isIdentity {
            if floor.indices.contains(i), onHead[i], let y = floor[i] { meet(y - parts.head[i], x) }
        } else {
            for i in floor.indices where onHead[i] {
                guard let y = floor[i] else { continue }
                let fit = moved.headFit?[i] ?? .zero, p = CGPoint(x: Self.x(i) + fit.dx, y: y + fit.dy - parts.head[i]).applying(moved.head)
                if abs(p.x - x) <= Self.step { meet(p.y, Self.x(i)) }
            }
        }
        if moved.shows > 0 {
            let heights = cheekHeights(snow.cheek)
            for i in cheek.floor.indices where cheek.hold[i] > 0 {
                guard let y = cheek.floor[i] else { continue }
                let fit = moved.cheekFit?[i] ?? .zero, p = CGPoint(x: Self.x(i) + fit.dx, y: y + fit.dy - heights[i]).applying(moved.cheek)
                if abs(p.x - x) <= Self.step { meet(p.y, Self.x(i), cheek: true) }
            }
        }
        return best
    }

    func surface(_ x: CGFloat, _ coat: SnowBed) -> CGFloat? {
        let i = Int((x - Self.left) / Self.step)
        guard floor.indices.contains(i), let y = floor[i] else { return nil }
        return y - heights(coat)[i]
    }

    func isHead(_ x: CGFloat) -> Bool {
        let i = Int((x - Self.left) / Self.step)
        return onHead.indices.contains(i) && onHead[i]
    }

    // The snow lying on the cat at x: its top and the fur under it.
    func lying(_ x: CGFloat, _ coat: SnowBed) -> (top: CGFloat, floor: CGFloat)? {
        let i = Int((x - Self.left) / Self.step)
        guard floor.indices.contains(i), let y = floor[i] else { return nil }
        return (y - heights(coat)[i], y)
    }

    // The same of the cheek, in its own columns.
    func lyingOnCheek(_ x: CGFloat, _ bed: SnowBed) -> (top: CGFloat, floor: CGFloat)? {
        let i = Int((x - Self.left) / Self.step)
        guard cheek.hold.indices.contains(i), cheek.hold[i] > 0, let y = cheek.floor[i] else { return nil }
        return (y - cheekHeights(bed)[i], y)
    }

    func drawCheek(_ bed: SnowBed, _ moved: Carried, by left: (Int) -> CGFloat = { _ in 1 }, _ draw: ([CGFloat?], [CGFloat]) -> Void) {
        guard !bed.isEmpty, moved.shows > 0 else { return }
        let heights = cheekHeights(bed)
        draw(cheek.floor, heights.indices.map { heights[$0] * moved.shows * left($0) })
    }

    // The cheek's snow in short stretches from the bottom up, where each now is and how deep; nil where there is next to none.
    func cheekBits(_ bed: SnowBed, _ moved: Carried) -> [(at: CGPoint, depth: CGFloat)?] {
        let heights = cheekHeights(bed), on = cheek.hold.indices.filter { cheek.hold[$0] > 0 }
        return stride(from: 0, to: on.count, by: 7).map { start -> (at: CGPoint, depth: CGFloat)? in
            let stretch = on[start..<min(start + 7, on.count)]
            var all: CGFloat = 0, x: CGFloat = 0, y: CGFloat = 0
            for i in stretch {
                let middle = (cheek.floor[i] ?? 0) - heights[i] / 2
                all += heights[i]
                x += heights[i] * Self.x(i)
                y += heights[i] * middle
            }
            let depth = all / CGFloat(stretch.count)
            return depth > 0.35 ? (CGPoint(x: x / all, y: y / all).applying(moved.cheek), depth) : nil
        }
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
    var burdens: Bool
    // The cat's own perch, when the ledge is that.
    var shelf: SnowShelf?
    // The highest a shaken clump flies above the cat's box.
    static let rise: CGFloat = 46

    init?(_ snow: Snow, room: CGFloat, shelf: SnowShelf? = nil) {
        self.snow = snow.shown
        self.shelf = shelf
        burdens = snow.burdens
        shed = snow.shed
        crumbs = snow.crumbs
        reach = min(max(room, 0), -Snowfall.left)
        if snow.shown.coat.isEmpty && snow.shown.ledge.isEmpty && snow.shown.cheek.isEmpty && shed == nil && crumbs.isEmpty { return nil }
    }

    static func == (a: SnowScene, b: SnowScene) -> Bool {
        a.snow == b.snow && a.shed == b.shed && a.crumbs == b.crumbs && a.reach == b.reach && a.burdens == b.burdens && a.shelf === b.shelf
    }
}

enum SnowRenderer {
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    private static func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
        Argb(255 * a, CGFloat(hex >> 16 & 255), CGFloat(hex >> 8 & 255), CGFloat(hex & 255)).cg
    }
    // Snow along a line of points: how high it lies at each and how far it reaches down over what bears it. Rim and
    // shade go by the depth at that very spot, so that nothing changes but where snow has come down.
    private typealias Spot = (x: CGFloat, floor: CGFloat, height: CGFloat, over: CGFloat)

    private static func paint(_ g: CGContext, _ snow: [Spot], rimBelow: Bool) {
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

    // Stretches of snow that go together.
    private struct Heap {
        var runs: [[Spot]]
        var move = CGAffineTransform.identity
        var rimBelow = true

        // What it covers, rims and all.
        var area: CGRect {
            runs.joined().reduce(CGRect.null) { all, s in
                all.union(CGRect(x: s.x, y: s.floor - s.height, width: 0, height: s.height + s.over))
            }.insetBy(dx: -2, dy: -2).applying(move)
        }
    }

    private static func paint(_ g: CGContext, _ heaps: [Heap]) {
        for heap in heaps {
            g.saveGState()
            g.concatenate(heap.move)
            heap.runs.forEach { paint(g, $0, rimBelow: heap.rimBelow) }
            g.restoreGState()
        }
    }

    // From a kept picture where there are `layers`: between two landings the cat is redrawn many times, its snow is not.
    private static func draw(_ part: CatRenderer.Layers.Part, in g: CGContext, _ layers: CatRenderer.Layers?, key: @autoclosure () -> CatRenderer.Layers.Key,
                             moved: CGAffineTransform = .identity, _ heaps: () -> [Heap]) {
        guard let layers else { return paint(g, heaps()) }
        layers.draw(part, in: g, key: key(), headroom: 0, moved: moved, area: {
            let all = heaps().reduce(CGRect.null) { $0.union($1.area) }
            return all.isNull ? CGRect(x: 0, y: 0, width: 1, height: 1) : all
        }()) { paint($0, heaps()) }
    }

    // The window's top edge, behind the cat and whoever walks there.
    static func drawLedge(in g: CGContext, _ scene: SnowScene, layers: CatRenderer.Layers? = nil) {
        let ledge = scene.snow.ledge
        guard !ledge.isEmpty else { return }
        draw(.snowOnLedge, in: g, layers, key: .init(values: ledge.heights, shelf: scene.shelf)) {
            [Heap(runs: ledgeRuns(ledge, scene.shelf), rimBelow: false)]
        }
    }

    private static func ledgeRuns(_ ledge: SnowBed, _ shelf: SnowShelf?) -> [[Spot]] {
        guard let shelf else { return [ledge.heights.indices.map { (ledge.x($0), CGFloat(CatGeometry.cornerY), ledge.heights[$0], 0) }] }
        let on = ledge.heights.indices.filter { shelf.top(ledge.x($0)) != nil }
        return Set(on.map { shelf.piece(ledge.x($0)) }).map { piece in
            on.filter { shelf.piece(ledge.x($0)) == piece }.map { i in
                let x = ledge.x(i)
                return (x, shelf.top(x)!, min(ledge.heights[i], Snow.ledgeFull * 1.4 * shelf.hold(x)), 0)
            }
        }
    }

    private static func coatRuns(_ floor: [CGFloat?], _ heights: [CGFloat], _ fit: [CGVector]? = nil) -> [[Spot]] {
        var runs: [[Spot]] = [], run: [Int] = []
        func flush() {
            if run.count > 4 {
                runs.append(run.map { i in
                    let fit = fit?[i] ?? .zero
                    return (SnowPile.x(i) + fit.dx, floor[i]! + fit.dy, heights[i], SnowPile.over(i, heights[i]))
                })
            }
            run = []
        }
        for i in heights.indices {
            guard heights[i] > 0.05, let y = floor[i] else { flush(); continue }
            if let last = run.last, abs(floor[last]! - y) > 9 { flush() }
            run.append(i)
        }
        flush()
        return runs
    }

    // The cat with whatever lies on it. While the coat comes off, the head carries its own share as it lifts and shakes.
    static func drawCat(in g: CGContext, pose: Pose, spec: SkinSpec, headroom: CGFloat, layers: CatRenderer.Layers?,
                        _ snow: (scene: SnowScene, pile: SnowPile)?) {
        guard let (scene, pile) = snow, !scene.snow.coat.isEmpty || !scene.snow.cheek.isEmpty || scene.shed != nil else {
            CatRenderer.draw(in: g, pose: pose, spec: spec, headroom: headroom, layers: layers)
            return
        }
        func onHead(_ floor: [CGFloat?], _ heights: [CGFloat], _ cheek: SnowBed, _ moved: SnowPile.Carried,
                    by left: (Int) -> CGFloat = { _ in 1 }) -> [Heap] {
            var heaps = [Heap(runs: coatRuns(floor, heights, moved.headFit), move: moved.head)]
            pile.drawCheek(cheek, moved, by: left) { heaps.append(Heap(runs: coatRuns($0, $1, moved.cheekFit), move: moved.cheek)) }
            return heaps
        }
        guard let shed = scene.shed else {
            let coat = scene.snow.coat, cheek = scene.snow.cheek
            lazy var flicked = pile.flicked(pile.heights(coat), pose.earTwitch)
            lazy var parts = pile.parted(flicked.floor, flicked.heights)
            let moved = layers == nil ? pile.carried(pose, headroom) : pile.carried(steady: CatRenderer.steady(pose), headroom)
            let sway = layers == nil ? .identity : CatRenderer.headSway(pose, headroom: headroom, spec: spec)
            CatRenderer.draw(in: g, pose: pose, spec: spec, headroom: headroom, layers: layers, overBody: { g in
                draw(.snowOnBack, in: g, layers, key: .init(values: coat.heights + [pose.earTwitch])) {
                    [Heap(runs: coatRuns(parts.ground, parts.back))]
                }
            }, overHead: { g in
                draw(.snowOnHead, in: g, layers, key: .init(values: coat.heights + cheek.heights + [pose.earTwitch] + moved.values), moved: sway) {
                    onHead(flicked.floor, parts.head, cheek, moved)
                }
            })
            return
        }
        let left = { (i: Int) in
            shed.shakes ? 1 - ease((shed.age - pile.letGo[i]) / 0.13)
                        : 1 - ease(shed.age / shed.seconds * 1.3 - 0.3 * SnowPile.hash(i / 14))
        }
        let whole = pile.heights(shed.coat).enumerated().map { $1 * left($0) }, moved = pile.carried(pose, headroom)
        CatRenderer.draw(in: g, pose: pose, spec: spec, headroom: headroom, layers: layers, overBody: { g in
            paint(g, [Heap(runs: coatRuns(pile.floor, whole.indices.map { pile.onHead[$0] ? 0 : whole[$0] }))])
        }, overHead: { g in
            paint(g, onHead(pile.floor, whole.indices.map { pile.onHead[$0] ? whole[$0] : 0 }, shed.cheek, moved, by: left))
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
    mutating func advance(now: TimeInterval, perSecond: CGFloat, top: CGFloat, fall: Snowfall = .window, inFront passing: CGFloat = Flake.inFront,
                          surface: (CGFloat) -> (y: CGFloat, ground: Flake.Ground)) -> [Flake] {
        let dt = min(max(CGFloat(now - (last ?? now)), 0), 0.3)
        last = now
        due = perSecond > 0 ? due + dt * perSecond * fall.width / Snowfall.window.width : 0
        var born: [Flake] = []
        while due >= 1 {
            due -= 1
            var x = pick(fall.left...Snowfall.right)
            while pick(0...1) > fall.density(x) { x = pick(fall.left...Snowfall.right) }
            let size = pick(0...1), inFront = pick(0...1) < passing, sway = pick(2...6), phase = pick(0...2 * .pi)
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

    // For `by` seconds nobody saw it, and it stood still.
    mutating func shift(by: TimeInterval) {
        for i in air.indices { air[i].born += by }
        last = last.map { $0 + by }
    }
}
