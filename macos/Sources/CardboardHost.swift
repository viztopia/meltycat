import AppKit

extension AppDelegate {
    // Room left of the cat on its window, in cat units, never past the window's or the screen's left edge.
    func cardboardRoom(_ placement: Placement) -> CGFloat? {
        guestRoom(placement).map { $0 + CrabRenderer.footprint.width }
    }

    func cardboardEnabled() -> Bool { Settings.encounterEnabled(CardboardStage.id) }

    func canPlayCardboard() -> Bool {
        guard canPlay(), let displayed, let room = cardboardRoom(displayed.placement) else { return false }
        return CardboardStage.cells(room: room) != nil
    }

    func playCardboard(asleep: Bool) {
        guard canPlayCardboard(), let displayed, let room = cardboardRoom(displayed.placement),
              let cells = CardboardStage.cells(room: room) else { return }
        let visit = CardboardVisit(at: 0, mode: .auto)
        visit.limit = cells
        cardboard = CardboardStage(visit: visit, origin: CACurrentMediaTime(), asleep: asleep)
        schedule(1.0 / 60)
    }

    // Sends the box home: a hand on it lets go and no half-made bite is kept. The cat eases back to its own pose.
    func cancelCardboard() {
        guard var stage = cardboard, stage.endedAt == nil else { return }
        let t = stage.time(CACurrentMediaTime())
        stage.visit.cancel(at: t)
        stage.grab = nil
        stage.endedAt = t
        stage.cancelled = true
        cardboard = stage
        releaseBox()
    }

    private func releaseBox() {
        animation.guestHoldsCursor = false
        if !overlay.ignoresMouseEvents { overlay.ignoresMouseEvents = true }
    }

    // One frame of the visit. Returns the scene to draw and how strongly the visit holds the cat's pose.
    func advanceCardboard(now: TimeInterval, placement: Placement?, room: CGFloat?) -> (scene: CardboardScene, weight: CGFloat)? {
        guard var stage = cardboard else { return nil }
        let cells = stage.visit.capacity
        let fits = room.map { $0 >= CardboardStage.needed(min(cells, stage.visit.limit)) } ?? false
        // Waking the cat, or switching the cardboard off, sends home a box that came to a sleeping cat; Try plays anyway.
        let woken = stage.asleep && (animation.roused || animation.playerHunting || !cardboardEnabled())
        if placement == nil || sessionLocked || screensAsleep || reduceMotion || !fits || woken {
            if placement == nil || screensAsleep {
                cardboard = nil
                releaseBox()
                return nil
            }
            cancelCardboard()
            stage = cardboard!
        }
        let t = stage.time(now)
        // The button came up where the panel never heard it, as when a drag left for another Space.
        if stage.grab != nil && NSEvent.pressedMouseButtons & 1 == 0 {
            stage.visit.finish(at: t, source: .pointer, cancel: true)
            stage.grab = nil
            animation.guestHoldsCursor = false
        }
        stage.visit.advance(to: t)
        // The box let go of the hand itself, as when it packed up after standing still.
        if stage.grab != nil && stage.visit.held == nil {
            stage.grab = nil
            animation.guestHoldsCursor = false
        }
        let finished: [CardboardVisit.Mode] = [.doneAuto, .done, .gone]
        if stage.endedAt == nil && finished.contains(stage.visit.mode) { stage.endedAt = t }
        if let ended = stage.endedAt, t - ended >= CardboardStage.blendSeconds {
            cardboard = nil
            releaseBox()
            cardboardLeft(asleep: stage.asleep)
            return nil
        }
        var scene = stage.visit.scene(longhair: spec.isLonghair)
        // A box sent home early fades out with the cat's return to its own pose.
        if stage.cancelled { scene.alpha *= stage.weight(at: t) }
        stage.scene = scene
        cardboard = stage
        return (scene, stage.weight(at: t))
    }

    // The panel lets the mouse through everywhere but the box, and only while the box can be taken or is held.
    func updateBoxHit(cursor: CGPoint, placement: Placement) {
        var take = false
        if let stage = cardboard, stage.endedAt == nil, let scene = stage.scene {
            let local = placement.localCursor(cursor)
            let area = CardboardStage.grabArea(scene.box)
            take = stage.grab != nil || (stage.visit.available && area.width > 29 && area.contains(local))
        }
        if overlay.ignoresMouseEvents == take { overlay.ignoresMouseEvents = !take }
    }

    func boxMouse(_ kind: CatView.BoxMouse, _ point: CGPoint) {
        guard var stage = cardboard, stage.endedAt == nil else { return }
        let t = stage.time(CACurrentMediaTime())
        switch kind {
        case .down:
            guard let scene = stage.scene, CardboardStage.grabArea(scene.box).contains(point),
                  stage.visit.take(at: t, source: .pointer, longhair: spec.isLonghair, visible: scene) else { return }
            stage.grab = (point.x, stage.visit.x)
            animation.guestHoldsCursor = true
        case .drag:
            guard let grab = stage.grab else { return }
            stage.visit.move(to: grab.boxX + point.x - grab.catX, at: t, source: .pointer)
        case .up:
            guard stage.grab != nil else { return }
            stage.visit.finish(at: t, source: .pointer)
            stage.grab = nil
            animation.guestHoldsCursor = false
        }
        cardboard = stage
    }

    // A visit brought by sleep starts the shared cooldown when it goes, as the crab's own visits do.
    func cardboardLeft(asleep: Bool) {
        guard asleep else { return }
        if encounters != nil { encounters!.otherLeft() } else { cardboardSleep?.left() }
    }

    // Until 0.8's slots the crab and the cardboard share one sleep roll: whoever was switched on last comes next,
    // otherwise a coin decides. Asked only when the roll has hit and the cardboard fits.
    func cardboardTakesSleep(crabFits: Bool) -> Bool {
        if !crabFits { return true }
        if let promised = sleepPromise {
            sleepPromise = nil
            return promised == CardboardStage.id
        }
        return Bool.random()
    }

    func switchedCardboard(_ on: Bool) {
        if on {
            sleepPromise = CardboardStage.id
            encounters?.promiseSleepVisit()
            cardboardSleep = BuiltInEncounters.crabIdle.map { IdleTrigger($0, firstVisitCertain: true) }
        } else {
            if sleepPromise == CardboardStage.id { sleepPromise = nil }
            cancelCardboard()
        }
    }

    // The cardboard's own roll while the crab is off, with the crab's numbers.
    func rollCardboardAlone(dt: Double, fits: Bool) {
        if cardboardSleep == nil { cardboardSleep = BuiltInEncounters.crabIdle.map { IdleTrigger($0, firstVisitCertain: false) } }
        guard cardboardSleep != nil else { return }
        let presence = cardboardSleep!.update(dt: dt, asleep: animation.asleep, deep: animation.deepAsleep, signal: .absent,
                                              guestOut: true, fits: fits, reduceMotion: reduceMotion, paused: sessionLocked)
        guard presence == .present else { return }
        cardboardSleep!.shooed()
        startSleepCardboard()
    }

    func startSleepCardboard() {
        playCardboard(asleep: true)
        if cardboard == nil { cardboardLeft(asleep: true) }
    }
}
