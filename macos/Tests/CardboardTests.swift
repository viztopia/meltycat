import CoreGraphics
import Foundation

// Replays encounters/cardboard/reference/golden.json, written from the browser reference, with the same 60 Hz mouse.
private struct Golden {
    let root: [String: Any]
    init(_ encounters: URL) {
        let url = encounters.appendingPathComponent("cardboard/reference/golden.json")
        root = (try? JSONSerialization.jsonObject(with: Data(contentsOf: url))) as? [String: Any] ?? [:]
    }
    var scenarios: [String: [String: Any]] { root["scenarios"] as? [String: [String: Any]] ?? [:] }
}

private func r4(_ v: Double) -> Double { (v * 1e4).rounded() / 1e4 }

private func numbers(_ value: Any?) -> [Double?] {
    (value as? [Any] ?? []).map { ($0 as? NSNumber)?.doubleValue }
}

private func frameNumbers(_ scene: CardboardScene) -> [String: [Double?]] {
    let b = scene.box, c = scene.pose
    let poseValues: [CGFloat] = [c.cursor.x, c.cursor.y, c.alert, c.eyeOpen, c.squint, c.chatter, c.hunt, c.brace,
                                 scene.cartonTail, c.tailMotion, c.swing, c.tailWave, c.tailWavePhase, c.tailTwitch,
                                 c.earTwitch, c.pawTuckLeft, c.pawTuckRight]
    return [
        "box": [b.x, b.y, b.a, b.flap, b.recoil, b.dent, b.pressure, CGFloat(b.column), b.wing, b.extra, b.leftWing]
            .map { Double($0) },
        "pose": poseValues.map { Double($0) },
        "head": [scene.head.x, scene.head.y, scene.head.angle].map { Double($0) },
        "fangs": scene.fangs.flatMap { [Double($0.x), Double($0.y)] },
        "lock": [Double(scene.lock)],
    ]
}

private func bitNumbers(_ bit: CardboardScene.Bit) -> [Double?] {
    [bit.i, bit.x, bit.y, bit.tilt, bit.f, bit.rise, bit.bounce, bit.tip, bit.eye, bit.right, bit.gape, bit.baby,
     bit.babyFold, bit.babyBlink].map { Double($0) } + [bit.hit.map { Double($0) }]
}

private func compare(_ name: String, _ label: String, _ got: [Double?], _ want: [Double?], defaults: [Double] = [],
                     worst: inout (Double, String)) {
    guard got.count == want.count else {
        check(false, "cardboard \(name) \(label): \(got.count) values, golden has \(want.count)")
        return
    }
    for (i, (g, w)) in zip(got, want).enumerated() {
        let expected = w ?? (i < defaults.count ? defaults[i] : nil)
        switch (g, expected) {
        case (nil, nil): continue
        case let (g?, e?):
            let d = abs(g - e)
            if d > worst.0 { worst = (d, "\(label)[\(i)] got \(g) want \(e)") }
        default:
            check(false, "cardboard \(name) \(label)[\(i)]: got \(String(describing: g)) want \(String(describing: expected))")
        }
    }
}

private func replay(_ name: String, _ scenario: [String: Any]) {
    let steps = scenario["steps"] as? [[String: Any]] ?? []
    let frames = scenario["frames"] as? [[String: Any]] ?? []
    let visit = CardboardVisit(at: 0, mode: .auto)
    var t = 0.0, next = 0.0, recorded = 0
    let dt = 1.0 / 60
    var worst = (0.0, "")
    func record() {
        guard t + 1e-9 >= next else { return }
        next += 0.1
        guard recorded < frames.count else { recorded += 1; return }
        let want = frames[recorded]
        recorded += 1
        let scene = visit.scene(longhair: false)
        let got = frameNumbers(scene)
        // Auto frames carry no box width or wing tuck: the full-width box and an untucked wing.
        let label = "t=\(want["t"] ?? "")"
        compare(name, "\(label) box", got["box"]!, numbers(want["box"]), defaults: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1],
                worst: &worst)
        for key in ["pose", "head", "fangs"] { compare(name, "\(label) \(key)", got[key]!, numbers(want[key]), worst: &worst) }
        compare(name, "\(label) lock", got["lock"]!, [(want["lock"] as? NSNumber)?.doubleValue], worst: &worst)
        let bits = want["bits"] as? [[Any]] ?? []
        check(bits.count == scene.bits.count, "cardboard \(name) \(label): \(scene.bits.count) bits, golden \(bits.count)")
        for (bit, w) in zip(scene.bits, bits) { compare(name, "\(label) bit", bitNumbers(bit), numbers(w), worst: &worst) }
        let bumps = want["bumps"] as? [[Any]] ?? []
        check(bumps.count == scene.bumps.count, "cardboard \(name) \(label): \(scene.bumps.count) bumps, golden \(bumps.count)")
        check(scene.six == ((want["six"] as? NSNumber)?.intValue == 1), "cardboard \(name) \(label): six")
    }
    for step in steps {
        if let take = (step["take"] as? NSNumber)?.doubleValue {
            while t < take { t = r4(t + dt); visit.advance(to: t); record() }
            _ = visit.take(at: t, source: .pointer)
        } else if step["drop"] != nil {
            visit.finish(at: t, source: .pointer, cancel: (step["cancel"] as? NSNumber)?.boolValue ?? false)
        } else if let speed = (step["speed"] as? NSNumber)?.doubleValue {
            let end = t + ((step["for"] as? NSNumber)?.doubleValue ?? 30)
            let until = step["until"] as? String
            let seen = visit.events.count
            while t < end - 1e-9 && !(until.map { u in visit.events.dropFirst(seen).contains { $0.type == u } } ?? false) {
                t = r4(t + dt)
                visit.move(to: visit.x + CGFloat(speed * dt), at: t, source: .pointer)
                record()
            }
        } else if let wait = (step["wait"] as? NSNumber)?.doubleValue {
            let end = t + wait
            while t < end - 1e-9 { t = r4(t + dt); visit.advance(to: t); record() }
        }
    }
    check(recorded == frames.count, "cardboard \(name): recorded \(recorded) frames, golden has \(frames.count)")
    check(worst.0 < 2e-3, "cardboard \(name): worst difference \(worst.0) at \(worst.1)")

    let wantEvents = (scenario["events"] as? [[String: Any]] ?? []).map { e -> String in
        let k = (e["k"] as? NSNumber).map { "\($0.intValue)" } ?? ""
        return "\(e["type"] as? String ?? "")\(k)@\(r4((e["t"] as? NSNumber)?.doubleValue ?? -1))"
    }
    let gotEvents = visit.events.map { "\($0.type)\($0.k.map(String.init) ?? "")@\(r4($0.t))" }
    check(gotEvents == wantEvents, "cardboard \(name) events:\n  got  \(gotEvents)\n  want \(wantEvents)")
    let end = scenario["end"] as? [String: Any] ?? [:]
    check(visit.mode.name == end["mode"] as? String, "cardboard \(name): ends in \(visit.mode.name), golden \(end["mode"] ?? "")")
    check(visit.capacity == (end["capacity"] as? NSNumber)?.intValue, "cardboard \(name): capacity \(visit.capacity)")
    check(visit.count == (end["count"] as? NSNumber)?.intValue, "cardboard \(name): count \(visit.count)")
}

// Until 0.8's slots the cardboard shares the crab's sleep roll: a sure roll, asleep for long enough, with room.
private func sleepRoll(_ encounters: URL, crabRoom: CGFloat, otherFits: Bool, takes: Bool, seconds: Double = 12)
    -> (runtime: EncounterRuntime, handedOff: Int, crabSeen: Bool) {
    let data = try! Data(contentsOf: encounters.appendingPathComponent("crab/crab.meltyencounter"))
    var runtime = EncounterRuntime(scene: try! SneakSpec.parse(data), firstVisitCertain: true)
    var handedOff = 0, crabSeen = false
    var now = 0.0
    while now < seconds {
        now += 0.1
        let step = runtime.advance(now: now, wallClock: 1_800_000_000 + now, asleep: true, deepAsleep: true,
                                   playerHunting: false, locked: false, catLooking: false, attentionOnGuest: false,
                                   bracedAtGuest: false, room: crabRoom, reduceMotion: false, otherFits: otherFits,
                                   otherTakes: { _ in takes })
        if runtime.handedOff { handedOff += 1 }
        if step.guest != nil { crabSeen = true }
    }
    return (runtime, handedOff, crabSeen)
}

func cardboardTests(_ encounters: URL) {
    let golden = Golden(encounters)
    check(golden.scenarios.count == 7, "cardboard golden has \(golden.scenarios.count) scenarios")
    for (name, scenario) in golden.scenarios.sorted(by: { $0.key < $1.key }) { replay(name, scenario) }

    // A box nobody holds, or one held still for long, packs up and goes; it fades out as it leaves, like the other exits.
    do {
        let visit = CardboardVisit(at: 0, mode: .manual)
        visit.take(at: 1, source: .pointer)
        visit.move(to: visit.x + 2, at: 1.1, source: .pointer)
        visit.finish(at: 1.2, source: .pointer)
        visit.advance(to: 1.1 + CardboardVisit.idleLeave - 0.05)
        check(visit.mode == .manual, "cardboard: an untouched box waits \(CardboardVisit.idleLeave) s")
        visit.advance(to: 1.1 + CardboardVisit.idleLeave + 0.05)
        check(visit.mode == .leaving, "cardboard: then it leaves, got \(visit.mode.name)")
        visit.advance(to: 1.1 + CardboardVisit.idleLeave + 0.4)
        check(visit.scene(longhair: false).alpha < 1, "cardboard: the leaving box fades")
        visit.advance(to: 1.1 + CardboardVisit.idleLeave + 2)
        check(visit.mode == .gone, "cardboard: and is gone, got \(visit.mode.name)")
        let held = CardboardVisit(at: 0, mode: .manual)
        held.take(at: 1, source: .pointer)
        held.advance(to: 1 + CardboardVisit.idleLeave + 1)
        check(held.mode == .manual, "cardboard: a box in hand doesn't leave after \(CardboardVisit.idleLeave) s")
        held.advance(to: 1 + CardboardVisit.heldIdleLeave + 0.05)
        check(held.mode == .leaving && held.held == nil, "cardboard: held still \(CardboardVisit.heldIdleLeave) s, it leaves")
        let auto = CardboardVisit(at: 0, mode: .auto)
        check(auto.scene(longhair: false).alpha == 1, "cardboard: the arriving box is solid")
        auto.advance(to: CardboardVisit.autoPlan.exit + 1)
        check(auto.scene(longhair: false).alpha < 0.05, "cardboard: the auto box has faded by the end of its exit")
    }

    // Named in every language the crab is named in, English as the fallback.
    do {
        let crab = try! JSONSerialization.jsonObject(with: Data(contentsOf: encounters.appendingPathComponent("crab/crab.meltyencounter")))
            as! [String: Any]
        let languages = (crab["name"] as! [String: String]).keys
        for language in languages { check(CardboardStage.names[language] != nil, "cardboard: no name in \(language)") }
        check(CardboardStage.names.count == languages.count, "cardboard: names for languages the crab doesn't have")
        check(CardboardStage.name(for: "zh-CN") == "纸箱" && CardboardStage.name(for: "xx") == "Box", "cardboard: names")
    }

    // The built-in guests are on until the user switches them off; an explicit choice is kept.
    let saved = UserDefaults.standard.dictionary(forKey: "encounterEnabled")
    let savedCrab = UserDefaults.standard.object(forKey: "encounters")
    UserDefaults.standard.removeObject(forKey: "encounterEnabled")
    UserDefaults.standard.removeObject(forKey: "encounters")
    check(Settings.encounters, "the crab is on by default")
    Settings.encounters = false
    check(!Settings.encounters, "switching the crab off is kept")
    for id in [CardboardStage.id, "paper-ball"] {
        check(Settings.encounterEnabled(id), "\(id) is on by default")
        Settings.setEncounterEnabled(id, false)
        check(!Settings.encounterEnabled(id), "switching \(id) off is kept")
    }
    check(!Settings.encounterEnabled("jump"), "an imported guest without a switch stays off")
    UserDefaults.standard.set(saved, forKey: "encounterEnabled")
    UserDefaults.standard.set(savedCrab, forKey: "encounters")

    // The room a box needs at rest, lid wing open: three cells or nothing, at most six.
    check(CardboardStage.cells(room: 114) == nil, "cardboard: no visit without room for three cells")
    check(CardboardStage.cells(room: -ShelfSpec.board.minX) == nil, "cardboard: none on a perch, as its label says")
    check(CardboardStage.cells(room: 115) == 3, "cardboard: three cells in \(CardboardStage.needed(3))")
    check(CardboardStage.cells(room: CardboardStage.needed(5)) == 5, "cardboard: five cells")
    // The finished box rests where the three-cell box arrives, clear of the cat's face, so six cells need more room.
    check(abs(CardboardStage.needed(6) - 181.125) < 0.01, "cardboard: six cells need 181.125, got \(CardboardStage.needed(6))")
    check(CardboardStage.cells(room: 1000) == 6, "cardboard: never more than six")

    let given = sleepRoll(encounters, crabRoom: 400, otherFits: true, takes: true)
    check(given.handedOff == 1 && !given.crabSeen, "cardboard takes the sleep roll it wins, once: \(given.handedOff)")
    let kept = sleepRoll(encounters, crabRoom: 400, otherFits: true, takes: false)
    check(kept.handedOff == 0 && kept.crabSeen, "the crab comes when it wins the sleep roll")
    let alone = sleepRoll(encounters, crabRoom: 400, otherFits: false, takes: true)
    check(alone.handedOff == 0 && alone.crabSeen, "the crab keeps the roll when the cardboard has no room")
    let crabless = sleepRoll(encounters, crabRoom: -20, otherFits: true, takes: false)
    check(crabless.handedOff == 1 && !crabless.crabSeen, "the cardboard comes when only it fits: \(crabless.handedOff) \(crabless.crabSeen)")
    // Its visit over, the shared cooldown holds the next roll back, through naps and wakings that would each roll.
    var after = given.runtime
    after.otherLeft()
    var rolledAgain = false
    var now = 12.0
    while now < 160 {
        now += 0.1
        let asleep = (now - 12).truncatingRemainder(dividingBy: 14) > 1
        _ = after.advance(now: now, wallClock: 1_800_000_000 + now, asleep: asleep, deepAsleep: asleep, playerHunting: false,
                          locked: false, catLooking: false, attentionOnGuest: false, bracedAtGuest: false, room: 400,
                          reduceMotion: false, otherFits: true, otherTakes: { _ in true })
        if after.handedOff { rolledAgain = true }
    }
    check(!rolledAgain, "the cooldown after the cardboard's visit holds the next sleep roll")
}
