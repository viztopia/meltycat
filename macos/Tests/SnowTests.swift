import CoreGraphics
import Foundation

private let tick: CGFloat = 1.0 / 60

private func asleepPose() -> Pose {
    var p = Pose.awake
    p.alert = 0
    p.eyeOpen = 0
    p.tailMotion = 0
    return p
}

private struct Seeded: RandomNumberGenerator {
    var state: UInt64 = 7
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

// The weather as the app runs it, flakes and all, with a flat cat from 25 to the corner.
private struct Weather {
    var snow = Snow()
    var sky = SnowSky(random: Seeded())
    var now = 0.0
    var room: CGFloat = 400
    var born: [Flake] = []
    var landed: [Flake] = []

    let fall: Snowfall, always: Bool

    init(room: CGFloat = 400, fall: Snowfall = .window, always: Bool = false) {
        self.room = room
        self.fall = fall
        self.always = always
    }

    mutating func step(asleep: Bool = true, alert: CGFloat = 0, hunt: CGFloat = 0, taken: Bool = false, opening: Bool = false) {
        now += Double(tick)
        snow.advance(dt: tick, asleep: asleep, alert: alert, hunt: hunt, stageTaken: taken, opening: opening, always: always)
        let room = room
        born += sky.advance(now: now, perSecond: snow.flakesPerSecond, top: -98, fall: fall) { x in
            x > 152 || x < -room ? (120, .nothing) : x > 25 ? (40, .cat) : (72, .ledge)
        }
        for f in sky.landed(now: now) {
            landed.append(f)
            snow.land(f, room: room)
        }
    }

    mutating func run(_ seconds: CGFloat, asleep: Bool = true, alert: CGFloat = 0, hunt: CGFloat = 0, taken: Bool = false, opening: Bool = false) {
        for _ in 0..<Int((seconds / tick).rounded()) { step(asleep: asleep, alert: alert, hunt: hunt, taken: taken, opening: opening) }
    }
}

private func flake(at x: CGFloat, on ground: Flake.Ground = .ledge) -> Flake {
    Flake(x: x, top: -90, land: 72, ground: ground, speed: 25, sway: 0, phase: 0, radius: 1.4, born: 0)
}

func stageOpeningTests() {
    var opening = StageOpening()
    opening.update(taken: false, ready: false)
    check(!opening.holding, "opening: an empty stage holds nothing")
    opening.update(taken: true, ready: true)
    check(!opening.holding, "opening: a ready cat keeps nobody waiting")
    opening.update(taken: true, ready: false)
    check(!opening.holding, "opening: a guest already playing is never stopped")
    opening.update(taken: false, ready: false)
    opening.update(taken: true, ready: false)
    check(opening.holding, "opening: a new guest waits for the cat")
    opening.update(taken: true, ready: false)
    check(opening.holding, "opening: and goes on waiting")
    opening.update(taken: true, ready: true)
    check(!opening.holding, "opening: until the cat is ready")
    opening.update(taken: false, ready: false)
    opening.update(taken: true, ready: false)
    opening.update(taken: false, ready: false)
    check(!opening.holding, "opening: a guest that leaves while waiting frees the stage")
}

func snowTests() {
    var w = Weather()
    w.run(5, asleep: false, alert: 1)
    check(!w.snow.falling && w.snow.coat.isEmpty && w.snow.ready, "snow: none while the cat is awake")

    w.run(3.5)
    check(w.snow.falling && !w.born.isEmpty && w.snow.coat.isEmpty && w.snow.ledge.isEmpty,
          "snow: nothing lies before the first flakes are down")
    w.run(30)
    check(w.snow.depth > 2 && w.snow.depth < 0.7 * Snow.full, "snow: about half a coat when a guest may come, got \(w.snow.depth)")
    w.run(120)
    check(w.snow.depth > 0.98 * Snow.full && w.snow.depth <= Snow.full, "snow: stops at a full coat")
    var minute = Weather()
    while minute.snow.depth < 0.95 * Snow.full && minute.now < 300 { minute.step() }
    check(minute.now > 50 && minute.now < 70, "snow: a full coat in about a minute, took \(minute.now)")

    // Time alone adds nothing: the coat grows when a flake lands on it, and only there.
    var still = Snow()
    for _ in 0..<3600 { still.advance(dt: tick, asleep: true, alert: 0, stageTaken: false, opening: false) }
    check(still.coat.isEmpty && still.ledge.isEmpty, "snow: none piles up by itself")
    still.land(flake(at: 90, on: .cat), room: 400)
    check(still.coat.height(90) > 0.2 && still.coat.height(76) == 0 && still.coat.height(104) == 0, "snow: a flake adds snow where it lands")
    var past = SnowBed.ledge
    past.land(190, 1) { _ in 6 }
    past.land(-280, 1) { _ in 6 }
    check(past.isEmpty, "snow: beyond either end there is nothing to land on")
    let speck = still.coat
    still.land(flake(at: 90, on: .nothing), room: 400)
    check(still.coat == speck, "snow: one that falls past adds none")
    var nap = Weather(), stray = 0, before = nap.snow.coat
    for _ in 0..<Int(40 / tick) {
        let known = nap.landed.count
        nap.step()
        let hits = nap.landed[known...].filter { $0.ground == .cat }.map { $0.position($0.life).x }
        for x in stride(from: CGFloat(20), to: 160, by: 1) where nap.snow.coat.height(x) != before.height(x) {
            if !hits.contains(where: { abs($0 - x) < 22 }) { stray += 1 }
        }
        before = nap.snow.coat
    }
    check(stray == 0, "snow: the coat changes only around a flake that has just landed, \(stray) times elsewhere")

    // A guest on stage: it goes on falling, but not onto the cat.
    var guest = Weather()
    guest.run(60, taken: true)
    check(guest.snow.falling && guest.snow.coat.isEmpty, "snow: none settles on the cat while a guest is out")

    // The stage opens: the cat clears itself, lies down again, and only then is ready.
    var opened = w
    check(!opened.snow.ready, "snow: a snowed cat isn't ready")
    opened.step(taken: true, opening: true)
    check(opened.snow.shed?.shakes == true && opened.snow.shed?.lying == true, "snow: a thick coat is shaken off lying down")
    var waited: CGFloat = 0
    while !opened.snow.ready && waited < 5 {
        opened.step(taken: true, opening: true)
        waited += tick
    }
    check(opened.snow.ready && waited > 1 && waited < 2.2, "snow: ready within about two seconds, took \(waited)")
    check(opened.snow.falling, "snow: still falling after the shake")

    var thin = Weather()
    thin.run(12)
    check(!thin.snow.coat.isEmpty && !thin.snow.ready, "snow: even a dusting is cleared first")
    thin.step(taken: true, opening: true)
    check(thin.snow.shed?.shakes == false, "snow: a thin coat slides off")

    // Waking by itself needs no opening.
    var woken = w
    woken.step(asleep: false, alert: 0.1)
    check(woken.snow.shed?.shakes == true && woken.snow.shed?.lying == false, "snow: waking shakes it off")
    woken.run(3, asleep: false, alert: 1)
    check(woken.snow.ready && !woken.snow.falling, "snow: gone after waking, and what still comes down doesn't stay")
    woken.run(60, asleep: false, alert: 1)
    check(woken.snow.ledge.isEmpty, "snow: the ledge clears once it stops")
    check(woken.snow.shown.ledge.isEmpty && woken.snow.shown.coat.isEmpty, "snow: and nothing of it is still drawn")

    var off = w.snow
    off.stop()
    check(off.ready && !off.falling && off.ledge.isEmpty, "snow: switched off, nothing is left")
}

// Whoever has just come, holding it means its own clock doesn't move: the crab, the cardboard and a Scripted file alike.
func heldGuestTests(_ encounters: URL) {
    let sneak = try! SneakSpec.parse(Data(contentsOf: encounters.appendingPathComponent("crab/crab.meltyencounter")))
    var runtime = EncounterRuntime(scene: sneak, firstVisitCertain: true)
    var now = 0.0
    func step(_ locked: Bool) -> EncounterRuntime.Guest? {
        now += 1.0 / 60
        return runtime.advance(now: now, wallClock: now, asleep: true, deepAsleep: true, playerHunting: false, locked: locked,
                               catLooking: false, attentionOnGuest: false, bracedAtGuest: false, room: 400,
                               reduceMotion: false).guest
    }
    while runtime.stageFree && now < 60 { _ = step(false) }
    let came = step(true)
    check(came != nil, "held: the crab has come")
    for _ in 0..<600 { _ = step(true) }
    check(step(true) == came, "held: the crab hasn't moved after ten seconds")
    let far = came!.distance
    for _ in 0..<1200 { _ = step(false) }
    check(step(false)!.distance < far, "held: let go, it sneaks over")

    let ball = try! EncounterSpec.parse(Data(contentsOf: encounters.appendingPathComponent("paper-ball/paper-ball.meltyencounter")),
                                        builtIn: true)
    var held = ScriptedPlayer(ball), fresh = ScriptedPlayer(ball)
    for _ in 0..<600 { _ = held.advance(dt: 0) }
    check(held.advance(dt: 0.5).asset == fresh.advance(dt: 0.5).asset, "held: the paper ball starts from its beginning")

    let stage = CardboardStage(visit: CardboardVisit(at: 0, mode: .auto), origin: 100, asleep: true)
    check(stage.time(100) == 0 && stage.weight(at: 0) == 0, "held: the cardboard's clock starts where it is put")
}

func shakeOffTests() {
    let down = asleepPose()
    for lying in [true, false] {
        let own = lying ? down : Pose.awake
        check(ShakeOff.pose(own, age: ShakeOff.seconds, lying: lying) == own, "shake-off: ends in the cat's own pose")
    }
    var lifted: CGFloat = 0, tilt: CGFloat = 0
    for i in 0..<120 {
        let p = ShakeOff.pose(down, age: CGFloat(i) * tick, lying: true)
        lifted = max(lifted, p.alert)
        tilt = max(tilt, abs(p.grooveTilt))
        check(p.eyeOpen == 0, "shake-off: a sleeping cat's eyes stay shut")
    }
    check(lifted > 0.5 && tilt > 3, "shake-off: the head comes up and shakes")
    var stirring = down
    stirring.alert = 0.05
    let before = ShakeOff.pose(stirring, age: 0.8, lying: true), after = ShakeOff.pose(stirring, age: 0.8, lying: false)
    check(abs(before.alert - after.alert) < 0.01, "shake-off: woken in the middle of it, the head doesn't drop")
    check(ShakeOff.pose(.awake, age: 0.6, lying: false).eyeOpen == 0, "shake-off: an awake cat shuts its eyes for it")
}

private func evenCoat(_ depth: CGFloat) -> SnowBed {
    var bed = SnowBed.coat
    if depth > 0 { for x in stride(from: CGFloat(0), to: 170, by: 0.5) { bed.land(x, 40) { _ in depth } } }
    return bed
}

func snowPileTests() {
    for skin in [Skin.black, .siberian] {
        let pile = SnowPile(BuiltinSkins.spec(skin))
        check(pile.heights(evenCoat(0)).allSatisfy { $0 == 0 }, "snow pile: nothing without snow")
        let some = pile.heights(evenCoat(3)), full = pile.heights(evenCoat(Snow.full))
        check(full.max()! > some.max()! && full.max()! < 2 * Snow.full, "snow pile: deeper snow lies thicker")
        check(zip(pile.floor, full).allSatisfy { $0 != nil || $1 == 0 }, "snow pile: only on the cat")
        for (heights, name) in [(some, "thin"), (full, "deep")] {
            let steep = (1..<heights.count).filter { i in
                guard let a = pile.floor[i - 1], let b = pile.floor[i] else { return false }
                let left = a - heights[i - 1], right = b - heights[i], higher = left < right ? i - 1 : i
                return heights[higher] > 0.2 && abs(left - right) > 2.1 * SnowPile.step
            }
            check(steep.isEmpty, "snow pile: \(name) snow slides off what is too steep, \(steep.count) columns don't")
        }
        check(pile.onHead.contains(true) && zip(pile.floor, pile.onHead).contains { $0 != nil && !$1 },
              "snow pile: some on the head, some on the back")

        let rump = { (heights: [CGFloat]) in heights.indices.filter { SnowPile.x($0) > CGFloat(CatGeometry.cornerX) }.map { heights[$0] }.max()! }
        check(rump(full) > 1, "snow pile: it goes on over the rump, past the window's edge, got \(rump(full))")

        // Along a smooth back its top is not: how far it strays from its own running mean.
        guard skin == .black else { continue }
        let rough = { (heights: [CGFloat]) -> CGFloat in
            let back = heights.indices.filter { (100...125).contains(SnowPile.x($0)) }, top = { (i: Int) in pile.floor[i]! - heights[i] }
            return back.map { i in abs(top(i) - (i - 10...i + 10).map(top).reduce(0, +) / 21) }.max()!
        }
        check(rough(full) > 0.6 && rough(full) < 2.5, "snow pile: deep snow is uneven on top, got \(rough(full))")
        let thin = pile.heights(evenCoat(1.2))
        check(rough(thin) < 0.6 * rough(full), "snow pile: thin snow less so, got \(rough(thin))")
    }
}

// A hat's bobble hangs over the back: the snow beside it lies as deep as on a bare cat, not heaped up toward the bobble.
func snowBobbleTests() {
    let cat = """
    {"formatVersion": 1, "name": "T", "body": "shorthair", "palette": {"coat": "#C0C0C0", "iris": "#00AA00"},
     "accessories": [{"part": "head", "space": "head", "color": "#FFFFFF", "path": "M 35 -42 C 35 -49 46 -49 46 -42 C 46 -35 35 -35 35 -42 Z"}]}
    """
    let pile = SnowPile(try! SkinSpec.parse(Data(cat.utf8))), bare = SnowPile(BuiltinSkins.spec(.black))
    let drop = (1..<SnowPile.count).first { (pile.floor[$0] ?? 0) - (pile.floor[$0 - 1] ?? 99) > 20 }
    check(drop != nil, "snow bobble: it hangs over the back")
    guard let drop else { return }
    let beside = pile.heights(evenCoat(Snow.full))[drop..<drop + 40].max()!, own = bare.heights(evenCoat(Snow.full)).max()!
    check(beside > 3 && beside <= own, "snow bobble: no heap beside it, got \(beside) against \(own)")
}

// Where the snow meets the fur: in places it only sits on the tips, in others it comes down over them in small patches.
func snowContactTests() {
    let deep = (0..<SnowPile.count).map { SnowPile.over($0, Snow.full) }
    check(deep.min()! >= 0.15 && deep.max()! <= 3.8, "contact: from the tips to a small patch, got \(deep.min()!) to \(deep.max()!)")
    let thinner = deep.filter { $0 < 1 }.count, wider = deep.filter { $0 > 2.5 }.count
    check(thinner > deep.count / 20 && wider > deep.count / 20, "contact: some of each, \(thinner) and \(wider) of \(deep.count)")
    let steps = zip(deep, deep.dropFirst()).map { abs($0 - $1) }
    check(steps.max()! < 1.1, "contact: patches, not teeth, steps up to \(steps.max()!)")
    check((0..<SnowPile.count).allSatisfy { SnowPile.over($0, 0) == 0 && abs(SnowPile.over($0, 2.5) - deep[$0] / 2) < 1e-9 },
          "contact: thin snow reaches less far down")
}

// Asleep, an ear flicks: a little snow jumps off around it, the rest stays on the ear.
func earSnowTests() {
    var w = Weather()
    w.run(90)
    func flick(_ snow: inout Snow, _ side: CGFloat, _ pile: SnowPile) {
        for i in 0...9 { snow.twitch(side * sin(.pi * CGFloat(i) / 9)) { pile } }
    }
    for skin in [Skin.black, .siberian] {
        let pile = SnowPile(BuiltinSkins.spec(skin))
        var middles: [CGFloat] = []
        for side in [CGFloat(1), -1] {
            var once = w.snow
            flick(&once, side, pile)
            let lost = w.snow.coat.heights.indices.filter { once.coat.heights[$0] != w.snow.coat.heights[$0] }.map { once.coat.x($0) }
            guard let from = lost.min(), let to = lost.max() else {
                check(false, "ear: \(skin) \(side): a flick sheds snow")
                continue
            }
            middles.append((from + to) / 2)
            check(to - from < 50 && to < 95, "ear: only around that ear, not from \(from) to \(to)")
            let least = lost.map { once.coat.height($0) / w.snow.coat.height($0) }.min()!
            check(least > 0.4 && least < 0.85, "ear: and only some of it, \(least) left")
            check((1...5).contains(once.crumbs.count) && once.crumbs.allSatisfy { $0.vx * side > 0 },
                  "ear: a few bits fly outward, \(once.crumbs.count)")
            check(once.shed == nil && once.ledge == w.snow.ledge, "ear: it is no shake")
            let deepest = lost.map { w.snow.coat.height($0) - once.coat.height($0) }.max()!
            check(deepest > 1.5 && deepest <= 3, "ear: never more than three units deep, got \(deepest)")
            check(lost.allSatisfy { x in pile.onHead[Int((x - SnowPile.left) / SnowPile.step)] }, "ear: only off the head")
            var later = once
            for _ in 0..<Int(0.7 / tick) { later.advance(dt: tick, asleep: true, alert: 0, stageTaken: false, opening: false) }
            check(later.crumbs.isEmpty, "ear: what jumped off is gone in a moment")
            var twice = once
            flick(&twice, side, pile)
            check(twice.coat != once.coat && twice.crumbs.count > once.crumbs.count, "ear: a second flick sheds again")

            let heights = pile.heights(w.snow.coat), rest = pile.flicked(heights, 0), up = pile.flicked(heights, side)
            check(rest.floor == pile.floor && rest.heights == heights, "ear: at rest the snow lies as it did")
            let moved = pile.floor.indices.filter { up.floor[$0] != pile.floor[$0] }.map(SnowPile.x)
            check(!moved.isEmpty && moved.max()! < 95 && moved.max()! - moved.min()! < 50, "ear: what is left goes with the ear")
            check(pile.floor.indices.allSatisfy { i in
                guard let was = pile.floor[i], let now = up.floor[i] else { return true }
                return now - up.heights[i] >= was - heights[i] - 0.01 || up.heights[i] == 0
            }, "ear: no snow is lifted above where it lay")
        }
        check(middles.count == 2 && middles[0] > middles[1] + 10, "ear: each side its own, \(middles)")
        var bare = Snow()
        flick(&bare, 1, pile)
        check(bare.crumbs.isEmpty, "ear: nothing to shed without snow")
        var up = w
        up.step(asleep: false, alert: 0.5)
        let shaking = up.snow
        flick(&up.snow, 1, pile)
        check(up.snow == shaking, "ear: the whole shake keeps its own rule")
    }
}

// One flake more and the picture changes where it fell, nowhere else, also when it joins two patches into one.
func coatPictureTests() {
    let spec = BuiltinSkins.spec(.black), pile = SnowPile(spec)
    func picture(_ snow: Snow) -> [UInt8] {
        let c = CGContext(data: nil, width: 340, height: 200, bitsPerComponent: 8, bytesPerRow: 340 * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x: 0, y: 200)
        c.scaleBy(x: 2, y: -2)
        c.translateBy(x: 0, y: 24)
        SnowRenderer.drawCat(in: c, pose: asleepPose(), spec: spec, headroom: 24, layers: nil, SnowScene(snow, room: 400).map { ($0, pile) })
        return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: 340 * 200 * 4))
    }
    var w = Weather(), before = picture(w.snow), known = 0, shown = w.snow.shown, far = 0, worst = 0
    for _ in 0..<Int(30 / tick) {
        w.step()
        guard w.snow.shown.coat != shown.coat else { continue }
        shown = w.snow.shown
        let hits = w.landed[known...].map { $0.position($0.life).x }, after = picture(w.snow)
        known = w.landed.count
        for x in 0..<340 where !hits.contains(where: { abs($0 - CGFloat(x) / 2) < 30 }) {
            for y in 0..<200 {
                let i = (y * 340 + x) * 4, change = (0..<3).map { abs(Int(after[i + $0]) - Int(before[i + $0])) }.max()!
                worst = max(worst, change)
                if change > 20 { far += 1 }
            }
        }
        before = after
    }
    check(far == 0, "coat: away from the flakes nothing changes, \(far) pixels do, by up to \(worst)")
}

// Drawing hooks: the cat itself must come out exactly as without them.
func coverHookTests() {
    var order: [String] = []
    let c = CGContext(data: nil, width: 224, height: 190, bitsPerComponent: 8, bytesPerRow: 224 * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 0, y: 190)
    c.scaleBy(x: 1, y: -1)
    CatRenderer.draw(in: c, pose: asleepPose(), spec: BuiltinSkins.spec(.black), headroom: 24,
                     overBody: { _ in order.append("body") }, overHead: { _ in order.append("head") })
    check(order == ["body", "head"], "cover: drawn after the body and after the head")
    let bytes = Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: 224 * 190 * 4))
    check(bytes == render(asleepPose()), "cover: the cat is unchanged")
}

func flakeTests() {
    var gentle = Weather()
    gentle.run(40)
    let born = gentle.born
    check(born.count > 200, "flakes: they come while it snows")
    let early = born.filter { $0.born < 8 }.count, late = born.filter { $0.born >= 32 }.count
    check(early * 2 < late, "flakes: few at first")
    for f in born {
        let start = f.position(0), end = f.position(f.life)
        check(start.y == -98 && end.y > start.y, "flakes: they fall")
        check(end.x > Snowfall.left - 8 && end.x < Snowfall.right + 8, "flakes: they stay near the cat")
    }
    let edge = born.filter { $0.x < Snowfall.left + 50 }.count, middle = born.filter { abs($0.x) < 25 }.count
    check(edge * 3 < middle, "flakes: they thin out toward the side instead of ending in a line")

    var sky = SnowSky(random: Seeded()), up: [Flake] = [], down = 0
    for i in 0..<600 { up += sky.advance(now: Double(i) / 60, perSecond: 5, top: -90) { _ in (72, .ledge) } }
    for i in 0..<1200 {
        let now = 10 + Double(i) / 60
        check(sky.advance(now: now, perSecond: 0, top: -90) { _ in (72, .ledge) }.isEmpty, "flakes: none when it stops")
        for f in sky.landed(now: now) {
            check(f.born + Double(f.life) <= now, "flakes: down only when the fall is over")
            down += 1
        }
    }
    check(down == up.count && down > 30, "flakes: each lands once, also after it stops")
    _ = sky.advance(now: 31, perSecond: 60, top: -90) { _ in (72, .ledge) }
    _ = sky.advance(now: 31.2, perSecond: 60, top: -90) { _ in (72, .ledge) }
    sky.clear()
    check(sky.landed(now: 60).isEmpty, "flakes: none land where the cat has left")
}

func ledgeTests() {
    var one = Snow()
    one.land(flake(at: -50), room: 400)
    check(one.ledge.height(-50) > 0.1 && one.ledge.height(-62) == 0 && one.ledge.height(-38) == 0, "ledge: a flake leaves a speck where it lands")

    var w = Weather()
    w.run(120)
    let xs = stride(from: Snowfall.left, through: 20, by: 1).map { w.snow.ledge.height($0) }
    check(xs.max()! > 5 && xs.max()! < 8, "ledge: a thick cover in the end, got \(xs.max()!)")
    check(zip(xs, xs.dropFirst()).allSatisfy { abs($0 - $1) < 0.6 }, "ledge: no steps in it")
    let far = xs.prefix(15).max()!, mid = xs[70], near = xs[140]
    check(far < 0.25 && mid < near && near > 4.5, "ledge: thins out to nothing on the left: \(far) \(mid) \(near)")
    var short = Weather(room: 60)
    short.run(120)
    check(short.snow.ledge.height(-61) == 0 && short.snow.ledge.height(-40) > 3, "ledge: ends where the window does")
}

// On its own perch the cat has nothing out to the left for snow to lie on, so little falls there.
func perchSnowTests() {
    var perch = Weather(room: 54, fall: .perch), window = Weather()
    perch.run(120)
    window.run(120)
    let left = perch.born.map(\.x).min()!, board = ShelfSpec.board.minX
    check(left < board - 15 && left > board - 40, "perch snow: it falls a little past the board, to \(left)")
    check(perch.born.allSatisfy { $0.x <= Snowfall.right }, "perch snow: and as far as ever on the right")
    let over = { (w: Weather) in CGFloat(w.born.filter { (0...150).contains($0.x) }.count) }
    check(abs(over(perch) / over(window) - 1) < 0.12, "perch snow: as thick over the cat as on a window, \(over(perch)) and \(over(window))")
    check(abs(perch.snow.depth - window.snow.depth) < 0.3, "perch snow: the same coat, \(perch.snow.depth) and \(window.snow.depth)")
    let edge = perch.born.filter { $0.x < board - 20 }.count, inside = perch.born.filter { (0...20).contains($0.x) }.count
    check(edge * 3 < inside, "perch snow: it thins out, \(edge) and \(inside)")
}

// Drawn a few times a second at most, however thick it falls, and only when something has landed.
func shownSnowTests() {
    var w = Weather(), drawn = w.snow.shown, changes = 0
    for _ in 0..<Int(20 / tick) {
        w.step()
        if w.snow.shown != drawn { changes += 1 }
        drawn = w.snow.shown
    }
    check(changes > 20 && changes <= 80, "shown: redrawn at most four times a second, \(changes) in 20 s")
    check(!drawn.ledge.isEmpty && !drawn.coat.isEmpty, "shown: both the ledge and the coat")
}

// A pointer drawn through the snow, frame by frame, over the flat cat of `Weather` or past it.
private func stroke(_ snow: inout Snow, from a: CGPoint, to b: CGPoint, seconds: CGFloat) {
    let frames = max(1, Int((seconds / tick).rounded()))
    var last = a
    for n in 1...frames {
        let u = CGFloat(n) / CGFloat(frames)
        let next = CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u)
        let coat = snow.coat
        snow.brush(from: last, to: next, seconds: seconds / CGFloat(frames)) { x in x > 25 ? (40 - coat.height(x), 40) : nil }
        last = next
    }
}

func brushTests() {
    var full = Weather()
    full.run(90)
    let before = full.snow
    let left = { (s: Snow, x: CGFloat) in s.ledge.height(x) / before.ledge.height(x) }

    var slow = before
    stroke(&slow, from: CGPoint(x: -90, y: 70), to: CGPoint(x: -30, y: 70), seconds: 0.6)
    check(left(slow, -60) < 0.1, "brush: a slow stroke clears the ledge, left \(left(slow, -60))")
    check(left(slow, -110) == 1 && left(slow, -10) == 1, "brush: only where it went")
    check(slow.coat == before.coat, "brush: the cat's snow has no part in it")
    check(slow.shown.ledge == slow.ledge, "brush: it shows at once")
    check(!slow.crumbs.isEmpty && slow.crumbs.count <= 60, "brush: some of it flies up, got \(slow.crumbs.count)")

    var quick = before
    stroke(&quick, from: CGPoint(x: -60, y: -140), to: CGPoint(x: -60, y: 260), seconds: 0.12)
    check(left(quick, -60) > 0.6 && left(quick, -60) < 0.98, "brush: a quick crossing leaves a shallow mark, left \(left(quick, -60))")

    var still = before
    stroke(&still, from: CGPoint(x: -60, y: 69), to: CGPoint(x: -60, y: 69), seconds: 2)
    check(still.ledge == before.ledge && still.crumbs.isEmpty, "brush: a pointer at rest digs no hole")
    stroke(&still, from: CGPoint(x: -90, y: 40), to: CGPoint(x: -30, y: 40), seconds: 0.6)
    stroke(&still, from: CGPoint(x: -90, y: 90), to: CGPoint(x: -30, y: 90), seconds: 0.6)
    check(still.ledge == before.ledge, "brush: past it above or below, nothing moves")

    let edge = stride(from: CGFloat(-80), to: -40, by: 1).map { quick.ledge.height($0) }
    check(zip(edge, edge.dropFirst()).allSatisfy { abs($0 - $1) < 0.7 }, "brush: the mark has soft edges")

    // Skimming the top takes the top.
    var skim = before
    stroke(&skim, from: CGPoint(x: -90, y: 61), to: CGPoint(x: -30, y: 61), seconds: 0.6)
    check(left(skim, -60) > 0.2 && left(skim, -60) < 0.95, "brush: skimming takes only the top, left \(left(skim, -60))")

    // The cat's own snow, and the cat none the wiser.
    var stroked = before
    stroke(&stroked, from: CGPoint(x: 70, y: 34), to: CGPoint(x: 110, y: 34), seconds: 0.5)
    check(stroked.coat.height(90) < 0.1 * before.coat.height(90), "brush: a slow stroke clears the cat's back")
    check(stroked.coat.height(45) == before.coat.height(45) && stroked.ledge == before.ledge, "brush: and no more than that")
    check(stroked.shed == nil && stroked.falling, "brush: it is no shake, and the snow goes on")

    // Waking takes what the pointer left, and the ledge can still be brushed while the cat is up.
    var up = full
    up.snow = stroked
    up.step(asleep: false, alert: 0.1)
    check(up.snow.shed?.coat == stroked.coat, "brush: the cat then shakes off what is left")
    stroke(&up.snow, from: CGPoint(x: -90, y: 70), to: CGPoint(x: -30, y: 70), seconds: 0.6)
    check(up.snow.ledge.height(-60) < 0.6 && up.snow.shed?.coat == stroked.coat, "brush: the ledge is there to brush, shake or no shake")

    // New snow mends it, and the crumbs are soon gone.
    var mended = full
    mended.snow = slow
    mended.run(2.5)
    check(mended.snow.crumbs.isEmpty, "brush: what flew up is down again")
    mended.run(90)
    check(mended.snow.ledge.height(-60) > 0.8 * before.ledge.height(-60), "brush: falling snow fills it in again")

    var none = Snow()
    stroke(&none, from: CGPoint(x: -90, y: 70), to: CGPoint(x: 110, y: 34), seconds: 0.6)
    check(none.crumbs.isEmpty && none.ledge.isEmpty && none.coat.isEmpty, "brush: no snow, nothing to brush")
    check(SnowScene(none, room: 100) == nil, "brush: and nothing to draw")
    var last = slow
    last.leaveLedge()
    check(SnowScene(last, room: 100) != nil, "brush: crumbs are drawn until they are gone")
}

// The strokes both builds answer for, ambience/replays/brush.json.
func brushReplayTests(_ ambience: URL) {
    struct Replay: Decodable {
        struct Stroke: Decodable { var name: String, from, to: [CGFloat], seconds: CGFloat, heights: [[CGFloat]] }
        var tolerance, depth, stepsPerSecond: CGFloat, strokes: [Stroke]
    }
    guard let data = try? Data(contentsOf: ambience.appendingPathComponent("replays/brush.json")),
          let replay = try? JSONDecoder().decode(Replay.self, from: data), replay.strokes.count == 4 else {
        check(false, "brush replay: can't be read")
        return
    }
    var even = SnowBed.ledge
    for x in stride(from: Snowfall.left + 1, to: CGFloat(CatGeometry.cornerX), by: 1) { even.land(x, 60) { _ in replay.depth } }
    let ledge = CGFloat(CatGeometry.cornerY)
    for stroke in replay.strokes {
        var bed = even, last = CGPoint(x: stroke.from[0], y: stroke.from[1])
        let steps = Int((stroke.seconds * replay.stepsPerSecond).rounded())
        for n in 1...steps {
            let u = CGFloat(n) / CGFloat(steps), lying = bed
            let next = CGPoint(x: stroke.from[0] + (stroke.to[0] - stroke.from[0]) * u, y: stroke.from[1] + (stroke.to[1] - stroke.from[1]) * u)
            _ = bed.brush(from: last, to: next, seconds: stroke.seconds / CGFloat(steps)) { (ledge - lying.height($0), ledge) }
            last = next
        }
        let worst = stroke.heights.map { abs(bed.height($0[0] + 0.5) - $0[1]) }.max()!
        check(worst <= replay.tolerance, "brush replay: \(stroke.name) is off by \(worst)")
    }
}

// Where it always snows: a little lies on a cat that is up too, and only a nap is worth a shake.
func alwaysSnowTests() {
    var w = Weather(always: true)
    w.run(50, asleep: false, alert: 1)
    check(w.snow.depth > 0.3 && w.snow.depth <= Snow.light, "always: a little on a cat that is up, got \(w.snow.depth)")
    check(!w.snow.burdens, "always: which is nothing it has to get rid of first")
    w.run(240, asleep: false, alert: 1)
    let up = w.snow
    check(up.depth > 0.9 * Snow.light && up.coat.heights.max()! <= Snow.light + 0.01, "always: and never more than that, \(up.depth)")
    check(up.ledge.height(-20) > 4 && up.ledge.heights.max()! < 8, "always: the ledge is heaped up and stays")

    var nap = w, slept: CGFloat = 0
    while nap.snow.depth < Snow.deep && slept < 120 { nap.step(); slept += tick }
    check(slept > 17 && slept < 28, "always: a nap is worth a shake after as long as it ever was, \(slept)")
    var doze = w
    doze.run(6)
    check(doze.snow.depth > up.depth, "always: it goes on from what there is")
    doze.run(4, asleep: false, alert: 1)
    check(doze.snow.shed == nil && doze.snow.depth > 0.8 * Snow.light && doze.snow.depth <= Snow.light + 0.01,
          "always: no shake after a short doze, \(doze.snow.depth)")
    nap.run(60)
    check(nap.snow.depth > 0.95 * Snow.full, "always: a full coat in the end")
    nap.step(asleep: false, alert: 0.1)
    check(nap.snow.shed?.shakes == true, "always: and that it shakes off")
    nap.run(3, asleep: false, alert: 1)
    check(nap.snow.depth < 1 && nap.snow.falling, "always: it snows on")

    w.step(asleep: false, alert: 1, hunt: 0.3)
    check(w.snow.shed?.shakes == false && w.snow.coat.isEmpty, "always: off it comes for the hunt")
    w.run(5, asleep: false, alert: 1, hunt: 1)
    check(w.snow.coat.isEmpty, "always: and none stays on while it lasts")

    var moved = up
    moved.moveLedge(room: 60, shelf: nil)
    check(moved.ledge.height(-62) == 0 && abs(moved.ledge.height(-30) - up.ledge.height(-30)) < 0.5, "always: the ledge's snow comes along as far as there is a ledge")
    var guest = Weather(always: true)
    guest.run(120, asleep: false, alert: 1)
    guest.step(asleep: false, alert: 1, taken: true, opening: true)
    check(!guest.snow.ready, "always: a guest waits for a cat with a little on it as well")
    guest.run(1, asleep: false, alert: 1, taken: true, opening: true)
    check(guest.snow.ready, "always: not for long")
}

// Snow on the head goes where the head goes.
func carriedSnowTests(_ skins: URL) {
    for name in ["black", "siberian"] {
        let spec = try! SkinSpec.parse(Data(contentsOf: skins.appendingPathComponent("\(name).meltycat"))), pile = SnowPile(spec)
        check(pile.carried(asleepPose(), 24).isIdentity, "\(name): nothing is carried off while the head lies where it lay")
        var nod = asleepPose()
        nod.grooveNod = 1
        nod.grooveTilt = 1
        for (what, pose) in [("nodding", nod), ("up", Pose.awake)] {
            let move = pile.carried(pose, 24), coat = evenCoat(6), x: CGFloat = 50
            check(!move.head.isIdentity, "\(name) \(what): it moves")
            guard let spot = pile.place(x, Snow.Shown(coat: coat), move) else { check(false, "\(name) \(what): something to land on"); continue }
            let there = CGPoint(x: spot.column, y: pile.surface(spot.column, coat)!).applying(move.head)
            check(abs(there.x - x) <= 1 && abs(there.y - spot.y) < 0.01, "\(name) \(what): a flake comes down on the snow where it is now")
            let parts = pile.parted(pile.floor, pile.heights(coat))
            let twice = pile.onHead.indices.filter { !pile.onHead[$0] && parts.head[$0] > 0 }
            check(twice.isEmpty && parts.back.contains { $0 > 1 } && parts.head.contains { $0 > 1 }, "\(name) \(what): one part goes along, one stays")
        }
    }
}

// Thick snow on a cat that dozes to music: what lies behind its head stands still, however the head goes in front of it.
func seamSnowTests(_ skins: URL) {
    let w = 340, h = 200
    func picture(_ draw: (CGContext) -> Void) -> [UInt8] {
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x: 0, y: CGFloat(h))
        c.scaleBy(x: 2, y: -2)
        c.translateBy(x: 0, y: 24)
        draw(c)
        return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: w * h * 4))
    }
    for name in ["black", "orange-tabby", "siberian"] {
        let spec = try! SkinSpec.parse(Data(contentsOf: skins.appendingPathComponent("\(name).meltycat"))), pile = SnowPile(spec)
        var snow = Weather()
        snow.run(75)
        let seam = Int(SnowPile.x(pile.onHead.firstIndex(of: false)!) * 2)
        let beat = (0..<24).map { n -> (snowed: [UInt8], head: [UInt8]) in
            var pose = asleepPose()
            let t = 2 * CGFloat.pi * CGFloat(n) / 24
            pose.grooveNod = max(0, sin(t))
            pose.grooveTilt = sin(t / 2 + 0.5)
            return (picture { SnowRenderer.drawCat(in: $0, pose: pose, spec: spec, headroom: 24, layers: nil, SnowScene(snow.snow, room: 400).map { ($0, pile) }) },
                    picture { c in CatRenderer.draw(in: c, pose: pose, spec: spec, headroom: 24, overBody: { $0.clear(CGRect(x: 0, y: -24, width: 170, height: 100)) }) })
        }
        var moved = 0
        for x in seam - 12..<seam + 30 {
            for i in stride(from: x * 4, to: w * 150 * 4, by: w * 4) {
                let bare = beat.filter { $0.head[i + 3] == 0 }
                if let first = bare.first, bare.contains(where: { f in (0..<4).contains { abs(Int(f.snowed[i + $0]) - Int(first.snowed[i + $0])) > 12 } }) { moved += 1 }
            }
        }
        check(moved == 0, "\(name) seam: behind the nodding head the snow stands still, \(moved) pixels don't")
    }
}

// With the head up a little lies on the far cheek as well, and it is gone once the head is down.
func cheekSnowTests(_ skins: URL) {
    for name in ["black", "orange-tabby", "siberian"] {
        let spec = try! SkinSpec.parse(Data(contentsOf: skins.appendingPathComponent("\(name).meltycat"))), pile = SnowPile(spec)
        check(pile.carried(asleepPose(), 24).shows == 0, "\(name) cheek: hidden while it sleeps")
        let up = pile.carried(.awake, 24)
        let move = up.cheek
        check(up.shows == 1, "\(name) cheek: shows on a cat that is up")
        var snow = Snow(), sky = SnowSky(random: Seeded()), spots: [CGPoint] = []
        for n in 0..<Int(120 / tick) {
            let now = Double(n) * Double(tick), shown = snow.shown
            snow.advance(dt: tick, asleep: false, alert: 1, stageTaken: false, opening: false, always: true)
            _ = sky.advance(now: now, perSecond: snow.flakesPerSecond, top: -98, inFront: 0) { x in pile.place(x, shown, up).map { ($0.y, .cat) } ?? (72, .ledge) }
            for f in sky.landed(now: now) {
                snow.land(f, room: 400) { x in
                    let spot = pile.place(x, shown, up)
                    if let spot, spot.cheek { spots.append(CGPoint(x: x, y: spot.y)) }
                    return spot
                }
            }
        }
        let ear = pile.floor.indices.filter { pile.floor[$0] != nil }.map { CGPoint(x: SnowPile.x($0), y: pile.floor[$0]!).applying(up.head) }.first!
        let deepest = pile.cheekHeights(snow.cheek).max()!
        check(spots.count > 3 && spots.allSatisfy { $0.x < ear.x + 8 && $0.y > ear.y }, "\(name) cheek: flakes land on it, below the far ear, \(spots.count)")
        check(deepest > 1 && deepest < 4 && snow.cheek.heights.max()! <= Snow.cheekFull + 0.01, "\(name) cheek: it stays thin, \(deepest)")

        var brushed = snow, last: CGPoint?
        for _ in 0..<4 {
            for d in stride(from: CGFloat(-60), through: 60, by: 2) {
                guard let floor = pile.lyingOnCheek(85 + d, snow.cheek)?.floor else { continue }
                let p = CGPoint(x: 85 + d, y: floor).applying(move)
                if let last {
                    brushed.brush(from: last, to: p, seconds: tick, carried: (up, { pile.isHead($0) }, { [cheek = brushed.cheek] in pile.lyingOnCheek($0, cheek) })) { _ in nil }
                }
                last = p
            }
        }
        check(pile.cheekHeights(brushed.cheek).max()! < deepest / 3, "\(name) cheek: the pointer brushes it off")

        var hunting = snow
        hunting.advance(dt: tick, asleep: false, alert: 1, hunt: 0.3, stageTaken: false, opening: false, always: true)
        check(hunting.cheek.isEmpty && hunting.shed?.cheek.isEmpty == false, "\(name) cheek: it comes off with the rest")
        // Lying down takes about half a second: the cheek's snow slides, then comes off in bits from the bottom up.
        var bits: [Snow.Crumb] = [], bare = Snow(), before = snow.crumbs.count
        for n in 0...Int(0.5 / tick) {
            var pose = asleepPose()
            pose.alert = max(0, 1 - CGFloat(n) * tick / 0.48)
            let down = pile.carried(pose, 24)
            snow.advance(dt: tick, asleep: true, alert: pose.alert, stageTaken: false, opening: false, always: true)
            snow.slide(down) { pile }
            bare.slide(down) { pile }
            if snow.crumbs.count > before { bits += snow.crumbs.suffix(snow.crumbs.count - before) }
            before = snow.crumbs.count
            if abs(pose.alert - 0.75) < 0.02 {
                let plain = CatRenderer.headMove(pose, from: .awake, headroom: 24, longhair: pile.longhair)
                let at = CGPoint(x: 85, y: 20).applying(down.cheek), still = CGPoint(x: 85, y: 20).applying(up.cheek.concatenating(plain))
                check(down.shows > 0.9 && at.x < still.x - 0.5 && at.y > still.y + 1, "\(name) cheek: it slides before it thins, \(at) \(still)")
            }
            if pose.alert < 0.5 { check(down.shows == 0, "\(name) cheek: bare from halfway down") }
        }
        check((2...6).contains(bits.count) && zip(bits, bits.dropFirst()).allSatisfy { $0.y > $1.y - 3 }, "\(name) cheek: some bits come off it, the lowest first, \(bits.map(\.y))")
        check(bits.allSatisfy { $0.vx < 0 && $0.vy > 0 && $0.x < ear.x + 8 }, "\(name) cheek: outward and down")
        check(bare.crumbs.isEmpty, "\(name) cheek: none off a bare one")
        for _ in 0..<Int(2 / tick) { snow.advance(dt: tick, asleep: true, alert: 0, stageTaken: false, opening: false, always: true); snow.slide(pile.carried(asleepPose(), 24)) { pile } }
        check(snow.crumbs.isEmpty, "\(name) cheek: and the bits are soon gone")
        check(snow.cheek.isEmpty && snow.shown.cheek.isEmpty && !snow.coat.isEmpty, "\(name) cheek: gone once the cat is down")
    }
}

// Lying snow is painted when it changes, not with every step of the tail.
func snowPictureTests(_ skins: URL) {
    for (name, scale) in [("black", 2), ("siberian", 1.3)] as [(String, CGFloat)] {
        let spec = try! SkinSpec.parse(Data(contentsOf: skins.appendingPathComponent("\(name).meltycat"))), pile = SnowPile(spec)
        let w = Int(420 * scale), h = Int(130 * scale), origin = CGPoint(x: 230 * scale, y: 24 * scale)
        let layers = CatRenderer.Layers(pixelScale: scale, offset: origin)
        func picture(_ pose: Pose, _ snow: Snow, _ layers: CatRenderer.Layers?) -> [UInt8] {
            let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.translateBy(x: origin.x, y: CGFloat(h) - origin.y)
            c.scaleBy(x: scale, y: -scale)
            let scene = SnowScene(snow, room: 400)!
            SnowRenderer.drawLedge(in: c, scene, layers: layers)
            SnowRenderer.drawCat(in: c, pose: pose, spec: spec, headroom: 24, layers: layers, (scene, pile))
            return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: w * h * 4))
        }
        func off(_ a: [UInt8], _ b: [UInt8]) -> (worst: Int, many: Int) {
            let apart = zip(a, b).map { abs(Int($0) - Int($1)) }
            return (apart.max()!, apart.filter { $0 > 32 }.count)
        }
        for asleep in [true, false] {
            let what = "\(name) \(asleep ? "asleep" : "up")"
            var weather = Weather(always: true)
            weather.run(90, asleep: asleep, alert: asleep ? 0 : 1)
            var pose = asleep ? asleepPose() : Pose.awake
            for n in 1...3 {
                let (worst, _) = off(picture(pose, weather.snow, layers), picture(pose, weather.snow, nil))
                // Snow is eight layers, each rounded on its own.
                check(worst <= 10, "\(what) pictures: frame \(n) looks as painted directly, off by \(worst)")
            }
            let painted = layers.snowPaints
            for n in 0..<8 {
                pose.swing = CGFloat(n)
                _ = picture(pose, weather.snow, layers)
            }
            check(layers.snowPaints == painted, "\(what) pictures: a swaying tail has no snow painted again, \(layers.snowPaints - painted)")
            var nods = (worst: 0, many: 0)
            for n in 0..<12 {
                pose.grooveNod = max(0, sin(CGFloat(n) * 0.52))
                pose.grooveTilt = sin(CGFloat(n) * 0.26 + 0.5)
                let apart = off(picture(pose, weather.snow, layers), picture(pose, weather.snow, nil))
                nods = (max(nods.worst, apart.worst), max(nods.many, apart.many))
            }
            check(layers.snowPaints == painted, "\(what) pictures: nor does music, \(layers.snowPaints - painted)")
            check(nods.many < 1400, "\(what) pictures: nodding, the snow is where it would be painted, \(nods)")
            pose = asleep ? asleepPose() : .awake
            weather.snow.leaveLedge()
            _ = picture(pose, weather.snow, layers)
            check(layers.snowPaints == painted, "\(what) pictures: no snow on the ledge, nothing to paint")
            weather.snow.land(Flake(x: -40, top: 0, land: 72, ground: .ledge, speed: 20, sway: 0, phase: 0, radius: 3, born: 0), room: 400)
            for _ in 0..<Int(0.3 / tick) { weather.snow.advance(dt: tick, asleep: asleep, alert: asleep ? 0 : 1, stageTaken: false, opening: false, always: true) }
            _ = picture(pose, weather.snow, layers)
            check(layers.snowPaints == painted + 1, "\(what) pictures: a flake on the ledge has only the ledge painted, \(layers.snowPaints - painted)")
        }
    }
}

// What a cat wears may reach past the side of the picture, as a scarf's hand does.
func farReachingSnowTests() {
    for (name, path) in [("right", "M -10 -40 L 160 -60 L 160 -50 L 10 -30 Z"), ("left", "M 10 -40 L -160 -60 L -160 -50 L -10 -30 Z")] {
        let json = ##"""
        {"format": "meltycat-skin", "formatVersion": 1, "name": "Far", "body": "shorthair", "marks": [],
         "palette": {"coat": "#303040", "iris": "#CFF54F", "pupil": "#19191D", "eyelid": "#9AAB4F", "whisker": "#9FA2A5F0", "crease": "#838A8CD7", "mouth": "#702A36"},
         "accessories": [{"part": "head", "space": "head", "color": "#303040", "path": "\##(path)"}]}
        """##
        let pile = SnowPile(try! SkinSpec.parse(Data(json.utf8))), moved = pile.carried(.awake, 24)
        check(moved.headFit?.count == SnowPile.count && moved.cheekFit?.count == SnowPile.count, "far to the \(name): the snow is fitted to it")
    }
}

// What lies on the back and reaches past the coat's right end, as an instrument does: the snow thins out there too.
func snowEndTests() {
    let json = ##"""
    {"format": "meltycat-skin", "formatVersion": 1, "name": "Zither", "body": "shorthair", "marks": [],
     "palette": {"coat": "#303040", "iris": "#CFF54F", "pupil": "#19191D", "eyelid": "#9AAB4F", "whisker": "#9FA2A5F0", "crease": "#838A8CD7", "mouth": "#702A36"},
     "accessories": [{"part": "body", "space": "body", "color": "#303040", "path": "M 90 24 L 200 4 L 200 24 L 90 50 Z"}]}
    """##
    let heights = SnowPile(try! SkinSpec.parse(Data(json.utf8))).heights(evenCoat(10))
    check(heights[heights.count - 40] > 5, "past the corner the snow lies on what reaches there")
    check(heights.last! < 0.5, "at its right end the snow has thinned out, \(heights.last!)")
}

// A small heap, as at the foot of an antler, moves as one; fitted spot by spot it would be bent into a hook.
func smallHeapSnowTests() {
    let antlers = ##"""
    {"format": "meltycat-skin", "formatVersion": 1, "name": "Antlers", "body": "shorthair", "marks": [],
     "palette": {"coat": "#303040", "iris": "#CFF54F", "pupil": "#19191D", "eyelid": "#9AAB4F", "whisker": "#9FA2A5F0", "crease": "#838A8CD7", "mouth": "#702A36"},
     "accessories": [
       {"part": "head", "space": "head", "depth": 4, "color": "#805030", "path": "M -24 -62 L -18 -62 L -6 -28 L -14 -28 Z"},
       {"part": "head", "space": "head", "depth": 4, "color": "#805030", "path": "M 24 -62 L 18 -62 L 6 -28 L 14 -28 Z"}]}
    """##
    let pile = SnowPile(try! SkinSpec.parse(Data(antlers.utf8))), heights = pile.heights(evenCoat(4))
    var heaps: [Range<Int>] = [], start: Int?
    for i in 0...heights.count {
        if i < heights.count, pile.onHead[i], heights[i] > 0.5 { start = start ?? i } else if let from = start { heaps.append(from..<i); start = nil }
    }
    let small = heaps.filter { (4..<24).contains($0.count) }
    check(!small.isEmpty, "antlers: there is a small heap")
    for dx in [-300, 0, 300] as [CGFloat] {
        var pose = Pose.awake
        pose.cursor.x += dx
        guard let fit = pile.carried(pose, 24).headFit else { check(false, "antlers: fitted"); continue }
        let bent = small.map { heap in
            let x = heap.map { fit[$0].dx }, y = heap.map { fit[$0].dy }
            return max(x.max()! - x.min()!, y.max()! - y.min()!)
        }
        check(bent.allSatisfy { $0 < 0.6 }, "antlers: a small heap keeps its shape looking \(dx), bent by \(bent)")
    }
}

// A hood goes further than the head when the cat looks round, and the snow stays on it.
func hoodSnowTests() {
    let hood = ##"""
    {"format": "meltycat-skin", "formatVersion": 1, "name": "Hood", "body": "shorthair", "marks": [],
     "palette": {"coat": "#303040", "iris": "#CFF54F", "pupil": "#19191D", "eyelid": "#9AAB4F", "whisker": "#9FA2A5F0", "crease": "#838A8CD7", "mouth": "#702A36"}, "accessories": [
      {"part": "head", "space": "head", "depth": 14, "color": "#303040", "path": "M -36 -6 L -26 -46 L -12 -30 L 12 -30 L 26 -46 L 36 -6 L 30 26 L -30 26 Z"}]}
    """##
    let spec = try! SkinSpec.parse(Data(hood.utf8))
    let pile = SnowPile(spec), coat = evenCoat(4)
    for (dx, dy) in [(-300, 0), (300, 0), (0, -300), (0, 300)] as [(CGFloat, CGFloat)] {
        var pose = Pose.awake
        pose.cursor.x += dx
        pose.cursor.y += dy
        let moved = pile.carried(pose, 24), outline = SnowPile.tops(spec, pose).head
        let off = pile.onHead.indices.compactMap { i -> CGFloat? in
            guard pile.onHead[i], pile.heights(coat)[i] > 2, let y = pile.floor[i] else { return nil }
            let fit = moved.headFit?[i] ?? .zero, p = CGPoint(x: SnowPile.x(i) + fit.dx, y: y + fit.dy).applying(moved.head)
            return outline.indices.compactMap { j in outline[j].map { hypot(SnowPile.x(j) - p.x, $0 - p.y) } }.min()
        }.sorted()
        check(off.count > 40 && off[off.count * 9 / 10] < 1.5, "hood: the snow stays on it looking \(dx) \(dy), off by \(off.isEmpty ? -1 : off[off.count * 9 / 10])")
    }
}

// A hammock sags, and so does the snow along it; a board's is straight, cords or no cords.
func shelfSnowTests(_ perches: URL) {
    let maple = SnowShelf(try! ShelfSpec.parse(Data(contentsOf: perches.appendingPathComponent("maple.meltyperch"))))
    let along = stride(from: CGFloat(-46), to: 140, by: 1).map { maple.top($0) }
    check(along.allSatisfy { $0 != nil && abs($0! - 72) < 1.5 }, "shelf snow: a board is level, cords and all")
    check(maple.top(-62) == nil && maple.hold(-62) == 0, "shelf snow: none beside it")
    for name in ["maple", "honey", "dipped", "branch", "sisal", "bark"] {
        let shelf = SnowShelf(try! ShelfSpec.parse(Data(contentsOf: perches.appendingPathComponent("\(name).meltyperch"))))
        check(stride(from: CGFloat(-42), to: 126, by: 1).allSatisfy { abs((shelf.top($0) ?? 0) - 72) < 3 && shelf.hold($0) > 0.9 }, "shelf snow: from end to end of \(name)")
        check(stride(from: CGFloat(-63), to: 152, by: 1).allSatisfy { (shelf.top($0) ?? 72) > 60 }, "shelf snow: none on what hangs over \(name)")
    }
    let sag = ##"""
    {"format": "meltycat-perch", "formatVersion": 1, "name": "Sag", "shapes": [
      {"color": "#aa8866", "path": "M -48 -20 L -45 -20 L -45 50 L -48 50 Z"},
      {"color": "#4488cc", "path": "M -46 48 Q 50 88 146 48 Q 50 150 -46 48 Z"}]}
    """##
    let hammock = SnowShelf(try! ShelfSpec.parse(Data(sag.utf8)))
    check(hammock.top(50)! > hammock.top(-30)! + 10 && abs(hammock.top(50)! - 68) < 1.5, "shelf snow: a hammock's goes down with it, \(hammock.top(-30)!) \(hammock.top(50)!)")
    check(abs(hammock.top(-38)! - 51.2) < 1, "shelf snow: up to the very end of the cloth, \(hammock.top(-38)!)")
    check(hammock.hold(-45) < 0.3 && hammock.top(-47) == nil, "shelf snow: and it ends at the cord")
    var w = Snow()
    for _ in 0..<2000 { w.advance(dt: tick, asleep: true, alert: 0, stageTaken: false, opening: false); w.land(flake(at: -20), room: 54, shelf: hammock) }
    check(w.ledge.height(-20) > 2, "shelf snow: and it stays on it")
    let wall = ##"""
    {"format": "meltycat-perch", "formatVersion": 1, "name": "Chair", "shapes": [
      {"color": "#aaccdd", "path": "M -20 76 L -20 -30 L 120 -30 L 120 76 Z"},
      {"color": "#aaccdd", "path": "M -25 76 C -41 60 -55 34 -62 -8 C -63 26 -60 54 -53 76 Z"},
      {"color": "#88aacc", "path": "M -54 72 L 152 72 L 152 106 L -54 106 Z"}]}
    """##
    let bird = ##"""
    {"format": "meltycat-perch", "formatVersion": 1, "name": "Bird", "shapes": [
      {"color": "#999999", "path": "M -33 -20 L -31 -20 L -31 64 L -33 64 Z"},
      {"color": "#cc3344", "path": "M -46 74 L -46 62 L -16 62 L -16 74 Z"},
      {"color": "#ffcc33", "path": "M -50 72 L 152 72 L 152 106 L -50 106 Z"}]}
    """##
    let comb = SnowShelf(try! ShelfSpec.parse(Data(bird.utf8)))
    check(stride(from: CGFloat(-36), to: -26, by: 1).allSatisfy { abs((comb.top($0) ?? 0) - 62) < 1 && comb.hold($0) > 0.9 }, "shelf snow: on what stands on the board too, cord and all")
    check(comb.hold(-17) < 0.3 && comb.hold(-45) < 0.3, "shelf snow: rounded off where that ends")
    check(comb.hold(-10) > 0.9 && comb.hold(10) > 0.99, "shelf snow: and the board beside it keeps its own")
    check(comb.piece(-30) != comb.piece(10) && comb.piece(10) == comb.piece(100), "shelf snow: each a heap of its own")
    let chair = SnowShelf(try! ShelfSpec.parse(Data(wall.utf8)))
    let seat = stride(from: CGFloat(-15), to: 115, by: 1).map { chair.top($0) ?? 0 }
    check(seat.allSatisfy { abs($0 - 72) < 1 }, "shelf snow: a back wall leaves the seat its snow")
    check(stride(from: CGFloat(-15), to: 115, by: 1).allSatisfy { chair.hold($0) > 0.99 }, "shelf snow: as much as on a board")
    check(chair.hold(-50) < 0.01 && chair.hold(-45) < 0.35, "shelf snow: it slides off the arm of a chair where that is steep")
}
