import AppKit

extension AppDelegate {
    // Holds a guest at its very first moment while the cat gets ready. Every guest is held the same way, by its clock,
    // and none of them knows.
    func openStage(now: TimeInterval) {
        opening.update(taken: stageTaken, ready: snow.ready)
        guard opening.holding else { return }
        if scripted != nil { scriptedClock = now }
        if let stage = cardboard, stage.endedAt == nil {
            cardboard = CardboardStage(visit: stage.visit, origin: now, asleep: stage.asleep)
        }
    }

    func snowOnCat(_ scene: SnowScene?) -> (scene: SnowScene, pile: SnowPile)? {
        scene.map { ($0, pileForSkin()) }
    }

    private func pileForSkin() -> SnowPile {
        if snowPile?.skinRevision != skinRevision { snowPile = (skinRevision, SnowPile(spec)) }
        return snowPile!.pile
    }

    func advanceSnow(now: TimeInterval, placement: Placement, alert: CGFloat, ear: CGFloat, room: CGFloat, newPerch: Bool,
                     pointer: CGPoint) -> SnowScene? {
        let dt = CGFloat(min(max(now - (snowClock ?? now), 0), 0.1))
        snowClock = now
        if Settings.ambience == .snow && !reduceMotion {
            snow.advance(dt: dt, asleep: animation.asleep, alert: alert, stageTaken: stageTaken, opening: opening.holding)
        } else {
            snow.stop()
        }
        if newPerch {
            snow.leaveLedge()
            snowWindow.clear()
            snowPointer = nil
        }
        snow.twitch(ear) { pileForSkin() }
        if let last = snowPointer {
            let coat = snow.shown.coat
            snow.brush(from: last, to: pointer, seconds: dt) { pileForSkin().lying($0, coat) }
        }
        snowPointer = pointer
        let x = placement.origin.x
        let screenTop = NSScreen.screens.first { $0.frame.minX <= x && x < $0.frame.maxX }
            .map { flipToTopLeft($0.visibleFrame, primaryHeight: primaryScreenHeight).minY } ?? placement.origin.y
        let corner = CGFloat(CatGeometry.cornerX), ledge = CGFloat(CatGeometry.cornerY)
        let landed = snowWindow.update(now: now, perSecond: snow.flakesPerSecond, fall: shelfRoom == nil ? .window : .perch,
                                       placement: placement, screenTop: screenTop, raise: newPerch) { x in
            if let y = pileForSkin().surface(x, snow.shown.coat) { return (y, .cat) }
            return x < -room || x > corner ? (ledge + 48, .nothing) : (ledge - snow.ledge.height(x), .ledge)
        }
        landed.forEach { snow.land($0, room: room) }
        return SnowScene(snow, room: room)
    }

    func addAmbienceMenu(to menu: NSMenu, _ text: AmbienceText) {
        let choices = NSMenu()
        let snow = choices.addItem(withTitle: text.snow, action: #selector(toggleSnow), keyEquivalent: "")
        snow.target = self
        snow.state = Settings.ambience == .snow ? .on : .off
        menu.addItem(withTitle: text.title, action: nil, keyEquivalent: "").submenu = choices
    }

    @objc func toggleSnow() {
        Settings.ambience = Settings.ambience == .snow ? .none : .snow
        rebuildMenu()
    }
}
