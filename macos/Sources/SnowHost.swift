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

    func advanceSnow(now: TimeInterval, placement: Placement, pose: Pose, room: CGFloat, newPerch: Bool, pointer: CGPoint) -> SnowScene? {
        let dt = CGFloat(min(max(now - (snowClock ?? now), 0), 0.1))
        snowClock = now
        let always = Settings.snowsAlways, shelf = shelfRoom == nil ? nil : shelfWindow.snow
        if Settings.ambience == .snow && !reduceMotion {
            snow.advance(dt: dt, asleep: animation.asleep, alert: pose.alert, hunt: pose.hunt, stageTaken: stageTaken,
                         opening: opening.holding, always: always)
        } else {
            snow.stop()
        }
        if newPerch {
            if always {
                snow.moveLedge(room: room, shelf: shelf)
            } else {
                snow.leaveLedge()
                snowWindow.clear()
            }
            snowPointer = nil
        }
        let pile = pileForSkin(), moved = pile.carried(pose, placement.topPadding / placement.scale)
        snow.twitch(pose.earTwitch, move: moved.head) { pile }
        snow.slide(moved) { pile }
        if let last = snowPointer {
            let shown = snow.shown
            snow.brush(from: last, to: pointer, seconds: dt, shelf: shelf,
                       carried: moved.isIdentity ? nil : (moved, { pile.isHead($0) }, { pile.lyingOnCheek($0, shown.cheek) })) { pile.lying($0, shown.coat) }
        }
        snowPointer = pointer
        let x = placement.origin.x
        let screenTop = NSScreen.screens.first { $0.frame.minX <= x && x < $0.frame.maxX }
            .map { flipToTopLeft($0.visibleFrame, primaryHeight: primaryScreenHeight).minY } ?? placement.origin.y
        let corner = CGFloat(CatGeometry.cornerX), ledge = CGFloat(CatGeometry.cornerY)
        let landed = snowWindow.update(now: now, perSecond: snow.flakesPerSecond, fall: shelfRoom == nil ? .window : .perch,
                                       placement: placement, screenTop: screenTop, raise: newPerch,
                                       inFront: pose.alert > 0.02 ? 0 : Flake.inFront) { x in
            if let y = pile.place(x, snow.shown, moved)?.y { return (y, .cat) }
            let top = shelf == nil ? ledge : shelf!.top(x)
            guard x >= -room - 12, x <= corner, let top, shelf != nil || x >= -room else { return (ledge + 48, .nothing) }
            return (top - snow.ledge.height(x), .ledge)
        }
        let shown = snow.shown
        landed.forEach { snow.land($0, room: room, shelf: shelf) { pile.place($0, shown, moved) } }
        return SnowScene(snow, room: room, shelf: shelf)
    }

    func addAmbienceMenu(to menu: NSMenu, _ text: AmbienceText) {
        let choices = NSMenu()
        for (title, always) in [(text.named(text.snow, text.asleep), false), (text.named(text.snow, text.always), true)] {
            let item = choices.addItem(withTitle: title, action: #selector(chooseSnow), keyEquivalent: "")
            item.target = self
            item.tag = always ? 1 : 0
            item.state = Settings.ambience == .snow && Settings.snowsAlways == always ? .on : .off
        }
        menu.addItem(withTitle: text.title, action: nil, keyEquivalent: "").submenu = choices
    }

    // Choosing the one that is on switches it off.
    @objc func chooseSnow(_ item: NSMenuItem) {
        let always = item.tag == 1
        Settings.ambience = Settings.ambience == .snow && Settings.snowsAlways == always ? .none : .snow
        Settings.snowsAlways = always
        rebuildMenu()
    }
}
