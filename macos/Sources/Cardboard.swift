import CoreGraphics
import Foundation

// 多订了 (Overordered): a cardboard box the cat bites. A port of the browser reference in
// encounters/cardboard/reference (score.js: the authored scenes; hybrid.js: the one desk interaction), checked against
// its golden.json. Cat-local units, y down, the window's lip at y = 72; times in seconds.
enum CardboardScore {
    static let base: CGFloat = 72, rim: CGFloat = 48, pitch: CGFloat = 27, home: CGFloat = -53, contact: CGFloat = 44
    static let out: CGFloat = 10_000

    static func clamp(_ x: CGFloat, _ a: CGFloat = 0, _ b: CGFloat = 1) -> CGFloat { max(a, min(x, b)) }
    static func mix(_ a: CGFloat, _ b: CGFloat, _ u: CGFloat) -> CGFloat { a + (b - a) * u }
    static func u(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { clamp((t - a) / (b - a)) }
    static func s(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { let x = u(t, a, b); return x * x * (3 - 2 * x) }
    static func gate(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
        s(t, a, b) * (1 - s(t, c, d))
    }
    static func peak(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat, _ c: CGFloat) -> CGFloat { gate(t, a, b, b, c) }
    static func damp(_ t: CGFloat, _ k: CGFloat, _ f: CGFloat, _ delay: CGFloat = 0) -> CGFloat {
        t < delay ? 0 : sin((t - delay) * f) * exp(-(t - delay) * k)
    }
    static func lead(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat { 1 - pow(1 - u(t, a, b), 3) }
    static func rad(_ a: CGFloat) -> CGFloat { a * .pi / 180 }
    static func smooth(_ t: CGFloat, _ list: [(CGFloat, CGFloat)]) -> CGFloat {
        var (p, v) = list[0]
        for (q, y) in list.dropFirst() {
            if t <= q { return mix(v, y, s(t, p, q)) }
            p = q
            v = y
        }
        return v
    }

    // mulberry32, as the reference draws its plan.
    struct Random {
        var seed: UInt32
        mutating func next() -> CGFloat {
            seed = seed &+ 0x6D2B_79F5
            var a = seed
            a = (a ^ (a >> 15)) &* (a | 1)
            a ^= a &+ ((a ^ (a >> 7)) &* (a | 61))
            return CGFloat(a ^ (a >> 14)) / 4_294_967_296
        }
    }

    struct Plan {
        struct Manual { var j: Int; var z: CGFloat; var x: CGFloat; var y: CGFloat }
        var seed = 17
        var bites: [CGFloat] = []
        var first: CGFloat = 0, free: CGFloat = 0, stop: CGFloat = 0, hint: CGFloat = 0, wake: CGFloat = 0
        var lagger = 0
        var order: [Int] = []
        // Keyed by paper id: 0...2 for the three-cell box, -3...2 for the six.
        var foldTimes: [Int: CGFloat] = [:], copy: [Int: CGFloat] = [:], answer: [Int: CGFloat] = [:]
        var again: CGFloat = 0, fold: CGFloat = 0, close: CGFloat = 0, exit: CGFloat = 0, duration: CGFloat = 0
        var mode = 0
        var spitAt: CGFloat?
        var manual: Manual?

        func foldTime(_ i: Int) -> CGFloat { foldTimes[i] ?? .nan }
        func copyTime(_ i: Int) -> CGFloat { copy[i] ?? .nan }
        func answerTime(_ i: Int) -> CGFloat { answer[i] ?? .nan }
    }

    static func plan(_ seed: Int = 17) -> Plan {
        var r = Random(seed: UInt32(truncatingIfNeeded: seed))
        var p = Plan()
        p.seed = seed
        let first = 3.48 + r.next() * 0.16
        p.first = first
        p.bites = [first, first + 0.85 + 0.26 * r.next()]
        p.bites.append(p.bites[1] + 1.35 + 0.55 * r.next())
        p.free = p.bites[2] + 0.66
        p.stop = p.free + 0.78
        p.hint = p.stop + 0.68
        p.wake = p.hint + 0.79
        p.mode = seed % 3
        p.lagger = [0, 2, 1][p.mode]
        p.order = [2, 1, 0].filter { $0 != p.lagger } + [p.lagger]
        for i in 0..<3 {
            let n = p.order.firstIndex(of: i)!
            p.foldTimes[i] = p.wake + [0, 0.44, 0.94 + 0.26 * r.next()][n]
            p.copy[i] = p.wake + 2.43 + CGFloat(n) * 0.117
            p.answer[i] = p.wake + 4.01 + [0.03, p.mode == 1 ? 0.27 : 0.09, 0.56 + r.next() * 0.32][n]
        }
        p.again = p.answer[p.lagger]! + 0.69
        p.fold = p.again + 2.14
        p.close = p.fold + 1.26
        p.exit = p.close + 1.22
        p.duration = ((p.exit + 2.51) * 30).rounded(.up) / 30
        return p
    }

    struct Box: Equatable {
        var x: CGFloat = 0, y: CGFloat = 0, a: CGFloat = 0, flap: CGFloat = 0, recoil: CGFloat = 0
        var dent: CGFloat = 0, pressure: CGFloat = 0, column = 0, wing: CGFloat = 0
        // Extra length to the left, for boxes longer than three cells, and how far the left lid wing still sticks out.
        var extra: CGFloat = 0, leftWing: CGFloat = 1
    }

    static func boxAt(_ t: CGFloat, _ p: Plan) -> Box {
        var x = mix(-238, home, lead(t, 0.15, 1.13)) + 4 * damp(t - 1, 5.8, 14)
        x += -5 * peak(t, 1.66, 1.95, 2.21) + 19 * s(t, 1.99, 2.33) + (contact - pitch - home - 19) * s(t, 2.40, 2.94)
            + 2.2 * damp(t - 2.94, 7, 17)
        var y = -3.8 * peak(t, 0.69, 0.91, 1.08) - 2.2 * peak(t, 1.08, 1.18, 1.31) - 3.1 * peak(t, 2, 2.16, 2.32)
            - 6.6 * peak(t, 2.39, 2.63, 2.92)
        var a = -4.8 * gate(t, 0.43, 0.72, 0.9, 1.08) + 1.2 * damp(t - 1.08, 5, 17) + 2.2 * peak(t, 1.99, 2.13, 2.32)
            - 4.3 * peak(t, 2.38, 2.65, 2.91)
        let flap = gate(t, 1.1, 1.57, p.close - 0.28, p.close + 0.04)
        var recoil = damp(t - 1.54, 4.8, 13)
        var dent: CGFloat = 0, pressure: CGFloat = 0, column = 0
        let wing = -0.82 * peak(t, 1.76, 1.94, 2.075) + 0.59 * peak(t, 1.99, 2.12, 2.31) - 1.16 * peak(t, 2.14, 2.36, 2.49)
            + 0.69 * peak(t, 2.4, 2.64, 2.9) + 0.47 * damp(t - 2.94, 6, 18)
        for j in 0..<3 {
            let z = t - p.bites[j]
            x += j < 2 ? 9 * s(z, 0.04, 0.26) + 18 * s(z, 0.17, 0.55) + 2.6 * damp(z - 0.55, 8, 19)
                : 8 * s(z, 0.04, 0.25) + 3.5 * peak(z, 0.25, 0.41, 0.58)
            if z > -0.4 && z < 0.66 {
                column = 2 - j
                let last = j == 2
                dent = 1.5 * peak(z, -0.065, 0.045, 0.16) + 0.6 * gate(z, 0.01, 0.09, last ? 0.53 : 0.16, last ? 0.63 : 0.26)
                pressure = gate(z, -0.07, 0.02, last ? 0.55 : 0.185, last ? 0.62 : 0.29)
            }
            recoil += 0.55 * damp(z - 0.04, 6, 22)
        }
        let jolt = t - p.free
        x += (home - (contact + pitch + 8)) * s(jolt, 0, 0.73) - 4.7 * damp(jolt - 0.73, 5.4, 16)
        y += -6 * peak(jolt, 0.075, 0.29, 0.53) - 1.3 * peak(jolt, 0.53, 0.59, 0.7)
        a += -7.2 * peak(jolt, 0.02, 0.21, 0.51) + 2.4 * damp(jolt - 0.51, 7.5, 19)
        recoil += 0.7 * damp(jolt - 0.53, 5, 18)
        for i in p.answer.keys.sorted() { recoil += 0.3 * damp(t - p.answer[i]!, 8, 24) }
        recoil += -0.65 * damp(t - p.close, 7, 19)
        x += 4 * peak(t, p.exit - 0.33, p.exit - 0.02, p.exit + 0.26) - 189 * pow(u(t, p.exit, p.exit + 1.05), 1.6)
        y += -3 * peak(t, p.exit + 0.09, p.exit + 0.31, p.exit + 0.5)
        a += -3.9 * peak(t, p.exit + 0.09, p.exit + 0.31, p.exit + 0.5)
        return Box(x: x, y: y, a: a, flap: flap, recoil: recoil, dent: dent, pressure: pressure, column: column, wing: wing)
    }

    struct Cat {
        var pose: Pose
        var head: StockHead
        var nudge: HeadNudge
        var tailBrace: CGFloat
        // The two fangs' three corners each, in front of the paper's lip.
        var fangs: [[CGPoint]]
        var lock: CGFloat
    }

    static func catAt(_ t: CGFloat, _ p: Plan, _ b: Box, longhair: Bool) -> Cat {
        let first = p.first, free = p.free, stop = p.stop, wake = p.wake, hint = p.hint, fold = p.fold, close = p.close
        let again = p.again, exit = p.exit
        _ = first
        let rev = gate(t, 0.72, 1.49, exit + 0.8, exit + 2.32)
        var c = Pose(cursor: CGPoint(x: -60, y: 56))
        c.alert = rev
        let inspect = gate(t, 1.17, 1.71, 1.98, 2.32)
        let advance = gate(t, 2.22, 2.98, free + 0.1, stop + 0.14)
        let peek = gate(t, stop + 0.1, stop + 0.65, wake - 0.17, wake + 0.21)
        let surprise = gate(t, wake + 0.02, wake + 0.29, wake + 1.12, wake + 1.98)
        let shock = gate(t, again + 0.17, again + 0.39, again + 1.32, fold + 0.19)
        let check = gate(t, fold + 0.12, fold + 0.43, close + 0.11, close + 0.46)
        let secondLook = gate(t, close + 0.25, close + 0.44, exit + 0.04, exit + 0.32)
        let read = gate(t, wake + 2, wake + 2.31, wake + 3.21, wake + 3.65)
        let lookAtUs = gate(t, again + 0.72, again + 1.01, fold + 0.05, fold + 0.25)
        var hunt = inspect * 0.32 + surprise * 0.8 + 0.35 * read + shock * 0.99 + 0.28 * check + 0.61 * secondLook
            + 0.4 * peak(t, hint + 0.065, hint + 0.22, hint + 0.49)
        hunt += gate(t, 1.94, 2.31, 2.87, 3.18) * 0.49 + gate(t, free - 0.04, free + 0.1, stop - 0.45, stop + 0.03) * 0.88
        var body = 0.68 * advance + 0.12 * inspect + 0.12 * peek + 0.51 * surprise + 0.13 * read + 0.61 * shock
            + 0.2 * secondLook
        var stretch = -2.8 * inspect - 5.7 * advance - 4 * peek - 1.4 * surprise - 1.1 * read - 2 * check
        var down = -6.2 * advance + 1.3 * inspect + 3.8 * peek - 1.9 * surprise + 2.4 * check - 0.87 * shock
        var tilt = 2.9 * inspect - 4.1 * peek - 5.4 * surprise - 14.4 * read + 2.3 * check + 6 * secondLook
        var eye = smooth(t, [(0, 0), (0.7, 0), (0.97, 0.27), (1.12, 0.25), (1.4, 0.86), (1.67, 1), (exit + 0.9, 1),
                             (exit + 1.69, 0.57), (exit + 2.25, 0)])
        var squint: CGFloat = 0, tw: CGFloat = 0, blink: CGFloat = 0, lock: CGFloat = 0
        var tx: CGFloat = 0, ty: CGFloat = 0, angle: CGFloat = 0
        for (at, sign) in [(0.47, -1.0), (0.74, -1), (1.57, 1), (free + 0.34, -1), (hint + 0.14, 1), (wake + 1.44, -1),
                           (again + 0.18, 1), (fold + 0.82, -1), (exit + 0.26, -1)] as [(CGFloat, CGFloat)] {
            tw += sign * peak(t, at, at + 0.064, at + 0.153)
        }
        for q in [1.88, p.bites[1] + 0.58, stop - 0.06, wake + 1.85, wake + 3.55, fold + 0.49, exit + 0.36] as [CGFloat] {
            blink += gate(t, q - 0.059, q + 0.004, q + 0.048, q + 0.159)
        }
        var targetX = mix(b.x + 26, 46, advance)
        var targetY = 56 - 30 * gate(t, wake, wake + 1.42, fold, fold + 0.15)
        targetX = mix(targetX, b.x + pitch * (0.25 + 0.6 * cos(2.8 * (t - wake))), gate(t, stop, stop + 0.28, exit - 0.42, exit))
        targetX = mix(targetX, 56, lookAtUs)
        targetY = mix(targetY, 40, lookAtUs)
        c.cursor = CGPoint(x: mix(targetX, 8, advance), y: mix(targetY, 91, advance))
        var chompPulse: CGFloat = 0, ear: CGFloat = 0
        for j in 0..<3 {
            let z = p.manual.map { j == $0.j ? $0.z : -15 } ?? t - p.bites[j]
            let last = j == 2 && p.manual == nil
            let approach = gate(z, -0.365, -0.16, last ? 0.535 : 0.213, last ? 0.694 : 0.397)
            let pinch = gate(z, -0.048, 0.017, last ? 0.508 : 0.16, last ? 0.624 : 0.285)
            let grin = gate(z, -0.273, -0.127, last ? 0.515 : 0.206, last ? 0.61 : 0.287)
            let tipX = p.manual?.x ?? b.x + pitch * CGFloat(1 - j), tipY = p.manual?.y ?? rim + 3.64 + b.dent
            if approach > 0 {
                lock = approach
                tx = tipX
                ty = tipY - 9.5 * (1 - s(z, -0.158, 0)) - 6.75 * s(z, last ? 0.549 : 0.2, last ? 0.646 : 0.306)
                angle = [0.25, -0.45, 0.55][j] * pinch + (1 - pinch) * [4.2, -2.6, 2.8][j]
                body += 0.13 * peak(z, -0.34, -0.156, 0.004) - 0.078 * pinch
            }
            chompPulse += grin
            let squeeze = gate(z, -0.078, 0.015, last ? 0.42 : 0.135, last ? 0.61 : 0.264)
            eye *= 1 - squeeze
            squint += squeeze
            ear += (j == 1 ? 1 : -1) * peak(z, -0.01, 0.06, 0.17)
            hunt += 0.31 * peak(z, -0.39, -0.249, -0.081)
        }
        if t >= free - 0.15 && t <= free + 0.65 {
            let kick = peak(t, free - 0.02, free + 0.16, free + 0.62)
            tilt += 6.2 * kick
            stretch += 6 * kick
            down -= 6 * kick
            eye *= 1 - gate(t, free - 0.079, free + 0.026, free + 0.068, free + 0.17)
        }
        // A loose chip clings to the last fang; the little spit that frees it.
        let sp = p.spitAt.map { t - $0 } ?? t - wake - 3.61
        let spit = gate(sp, -0.15, -0.036, 0.026, 0.117)
        let flick = peak(sp, -0.08, 0.038, 0.278)
        chompPulse += spit
        tilt += 4.7 * flick
        stretch += -2.42 * flick + 3.9 * shock
        down += 2.05 * flick - 3.7 * peak(sp, -0.23, -0.084, 0.013)
        body += 0.15 * peak(sp, -0.23, -0.084, 0.169)
        eye *= 1 - clamp(blink)
        c.earTwitch = clamp(tw + ear, -1, 1)
        c.eyeOpen = clamp(eye)
        c.squint = clamp(squint)
        c.chatter = clamp(chompPulse)
        c.chatterAge = 0
        c.hunt = clamp(hunt)
        c.brace = clamp(body)
        let tailBrace = clamp(0.14 * advance + 0.17 * surprise + 0.37 * shock
            + 0.21 * gate(t, free, free + 0.16, stop - 0.12, stop + 0.31) + 0.05 * inspect)
        c.tailMotion = rev * 0.8
        c.swing = 0.12 * sin(t * 2.68 + 0.09) + 0.095 * sin(t * 0.88 - 0.5) + 0.55 * peak(t, again, again + 0.31, again + 0.74)
        c.tailWave = 0.16 * gate(t, 2.3, 2.69, free + 0.26, stop + 0.3) + 0.19 * gate(t, wake + 0.29, wake + 1.2, again + 0.19, fold + 0.17)
        c.tailWavePhase = 4.65 * t
        c.tailTwitch = 0.24 * sin(8 * t) * rev
        for at in p.bites + [hint + 0.18, again, close] { c.tailTwitch += 0.83 * damp(t - at, 4.91, 16.7) }
        c.pawTuckLeft = 0.55 * (1 - rev)
        c.pawTuckRight = 0.08 * (1 - rev)
        var h = CatRenderer.stockHead(c, lift: c.brace * 20, longhair: longhair)
        let raw = (x: h.center.x, y: h.center.y, a: h.angle)
        h.angle = mix(raw.a + tilt, angle, lock)
        let q = h.face(0, 18.5)
        h.center.x = raw.x + mix(stretch, tx - q.x, lock)
        h.center.y = raw.y + mix(down + 0.38 * sin(t * 2.31), ty - q.y, lock)
        let nudge = HeadNudge(x: h.center.x - raw.x, y: h.center.y - raw.y, angle: h.angle - raw.a)
        let fangs = [CGFloat(-1), 1].map { side in
            [h.face(2.9 * side, 14.8), h.face(6.2 * side, 14.6), h.face(4.8 * side, 14.8 + 3.7 * c.chatter)]
        }
        return Cat(pose: c, head: h, nudge: nudge, tailBrace: tailBrace, fangs: fangs, lock: lock)
    }

    static func littleAt(_ t: CGFloat, _ p: Plan, _ i: Int) -> CardboardScene.Bit {
        let q = p.foldTime(i), lag = p.lagger == i, z = t - p.answerTime(i)
        let late: CGFloat = lag ? 0.51 : 0
        let f = gate(t, q, q + 0.22, p.fold + 0.16 + late, p.fold + 0.46 + late)
        let rise = gate(t, q + 0.07, q + 0.41, p.fold + 0.035 + (lag ? 0.53 : 0), p.fold + 0.33 + (lag ? 0.53 : 0))
        let bounce = damp(t - q - 0.41, 5.5, 16)
        let cock = gate(t, p.copyTime(i), p.copyTime(i) + 0.3, p.wake + 3.34 + CGFloat(i) * 0.07, p.wake + 3.74 + CGFloat(i) * 0.074)
        let tip = gate(z, -0.237, 0.015, 0.103, 0.34)
        let up = peak(z, -0.51, -0.24, -0.07)
        let tilt = (-13.1 * cock + 4 * bounce + (lag ? 3.6 : -1.4) * rise) * (1 - tip)
        let y = rim + 3.64 - 12.5 * f - 4.65 * rise - 3.6 * bounce + 9.29 * tip - 3.5 * up
        let x = CGFloat(i - 1) * pitch + (lag ? 1 : -0.5) * rise * (1 - tip)
        var eye: CGFloat = 1
        let hintBlink = i == p.order[0] ? gate(t, p.hint, p.hint + 0.059, p.hint + 0.107, p.hint + 0.204) : 0
        let wink = i == 2 && p.mode == 2 ? gate(t, p.close + 0.34, p.close + 0.405, p.close + 0.506, p.close + 0.649) : 0
        eye *= (1 - hintBlink) * (1 - wink)
        for at in [q + 0.15, p.wake + 2.03 + CGFloat(2 - i) * 0.117, p.answerTime(i) + 0.01, p.again + 0.2 + CGFloat(i) * 0.07] {
            eye *= 1 - gate(t, at - 0.067, at, at + 0.07, at + 0.163)
        }
        let right = gate(t, q + 0.19, q + 0.54, p.answerTime(i) - 0.66, p.answerTime(i) - 0.298) + 0.38 * gate(z, 0.19, 0.34, 0.69, 0.79)
        let stagger = CGFloat(2 - i) * 0.109
        return CardboardScene.Bit(
            i: CGFloat(i), x: x, y: y, tilt: tilt, f: f, rise: rise, bounce: bounce, tip: tip, eye: eye, right: right,
            gape: gate(z, -0.22, -0.09, 0.11, 0.19), baby: gate(t, p.answerTime(i), p.answerTime(i) + 0.04, p.fold + 0.04, p.fold + 0.24),
            babyFold: gate(t, p.again + 0.05 + stagger, p.again + 0.29 + stagger, p.fold - 0.24 + CGFloat(i) * 0.09, p.fold - 0.04 + CGFloat(i) * 0.09),
            babyBlink: gate(t, p.again + stagger, p.again + 0.091 + stagger, p.again + 0.195 + stagger, p.again + 0.29 + stagger),
            hit: nil, q: q, lag: lag)
    }

    static func sample(_ t: CGFloat, _ p: Plan, longhair: Bool) -> CardboardScene {
        let b = boxAt(t, p)
        let c = catAt(t, p, b, longhair: longhair)
        return CardboardScene(t: t, plan: p, box: b, cat: c, bits: (0..<3).map { littleAt(t, p, $0) }, bumps: [],
                              stockBumps: true, six: false, noChip: false, longhair: longhair)
    }
}

struct CardboardScene {
    struct Bit {
        var i: CGFloat, x: CGFloat, y: CGFloat, tilt: CGFloat, f: CGFloat, rise: CGFloat, bounce: CGFloat, tip: CGFloat
        var eye: CGFloat, right: CGFloat, gape: CGFloat, baby: CGFloat, babyFold: CGFloat, babyBlink: CGFloat
        // When this panel was punched; nil means its plan's bite.
        var hit: CGFloat?
        var q: CGFloat
        var lag: Bool
    }
    struct Bump { var at: CGFloat; var x: CGFloat; var y: CGFloat; var k: Int }

    var t: CGFloat
    var plan: CardboardScore.Plan
    var box: CardboardScore.Box
    var cat: CardboardScore.Cat
    var bits: [Bit]
    var bumps: [Bump]
    // Flecks fly from the plan's own bites rather than from listed bumps.
    var stockBumps: Bool
    var six: Bool
    var noChip: Bool
    var longhair: Bool
    // The whole box fades with this as it leaves.
    var alpha: CGFloat = 1

    var pose: Pose { cat.pose }
    var head: HeadNudge { cat.nudge }
    var cartonTail: CGFloat { cat.tailBrace }
    var fangs: [CGPoint] { cat.fangs.flatMap { $0 } }
    var lock: CGFloat { cat.lock }
}

// One visit: three bites on their own, or the box in the user's hand from three cells up to six.
final class CardboardVisit {
    typealias S = CardboardScore
    enum Mode: Equatable {
        case auto, doneAuto, manual, swap, reward, done, leaving, gone
        var name: String {
            switch self {
            case .leaving: "leaving"
            case .gone: "gone"
            case .auto: "auto"
            case .doneAuto: "done-auto"
            case .manual: "manual"
            case .swap: "swap"
            case .reward: "reward"
            case .done: "done"
            }
        }
    }
    enum Source: Equatable { case pointer, key }
    struct Mark { var t: CGFloat; var manual: Bool; var x: CGFloat; var y: CGFloat; var k: Int; var dir: CGFloat = 0 }
    struct Event { var type: String; var t: CGFloat; var capacity: Int; var k: Int? = nil }
    struct Bite { var k: Int; var at: CGFloat; var dir: CGFloat; var linked: Bool; var hit: CGFloat? }

    static let stock = S.plan(17)
    static let manualPose: S.Plan = {
        var p = stock
        p.bites = p.bites.map { _ in S.out }
        p.free = S.out; p.stop = S.out; p.hint = S.out; p.wake = S.out; p.again = S.out; p.fold = S.out
        p.close = S.out; p.exit = S.out; p.spitAt = S.out
        p.foldTimes = [0: S.out, 1: S.out, 2: S.out]; p.copy = p.foldTimes; p.answer = p.foldTimes
        return p
    }()
    static let autoPlan: S.Plan = {
        var p = stock
        p.mode = 0; p.hint = S.out; p.wake = S.out; p.again = S.out
        p.fold = stock.stop + 0.77; p.close = stock.stop + 1.91; p.exit = stock.stop + 2.62; p.spitAt = stock.stop + 0.77
        p.foldTimes = [0: S.out, 1: S.out, 2: S.out]; p.copy = p.foldTimes; p.answer = p.foldTimes
        p.duration = ((p.exit + 2.43) * 30).rounded(.up) / 30
        return p
    }()
    static func home(_ n: Int) -> CGFloat { S.home + CGFloat(n - 3) * 14.9 }
    static func slot(_ k: Int) -> CGFloat { S.pitch * CGFloat(1 - k) }
    static func goal(_ k: Int) -> CGFloat { S.contact - slot(k) }
    static func far(_ n: Int) -> CGFloat { goal(n - 1) + 8 }
    static let reach: CGFloat = 11.8, hitDelay: CGFloat = 0.071, biteLength: CGFloat = 0.316, rate: CGFloat = 158
    static let maxStep: CGFloat = 17.8, refractory: CGFloat = 0.304
    static let releaseAt = stock.free + 0.026
    static let rewardTime = stock.duration - releaseAt
    static let changeTime: CGFloat = 1.22, startTime: CGFloat = 1.13, sixHome: CGFloat = -53
    // Nobody touches the box for this long (or holds it still for the longer time): it packs up and goes.
    static let idleLeave: CGFloat = 6, heldIdleLeave: CGFloat = 20, leaveTime: CGFloat = 0.6
    // How a box fades as it slides away at the end of its plan.
    static func exitFade(_ t: CGFloat, _ p: S.Plan) -> CGFloat { 1 - S.s(t, p.exit + 0.1, p.exit + 0.7) }
    static let sixIDs = [-3, -2, -1, 0, 1, 2], sixOrder = [2, 1, 0, -1, -2, -3]
    static let sixProps: S.Plan = {
        var p = stock
        let times: [CGFloat] = [0, 0.29, 0.61, 0.94, 1.29, 1.69]
        p.mode = 2; p.order = sixOrder; p.lagger = -3
        p.foldTimes = Dictionary(uniqueKeysWithValues: sixOrder.enumerated().map { ($1, stock.wake + times[$0]) })
        p.copy = Dictionary(uniqueKeysWithValues: sixOrder.enumerated().map { ($1, stock.wake + 2.46 + CGFloat($0) * 0.113) })
        p.answer = Dictionary(uniqueKeysWithValues: sixOrder.map { ($0, S.out) })
        return p
    }()

    private(set) var mode = Mode.auto
    private(set) var now: CGFloat = 0
    private(set) var startAt: CGFloat = 0
    private(set) var capacity = 3
    private(set) var marks: [Mark?] = [nil, nil, nil]
    private(set) var held: Source?
    private(set) var bite: Bite?
    private(set) var events: [Event] = []
    private(set) var x: CGFloat = 0
    private(set) var minX: CGFloat = 0
    private(set) var completed: CGFloat?
    private var prime: (k: Int, dist: CGFloat)?
    private var revAt = -S.out
    private var lastStart = -S.out
    private var lastMotion: CGFloat = 0
    private var lastInput: CGFloat = 0
    private var entry: (scene: CardboardScene, t: CGFloat)?
    private var transitionFrom: CGFloat = 0

    init(at t: CGFloat, mode: Mode) { start(at: t, mode: mode) }

    func start(at t: CGFloat, mode: Mode) {
        now = t
        events = []
        startAt = t
        capacity = 3
        marks = [nil, nil, nil]
        held = nil
        bite = nil
        prime = nil
        revAt = -S.out
        completed = nil
        lastStart = -S.out
        lastMotion = t
        lastInput = t
        x = Self.home(3)
        minX = x
        entry = nil
        self.mode = mode
        emit(mode == .auto ? "auto" : "manual")
    }

    private func emit(_ type: String, k: Int? = nil) { events.append(Event(type: type, t: now, capacity: capacity, k: k)) }

    var count: Int {
        if mode == .auto || mode == .doneAuto { return Self.stock.bites.filter { $0 + 0.006 <= now - startAt }.count }
        return marks.filter { $0 != nil }.count
    }

    var autoTime: CGFloat { S.clamp(now - startAt, 0, Self.autoPlan.duration) }

    var available: Bool {
        (mode == .manual && completed == nil)
            || (mode == .auto && autoTime >= Self.startTime && autoTime < Self.stock.bites[2] + 0.006)
    }

    // `visible` is the frame on screen, so the box is taken exactly where the hand found it.
    @discardableResult
    func take(at t: CGFloat, source: Source, longhair: Bool = false, visible: CardboardScene? = nil) -> Bool {
        advance(to: t)
        let drawn = mode == .auto ? visible.flatMap { abs($0.t - autoTime) < 0.12 && $0.longhair == longhair ? $0 : nil } : nil
        let seen = drawn?.t ?? autoTime
        let eligible = mode == .auto ? seen >= Self.startTime && seen < Self.stock.bites[2] + 0.006 : available
        guard eligible, held == nil else { return false }
        if mode == .auto {
            let d = drawn ?? S.sample(seen, Self.autoPlan, longhair: longhair)
            marks = Self.stock.bites.enumerated().map { k, q in
                seen >= q + 0.006 ? Mark(t: startAt + q, manual: false, x: S.contact, y: S.rim + 3.9, k: k) : nil
            }
            entry = (d, now)
            mode = .manual
            x = d.box.x
            minX = min(Self.home(3), x)
            emit("takeover")
        }
        held = source
        lastInput = now
        lastMotion = now
        return true
    }

    func finish(at t: CGFloat, source: Source, cancel: Bool = false) {
        guard held == source else { return }
        if cancel && bite?.hit == nil { bite?.linked = false }
        advance(to: t)
        held = nil
        prime = nil
        if let completed { self.completed = max(completed, now + 0.12) }
    }

    func cancel(at t: CGFloat) {
        if bite?.hit == nil { bite?.linked = false }
        if let held { finish(at: t, source: held, cancel: true) } else { advance(to: t) }
    }

    // The largest box that has room; 6 when nothing limits it.
    var limit = 6

    func advance(to t: CGFloat) {
        guard t.isFinite else { return }
        now = max(t, now)
        switch mode {
        case .auto:
            if autoTime >= Self.autoPlan.duration {
                mode = .doneAuto
                emit("end-auto")
            }
        case .manual:
            if var b = bite {
                let age = now - b.at
                if age >= 0.214 && b.hit == nil { b.linked = false }
                if b.linked && b.hit == nil && age + 1e-7 >= Self.hitDelay {
                    let x = self.x + Self.slot(b.k)
                    if marks[b.k] == nil && abs(x - S.contact) <= Self.reach {
                        marks[b.k] = Mark(t: now, manual: true, x: x, y: S.rim + 3.97, k: b.k, dir: b.dir)
                        b.hit = now
                        emit("punch", k: b.k)
                        if count == capacity { completed = now + 0.31 }
                    } else {
                        b.linked = false
                    }
                }
                bite = age >= Self.biteLength ? nil : b
            }
            if let completed, held == nil, now >= completed {
                let final = capacity >= limit
                mode = final ? .reward : .swap
                startAt = now
                transitionFrom = x
                emit(final ? "reward" : "next")
                prime = nil
                bite = nil
            }
            let still = now - lastMotion
            if mode == .manual, completed == nil, bite == nil,
               held == nil ? still >= Self.idleLeave : still >= Self.heldIdleLeave {
                held = nil
                prime = nil
                mode = .leaving
                startAt = now
                transitionFrom = x
                emit("leave")
            }
        case .leaving:
            if now - startAt >= Self.leaveTime {
                mode = .gone
                emit("end-leave")
            }
        case .swap:
            if now - startAt >= Self.changeTime {
                capacity += 1
                marks = Array(repeating: nil, count: capacity)
                mode = .manual
                startAt = now
                entry = nil
                x = Self.home(capacity)
                minX = x
                completed = nil
                lastInput = now
                lastMotion = now
                prime = nil
                emit("box", k: capacity)
            }
        case .reward:
            if now - startAt >= Self.rewardTime {
                mode = .done
                emit("end-reward")
            }
        case .doneAuto, .done, .gone:
            break
        }
    }

    func move(to target: CGFloat, at t: CGFloat, source: Source, teleport: Bool = false) {
        guard held == source, mode == .manual, completed == nil, target.isFinite, t.isFinite, t >= now - 1e-6 else { return }
        let a = x, previous = lastInput, b = S.clamp(target, minX, Self.far(capacity))
        x = b
        lastInput = t
        let dx = b - a, d = abs(dx), dir: CGFloat = dx > 0 ? 1 : dx < 0 ? -1 : 0
        let v = d / S.clamp(t - previous, 0.012, 0.16)
        if let bite, bite.linked, abs(b + Self.slot(bite.k) - S.contact) > Self.reach
            || (dir * bite.dir < 0 && d > 2.65 && bite.hit == nil) || teleport {
            self.bite?.linked = false
        }
        advance(to: t)
        if d < 0.001 || completed != nil { return }
        lastMotion = now
        prime = nil
        if teleport || d > Self.maxStep || (source != .key && v > Self.rate) { return }
        let crosses = (0..<capacity).filter { k in
            dir > 0 ? a < Self.goal(k) && b >= Self.goal(k) : a > Self.goal(k) && b <= Self.goal(k)
        }
        if crosses.count > 1 { return }
        if let k = crosses.first {
            if marks[k] != nil {
                revAt = now
                return
            }
            if bite == nil && now - lastStart >= Self.refractory {
                bite = Bite(k: k, at: now, dir: dir, linked: true, hit: nil)
                lastStart = now
                emit("catch", k: k)
            }
            return
        }
        if bite == nil {
            var candidate: (k: Int, dist: CGFloat)?
            for k in 0..<capacity where marks[k] == nil {
                let gap = (Self.goal(k) - b) * dir
                if gap > 0 && gap < 13.8 && (candidate == nil || candidate!.dist > gap) { candidate = (k, gap) }
            }
            prime = candidate
        }
    }

    // MARK: Scenes

    private static func flat(_ i: Int, hit: CGFloat) -> CardboardScene.Bit {
        CardboardScene.Bit(i: CGFloat(i), x: CGFloat(i - 1) * S.pitch, y: S.rim + 3.64, tilt: 0, f: 0, rise: 0, bounce: 0,
                           tip: 0, eye: 1, right: 0, gape: 0, baby: 0, babyFold: 0, babyBlink: 0, hit: hit, q: .nan,
                           lag: false)
    }

    private static func toothZ(_ age: CGFloat) -> CGFloat { S.mix(-0.067, 0.327, S.clamp(age / 0.333)) }

    private struct Override {
        var x: CGFloat, capacity: Int, marks: [Mark?], flap: CGFloat?, y: CGFloat, a: CGFloat, recoil: CGFloat
    }

    private func manualFrame(longhair: Bool, _ override: Override? = nil) -> CardboardScene {
        let t = now, hold = held != nil, idle = t - lastMotion
        let x = override?.x ?? self.x, capacity = override?.capacity ?? self.capacity, marks = override?.marks ?? self.marks
        let h = entry
        let settle = h.map { 1 - S.s(t, $0.t, $0.t + 0.19) } ?? 0
        if override == nil, let h, settle >= 0.99999, h.scene.longhair == longhair { return h.scene }
        let motion = hold ? 1 : 1 - S.s(idle, 0.6, 1.85)
        let a = bite, age = a.map { t - $0.at } ?? 0
        let preview = a == nil && hold && idle < 0.34 ? prime : nil
        let activeK = a?.linked == true ? a!.k : preview?.k
        let z: CGFloat = a?.linked == true ? Self.toothZ(age)
            : preview.map { S.mix(-0.311, -0.076, 1 - S.clamp($0.dist / 13.8)) } ?? -16
        let target = activeK.map { x + Self.slot($0) } ?? S.contact
        let dent = a?.linked == true ? 1.5 * S.peak(z, -0.065, 0.045, 0.16) + 0.6 * S.gate(z, 0.01, 0.09, 0.16, 0.26) : 0
        let eyebrow = S.peak(t - revAt, 0, 0.06, 0.24)
        let hb = h?.scene.box
        var b = S.Box()
        b.x = x
        b.y = (hb?.y ?? 0) * settle + (override?.y ?? 0)
        b.a = (hb?.a ?? 0) * settle + (override?.a ?? 0)
        b.flap = override?.flap ?? (hb.map { S.mix(1, $0.flap, settle) } ?? 1)
        b.wing = (hb?.wing ?? 0) * settle
        b.pressure = 0
        b.recoil = (hb?.recoil ?? 0) * settle + (override?.recoil ?? 0) + 0.42 * S.damp(z - 0.04, 6, 22)
        b.dent = dent
        b.column = activeK.map { 2 - $0 } ?? 0
        b.extra = S.pitch * CGFloat(capacity - 3)
        let phase = S.mix(1.59, 3.028, S.clamp(motion * 0.52 + 0.44 * S.s(x, -40, 8) + (activeK != nil ? 0.18 : 0)))
            + 0.047 * sin(t * 2.05)
        let tilt = S.rad(b.a), y = S.rim + 3.64 + dent - S.base
        let physX = b.x + (target - b.x) * cos(tilt) - y * sin(tilt)
        let physY = S.base + b.y + (target - b.x) * sin(tilt) + y * cos(tilt)
        var params = Self.manualPose
        params.manual = .init(j: 0, z: z, x: S.clamp(physX, S.contact - Self.reach - 2, S.contact + Self.reach + 2), y: physY)
        var p = Self.manualPose
        p.bites = (0..<capacity).map { marks[$0]?.t ?? S.out * 10 }
        var c = S.catAt(phase, params, b, longhair: longhair)
        c.pose.eyeOpen *= 1 - 0.73 * eyebrow
        c.pose.earTwitch = S.clamp(c.pose.earTwitch - 0.38 * eyebrow, -1, 1)
        c.pose.swing += 0.062 * sin(t * 2.97)
        c.pose.tailWave += 0.07 * motion
        if settle > 0.001, let h, h.scene.longhair == longhair {
            let q = h.scene.cat
            let blend = { (a: CGFloat, b: CGFloat) in S.mix(a, b, settle) }
            c.pose.alert = blend(c.pose.alert, q.pose.alert)
            c.pose.eyeOpen = blend(c.pose.eyeOpen, q.pose.eyeOpen)
            c.pose.brace = blend(c.pose.brace, q.pose.brace)
            c.pose.swing = blend(c.pose.swing, q.pose.swing)
            c.pose.tailMotion = blend(c.pose.tailMotion, q.pose.tailMotion)
            c.pose.tailWave = blend(c.pose.tailWave, q.pose.tailWave)
            c.pose.hunt = blend(c.pose.hunt, q.pose.hunt)
            c.pose.earTwitch = blend(c.pose.earTwitch, q.pose.earTwitch)
            c.pose.squint = blend(c.pose.squint, q.pose.squint)
            c.tailBrace = blend(c.tailBrace, q.tailBrace)
            c.pose.pawTuckLeft = blend(c.pose.pawTuckLeft, q.pose.pawTuckLeft)
            c.pose.pawTuckRight = blend(c.pose.pawTuckRight, q.pose.pawTuckRight)
            c.pose.cursor = CGPoint(x: blend(c.pose.cursor.x, q.pose.cursor.x), y: blend(c.pose.cursor.y, q.pose.cursor.y))
            if z < -1 {
                c.nudge = HeadNudge(x: blend(c.nudge.x, q.nudge.x), y: blend(c.nudge.y, q.nudge.y),
                                    angle: blend(c.nudge.angle, q.nudge.angle))
            }
        }
        let bits = (0..<capacity).map { Self.flat(2 - $0, hit: marks[$0]?.t ?? S.out * 10) }.reversed()
        let bumps = marks.compactMap { $0 }.filter { $0.manual && t - $0.t < 0.88 }
            .map { CardboardScene.Bump(at: $0.t, x: $0.x + 0.18, y: $0.y, k: $0.k) }
        return CardboardScene(t: t, plan: p, box: b, cat: c, bits: Array(bits), bumps: bumps, stockBumps: false, six: false,
                              noChip: true, longhair: longhair)
    }

    func scene(longhair: Bool) -> CardboardScene {
        switch mode {
        case .auto, .doneAuto:
            var d = S.sample(autoTime, Self.autoPlan, longhair: longhair)
            d.alpha = Self.exitFade(autoTime, Self.autoPlan)
            return d
        case .leaving, .gone:
            let age = min(now - startAt, Self.leaveTime)
            var d = manualFrame(longhair: longhair, Override(
                x: S.mix(transitionFrom, -218, S.s(age, 0.02, 0.54)), capacity: capacity, marks: marks,
                flap: 1 - S.s(age, 0.06, 0.32), y: -5.7 * S.peak(age, 0.10, 0.24, 0.47),
                a: -3.9 * S.peak(age, 0.10, 0.24, 0.47), recoil: 0))
            d.alpha = 1 - S.s(age, 0.15, 0.55)
            return d
        case .manual:
            return manualFrame(longhair: longhair)
        case .swap:
            let age = now - startAt
            let old = age < 0.55, q = old ? age : age - 0.55, n = capacity + (old ? 0 : 1)
            let x = old ? S.mix(transitionFrom, -218, S.s(q, 0.02, 0.54))
                : S.mix(-218, Self.home(n), 1 - pow(1 - S.u(q, 0, 0.65), 3))
            let flap = old ? 1 - S.s(q, 0.06, 0.32) : S.s(q, 0.29, 0.64)
            let bump = old ? S.peak(q, 0.10, 0.24, 0.47) : S.peak(q, 0.33, 0.47, 0.67)
            return manualFrame(longhair: longhair, Override(
                x: x, capacity: n, marks: old ? marks : Array(repeating: nil, count: n), flap: flap, y: -5.7 * bump,
                a: (old ? -3.9 : 2.2) * bump, recoil: 0.26 * S.damp(q - 0.49, 8, 16)))
        case .reward, .done:
            let elapsed = S.clamp(now - startAt, 0, Self.rewardTime), ref = Self.releaseAt + elapsed
            var d = S.sample(ref, Self.stock, longhair: longhair)
            let dx = transitionFrom - S.boxAt(Self.releaseAt, Self.stock).x
            let settle = S.s(elapsed, 0, 0.80)
            let n = capacity
            // A shorter box, when the window had no room for six, rests further left by the same share.
            let rest = S.home + (Self.sixHome - S.home) * CGFloat(n - 3) / 3
            d.box.x += dx * (1 - settle) + (rest - S.home) * settle
            // The whole box stays. Only its left lid wing tucks to clear the window edge.
            d.box.extra = CGFloat(n - 3) * S.pitch
            d.box.leftWing = S.mix(1, 0.125, S.s(elapsed, 0.16, 0.85))
            d.six = true
            d.alpha = Self.exitFade(ref, Self.stock)
            d.bits = Self.sixIDs.filter { $0 > 2 - n }.map { i in
                var bit = S.littleAt(ref, Self.sixProps, i)
                let phase = ref - Self.stock.again - 0.69 - CGFloat(i + 3) * 0.081
                bit.eye *= 1 - 0.9 * S.gate(phase, -0.043, 0.012, 0.052, 0.151)
                bit.hit = i < 0 ? -10 : Self.stock.bites[2 - i]
                bit.baby = 0
                bit.babyFold = 0
                bit.babyBlink = 0
                return bit
            }
            return d
        }
    }
}

// One cardboard visit on the overlay: its clock, the hand on the box, and the blend into and out of the cat's own pose.
struct CardboardStage {
    typealias S = CardboardScore
    static let id = "cardboard"
    // In the languages the crab is named in.
    static let names = [
        "en": "Box", "zh-CN": "纸箱", "zh-TW": "紙箱", "ja": "段ボール", "ko": "상자", "es": "Caja", "fr": "Carton",
        "ru": "Коробка", "th": "กล่อง", "vi": "Hộp giấy", "de": "Karton", "id": "Kardus", "pt": "Caixa", "tr": "Kutu",
        "it": "Scatola",
    ]
    static func name(for language: String) -> String { names[language] ?? names["en"]! }
    static let blendSeconds: CGFloat = 0.35
    // How far left of the cat the box reaches while it walks in, in cat units.
    static let reach: CGFloat = 300

    let visit: CardboardVisit
    let origin: TimeInterval
    // Brought by the sleeping cat's roll rather than by Try; waking the cat sends it home.
    let asleep: Bool
    var grab: (catX: CGFloat, boxX: CGFloat)?
    var endedAt: CGFloat?
    var cancelled = false
    var scene: CardboardScene?

    // Room left of the cat a box of n cells needs at rest, with its left lid wing open.
    static func needed(_ cells: Int) -> CGFloat {
        let held = 60 + S.pitch * CGFloat(cells - 3) - CardboardVisit.home(cells)
        // The finished box at rest, its left wing tucked to an eighth.
        let finished = 43 + 0.125 * 17 + S.pitch * CGFloat(cells - 3) - CardboardVisit.sixHome
        return max(held, finished) + 2
    }

    // The largest box that fits, or nil when not even three cells do.
    static func cells(room: CGFloat) -> Int? { (3...6).last { needed($0) <= room } }

    func time(_ now: TimeInterval) -> CGFloat { max(CGFloat(now - origin), visit.now) }

    func weight(at t: CGFloat) -> CGFloat {
        let start = S.s(t, 0, Self.blendSeconds)
        return endedAt.map { start * (1 - S.s(t - $0, 0, Self.blendSeconds)) } ?? start
    }

    // Where a press takes the box, in cat units: the box face and its open lid, as the reference's grab card.
    static func grabArea(_ b: S.Box) -> CGRect {
        let top = 35.6 - 16.3 * S.clamp(b.flap)
        return CGRect(x: b.x - 54 - b.extra, y: top + b.y, width: 108 + b.extra, height: S.base + 1 - top)
    }

    // The cat's own pose eased toward the visit's, so the visit neither snaps in nor snaps out.
    static func blend(_ own: Pose, _ scene: CardboardScene, _ w: CGFloat) -> Pose {
        if w <= 0 { return own }
        let to = scene.pose
        let m = { (a: CGFloat, b: CGFloat) in S.mix(a, b, w) }
        var p = own
        p.cursor = CGPoint(x: m(own.cursor.x, to.cursor.x), y: m(own.cursor.y, to.cursor.y))
        p.headCursor = own.headCursor.map { CGPoint(x: m($0.x, to.cursor.x), y: m($0.y, to.cursor.y)) }
        p.yawn = m(own.yawn, 0)
        p.swing = m(own.swing, to.swing)
        p.curl = m(own.curl, 0)
        p.eyeOpen = m(own.eyeOpen, to.eyeOpen)
        p.alert = m(own.alert, to.alert)
        p.tailMotion = m(own.tailMotion, to.tailMotion)
        p.hunt = m(own.hunt, to.hunt)
        p.brace = m(own.brace, to.brace)
        p.tailTwitch = m(own.tailTwitch, to.tailTwitch)
        p.chatter = m(own.chatter, to.chatter)
        p.earTwitch = m(own.earTwitch, to.earTwitch)
        p.squint = m(own.squint, to.squint)
        p.purr = m(own.purr, 0)
        p.nuzzle = m(own.nuzzle, 0)
        p.pawTuckLeft = m(own.pawTuckLeft, to.pawTuckLeft)
        p.pawTuckRight = m(own.pawTuckRight, to.pawTuckRight)
        p.tailWave = m(own.tailWave, to.tailWave)
        p.grooveNod = m(own.grooveNod, 0)
        p.grooveTilt = m(own.grooveTilt, 0)
        p.dreamCount = w < 0.5 ? own.dreamCount : 0
        p.petSymbolCount = w < 0.5 ? own.petSymbolCount : 0
        if w >= 0.5 {
            p.tailWavePhase = to.tailWavePhase
            p.chatterAge = to.chatterAge
            p.chatterCode = to.chatterCode
        }
        p.headNudge = HeadNudge(x: m(own.headNudge.x, scene.head.x), y: m(own.headNudge.y, scene.head.y),
                                angle: m(own.headNudge.angle, scene.head.angle))
        p.tailBrace = m(own.brace, scene.cartonTail)
        return p
    }
}
