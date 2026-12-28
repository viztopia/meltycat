import AppKit
import ServiceManagement

struct DisplayedFrame {
    var windowID: CGWindowID
    var placement: Placement
    var pose: Pose
    var skin: String
    var resting: Bool
    var guest: EncounterRuntime.Guest?
    var scripted: ScriptedShow?
    var boxOut = false
    var snow: SnowScene?
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let overlay = OverlayWindow()
    let animation = Animation()
    var displayed: DisplayedFrame?
    var statusItem: NSStatusItem?
    var timer: Timer?
    var link: AnyObject?
    var linkDisplay: NSNumber?
    var interval: TimeInterval = 0
    var lastFrameTime: TimeInterval = 0
    let windowQueue = DispatchQueue(label: "io.github.viztopia.meltycat.windows", qos: .userInteractive)
    var frontWindow: FrontWindow?
    var windowLookup = WindowLookup()
    var windowMotion = WindowMotion()
    var dismount = Dismount()
    var clickMonitor: Any?
    // Asking NSWorkspace each frame refetches the app's properties every time; the activation notice keeps this.
    var frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
    var frontIsFinder = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
    var presence = PerchPresence()
    var poofs: [PoofWindow] = []
    var appearStart: TimeInterval?
    var appearCloud = false
    var poofGate = PoofGate()
    var availableUpdate: String?
    var lookingUp = false
    var screensAsleep = false
    var sessionLocked = false
    var appearanceObservation: NSKeyValueObservation?
    private var lastMenuIcon: (skinRevision: Int, dark: Bool)?
    var skin = Settings.skin
    // Whose look the cat has: the skin's own, or one being tried on.
    var worn = Settings.skin
    var encounters: EncounterRuntime?
    // At most one imported encounter plays at a time, and never beside the crab.
    var scripted: ScriptedPlayer?
    var scriptedClock: TimeInterval?
    var cardboard: CardboardStage?
    // A new guest's first moment waits until the cat is ready.
    var opening = StageOpening()
    var snow = Snow()
    var snowPile: (skinRevision: Int, pile: SnowPile)?
    var snowClock: TimeInterval?
    // The pointer as the cat last saw it, so a window dragged along with it brushes nothing.
    var snowPointer: CGPoint?
    lazy var snowWindow = SnowWindow()
    lazy var shelfWindow: ShelfWindow = {
        let window = ShelfWindow()
        window.onDrag = { [weak self] in self?.dragShelf(to: $0) }
        return window
    }()
    // Set while the cat is on its own perch: the space that hangs in.
    var shelfRoom: CGRect?
    var shelfLeaving = false
    var menuPreview: MenuPreview?
    var menuPreviewEnd: DispatchWorkItem?
    // Whether the cat was last seen on a perch hung up only to try something on.
    var onPreviewPerch = false
    // Who comes on the next sleep roll after being switched on: the crab or the cardboard (see cardboardTakesSleep).
    var sleepPromise: String?
    var cardboardSleep: IdleTrigger?
    var sleepClock: TimeInterval?
    var encountersOpened = false
    var settingsOpened = false
    var couldPlay = false
    var trashWatcher: TrashWatcher?
    // The view keeps the cat's body and head as images of this skin. A reimported skin keeps its id, so frames
    // compare a revision too.
    var spec = BuiltinSkins.spec(.black) {
        didSet {
            overlay.catView.layers = nil
            skinRevision += 1
        }
    }
    var skinRevision = 0
    // Nodding along to music players, off by default.
    let music = MusicListener()
    var musicOn = Settings.musicTest
    var mood = MusicMood()
    var musicPresence = MusicPresence()
    var groove = Groove()
    lazy var encountersWindow: EncountersWindowController = {
        let controller = EncountersWindowController()
        controller.onToggle = { [weak self] in self?.toggleEncounters() }
        controller.state = { [weak self] in (Settings.encounters, self?.encounters) }
        controller.canPlay = { [weak self] in self?.canPlay() ?? false }
        controller.onTry = { [weak self] spec in self?.play(spec) }
        controller.onTryCardboard = { [weak self] in self?.playCardboard(asleep: false) }
        controller.onCardboardSwitch = { [weak self] on in self?.switchedCardboard(on) }
        controller.canPlayCardboard = { [weak self] in self?.canPlayCardboard() ?? false }
        controller.onWorksChanged = { [weak self] in self?.updateTrashWatch() }
        controller.onCancel = { [weak self] id in
            if self?.scripted?.spec.id == id { self?.endScripted() }
        }
        return controller
    }()

    lazy var settingsWindow: SettingsWindowController = {
        let controller = SettingsWindowController()
        controller.onSize = { [weak self] in
            guard let self, !screensAsleep else { return }
            frame()
        }
        controller.onLanguage = { [weak self] in self?.rebuildMenu() }
        controller.onLogin = { [weak self] in
            if #available(macOS 13.0, *) { self?.toggleOpenAtLogin() }
        }
        return controller
    }()

    lazy var skinWindow: SkinWindowController = {
        let controller = SkinWindowController()
        controller.onImported = { [weak self] imported in self?.choose(.custom(imported.id)) }
        controller.onSelected = { [weak self] choice in self?.choose(choice) }
        controller.onDeleted = { [weak self] id in
            guard let self else { return }
            if skin == .custom(id) { choose(.builtin(.black)) } else { rebuildMenu() }
        }
        controller.onShelfChosen = { [weak self] in self?.chooseShelf($0) }
        controller.onShelfDeleted = { [weak self] id in
            guard let self else { return }
            if Settings.shelf == .custom(id) { Settings.shelf = .first }
            refreshShelf()
            rebuildMenu()
        }
        return controller
    }()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        loadSkin()
        overlay.catView.onBoxMouse = { [weak self] kind, point in self?.boxMouse(kind, point) }
        if Settings.encounters { encounters = EncounterRuntime.load(firstVisitCertain: false) }
        updateTrashWatch()
        rebuildMenu()
        // A hidden cat looks only four times a second, and a click may bring back the window it hopped off, as on the
        // wallpaper once the windows have slid aside. Mouse clicks only: watching them needs no permission.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            guard let self, self.displayed == nil, !self.screensAsleep else { return }
            self.frame()
        }
        // The menu bar turns dark or light with the wallpaper and system appearance.
        appearanceObservation = statusItem?.button?.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.updateMenuIcon() }
        }

        autoCheckForUpdates()
        // The app runs for days, so the daily check needs a clock of its own.
        Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in self?.autoCheckForUpdates() }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.pollMusic() }

        let workspace = NSWorkspace.shared.notificationCenter
        // Switching apps changes the perch, so look right away instead of at the next slow poll.
        workspace.addObserver(self, selector: #selector(appActivated), name: NSWorkspace.didActivateApplicationNotification,
                              object: nil)
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification] {
            workspace.addObserver(self, selector: #selector(pause), name: name, object: nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.didWakeNotification] {
            workspace.addObserver(self, selector: #selector(resume), name: name, object: nil)
        }
        // A locked screen can stay lit; Encounters hold still until it unlocks.
        let distributed = DistributedNotificationCenter.default()
        distributed.addObserver(self, selector: #selector(locked), name: .init("com.apple.screenIsLocked"), object: nil)
        distributed.addObserver(self, selector: #selector(unlocked), name: .init("com.apple.screenIsUnlocked"),
                                object: nil)
        schedule(1.0 / 60)
    }

    func pollMusic() {
        let was = music.notHearing
        music.poll(enabled: musicOn && !sessionLocked && !screensAsleep, now: CACurrentMediaTime())
        if music.notHearing != was { rebuildMenu() }
    }

    // Screen & System Audio Recording, where macOS lists the apps allowed to hear other apps.
    @objc func openAudioPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }

    @objc func toggleMusic() {
        musicOn.toggle()
        Settings.musicTest = musicOn
        pollMusic()
        rebuildMenu()
    }

    @objc func locked() {
        sessionLocked = true
        endScripted()
        cancelCardboard()
    }

    @objc func unlocked() {
        sessionLocked = false
        encounters?.pollSoon()
    }

    // Double-clicked or dragged-onto-the-app files: Encounter files by their content; the skin window tells
    // cats and perches apart.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard let data = try? Data(contentsOf: url) else { continue }
            let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            if root?["format"] as? String == "meltycat-encounter" {
                openEncountersWindow()
                encountersWindow.importData(data)
            } else {
                openSkinWindow()
                skinWindow.importData(data)
            }
        }
    }

    // While perched, frames follow the display's refresh: a free-running timer drifts against it and now and then
    // shows one frame twice, which reads as a stutter in the swaying tail.
    func schedule(_ interval: TimeInterval) {
        let screen = interval < 0.25 ? overlay.screen ?? NSScreen.main : nil
        let display = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        if interval == self.interval, display == linkDisplay, timer != nil || link != nil { return }
        stopFrames()
        self.interval = interval
        if #available(macOS 14, *), let screen {
            let next = screen.displayLink(target: self, selector: #selector(displayFrame(_:)))
            let rate = Float(1 / interval)
            next.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
            // Common modes keep the cat moving while menus are open or windows are dragged.
            next.add(to: .main, forMode: .common)
            link = next
            linkDisplay = display
            return
        }
        let next = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.frame() }
        next.tolerance = interval * 0.1
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    func stopFrames() {
        timer?.invalidate()
        timer = nil
        if #available(macOS 14, *) { (link as? CADisplayLink)?.invalidate() }
        link = nil
        linkDisplay = nil
    }

    @available(macOS 14, *)
    @objc func displayFrame(_ link: CADisplayLink) {
        frame(at: link.targetTimestamp)
    }

    @objc func appActivated(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        frontPID = app?.processIdentifier ?? NSWorkspace.shared.frontmostApplication?.processIdentifier
        frontIsFinder = (app ?? NSWorkspace.shared.frontmostApplication)?.bundleIdentifier == "com.apple.finder"
        if !screensAsleep { frame() }
    }

    @objc func pause() {
        screensAsleep = true
        endScripted()
        cancelCardboard()
        stopFrames()
        poofs.forEach { $0.orderOut(nil) }
        poofs = []
    }

    @objc func resume() {
        screensAsleep = false
        encounters?.pollSoon()
        schedule(1.0 / 60)
    }

    // A custom skin whose file has gone falls back to the default cat.
    func loadSkin() {
        skin = Settings.skin
        if look(of: skin) == nil { skin = .builtin(.black) }
        worn = skin
        spec = look(of: skin) ?? BuiltinSkins.spec(.black)
    }

    func choose(_ choice: SkinChoice) {
        endPreview()
        Settings.skin = choice
        loadSkin()
        rebuildMenu()
        skinWindow.update(current: skin, spec: spec)
    }

    private func updateMenuIcon() {
        guard let button = statusItem?.button else { return }
        let dark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        // Assigning the image can post another effectiveAppearance notification on the same button.
        guard lastMenuIcon?.skinRevision != skinRevision || lastMenuIcon?.dark != dark else { return }
        lastMenuIcon = (skinRevision, dark)
        let spec = spec
        button.image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let g = NSGraphicsContext.current?.cgContext else { return false }
            drawMenuIcon(in: g, size: 18, spec: spec, darkBar: dark)
            return true
        }
    }

    func rebuildMenu() {
        updateMenuIcon()
        let language = Settings.language
        let menu = NSMenu()
        // What one sees, each with its choices folded away, so the menu stays short however many cats come home.
        addSkinMenu(to: menu, language)
        addShelfMenu(to: menu)
        addAmbienceMenu(to: menu, language.ambienceText)
        menu.addItem(.separator())
        menu.addItem(withTitle: language.encountersText.menuTitle, action: #selector(openEncountersWindow),
                     keyEquivalent: "").target = self
        // Hearing is the cat's own sense, not an Encounter, so it has a group of its own.
        if MusicListener.available {
            menu.addItem(.separator())
            let item = menu.addItem(withTitle: language.musicText.nodAlong, action: #selector(toggleMusic), keyEquivalent: "")
            item.target = self
            item.state = musicOn ? .on : .off
            if music.notHearing {
                menu.addItem(withTitle: language.musicText.cantHear, action: #selector(openAudioPrivacy),
                             keyEquivalent: "").target = self
            } else if musicOn {
                menu.addItem(withTitle: language.musicText.players, action: nil, keyEquivalent: "").isEnabled = false
            }
        }
        menu.addItem(.separator())
        // Size, language, the poof, login and update checks live in the Settings window.
        menu.addItem(withTitle: language.settingsText.menuTitle, action: #selector(openSettingsWindow),
                     keyEquivalent: ",").target = self
        // One item: it names a newer release once one is known, and the automatic toggle lives in its alert.
        let updates = language.updateText
        let updateTitle = availableUpdate.map { updates.available(versionName($0)) } ?? updates.checkNow
        menu.addItem(withTitle: updateTitle, action: #selector(checkForUpdatesNow), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: language.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem?.menu = menu
    }

    func addSkinMenu(to menu: NSMenu, _ language: Language) {
        let choices = NSMenu()
        choices.delegate = self
        let add = { (title: String, choice: SkinChoice) in
            let item = choices.addItem(withTitle: title, action: #selector(self.chooseSkin(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = choice.setting
            item.state = choice == self.skin ? .on : .off
        }
        for (choice, name) in zip(Skin.menuOrder, language.skinNames) {
            if choice == .orangeTabby { choices.addItem(.separator()) }
            add(name, .builtin(choice))
        }
        let customs = CustomSkins.all()
        if !customs.isEmpty {
            choices.addItem(.separator())
            for custom in customs { add(custom.spec.name, .custom(custom.id)) }
        }
        choices.addItem(.separator())
        choices.addItem(withTitle: language.skinText.changeSkin, action: #selector(openSkinWindow), keyEquivalent: "").target = self
        menu.addItem(withTitle: language.skinText.title, action: nil, keyEquivalent: "").submenu = choices
    }

    @objc func openSkinWindow() {
        skinWindow.show(current: skin, spec: spec, tab: .cat)
    }


    func versionName(_ tag: String) -> String { String(tag.drop(while: { $0 == "v" })) }

    // A failed check is retried at the next hourly tick; only an answer starts the next day's wait.
    func autoCheckForUpdates() {
        guard Updates.autoCheckDue(now: Date(), last: Settings.lastUpdateCheck, enabled: Settings.autoCheckUpdates,
                                   current: Updates.current) else { return }
        Updates.fetchLatestTag { [weak self] tag in
            guard let self, let tag else { return }
            Settings.lastUpdateCheck = Date()
            self.availableUpdate = Updates.isNewer(tag, than: Updates.current) ? tag : nil
            self.rebuildMenu()
        }
    }

    @objc func checkForUpdatesNow() {
        Updates.fetchLatestTag { [weak self] tag in
            guard let self else { return }
            let text = Settings.language.updateText
            let alert = NSAlert()
            alert.messageText = "meltycat"
            if let tag {
                Settings.lastUpdateCheck = Date()
                let newer = Updates.isNewer(tag, than: Updates.current)
                self.availableUpdate = newer ? tag : nil
                self.rebuildMenu()
                if newer {
                    alert.informativeText = text.newer(self.versionName(tag), Updates.current)
                    alert.addButton(withTitle: text.download)
                    alert.addButton(withTitle: text.later)
                } else {
                    alert.informativeText = text.upToDate(Updates.current)
                    alert.addButton(withTitle: text.ok)
                }
            } else {
                alert.informativeText = text.failed
                alert.addButton(withTitle: text.ok)
            }
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = text.automatically
            alert.suppressionButton?.state = Settings.autoCheckUpdates ? .on : .off
            // A menu bar app has no window of its own, so bring the alert forward.
            NSApp.activate(ignoringOtherApps: true)
            let response = alert.runModal()
            Settings.autoCheckUpdates = alert.suppressionButton?.state == .on
            if response == .alertFirstButtonReturn, self.availableUpdate != nil, tag != nil {
                self.openDownloadPage()
            }
        }
    }

    func openDownloadPage() {
        NSWorkspace.shared.open(Updates.downloadPage)
    }

    // Opened straight from a download, macOS runs the app from a temporary copy, and a login item would point at it.
    @available(macOS 13.0, *)
    @objc func toggleOpenAtLogin() {
        let service = SMAppService.mainApp
        if service.status == .enabled {
            try? service.unregister()
        } else if Bundle.main.bundlePath.contains("/AppTranslocation/") {
            let alert = NSAlert()
            alert.messageText = Settings.language.loginText.moveFirst
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        } else {
            try? service.register()
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
        rebuildMenu()
    }


    @objc func openSettingsWindow() {
        settingsOpened = true
        settingsWindow.show()
    }

    @objc func openEncountersWindow() {
        encountersOpened = true
        encountersWindow.show()
    }

    @objc func toggleEncounters() {
        Settings.encounters.toggle()
        encounters = Settings.encounters ? EncounterRuntime.load(firstVisitCertain: true) : nil
        if Settings.encounters { sleepPromise = "crab" } else if sleepPromise == "crab" { sleepPromise = nil }
        if encounters == nil { animation.releaseGuest() }
        rebuildMenu()
        if !screensAsleep { frame() }
    }

    func enabledWorks() -> [EncounterSpec] {
        // Built-ins first, then imported ones by id: the first that listens for an event plays it (CONTRACT.md 5.5).
        (BuiltInEncounters.scripted + (EncounterLibrary.standard?.list() ?? [])).filter { Settings.encounterEnabled($0.id) }
    }

    // The Trash is watched only while an enabled encounter listens for it.
    func updateTrashWatch() {
        let wanted = enabledWorks().contains { $0.trigger == .trash }
        if wanted && trashWatcher == nil {
            trashWatcher = TrashWatcher { [weak self] in
                guard let self, let spec = enabledWorks().first(where: { $0.trigger == .trash }) else { return }
                play(spec)
            }
        } else if !wanted {
            trashWatcher = nil
        }
    }

    var stageTaken: Bool { scripted != nil || cardboard != nil || !(encounters?.stageFree ?? true) }

    // A one-off event that finds the stage taken, or the cat away, is dropped rather than queued.
    func canPlay() -> Bool {
        !stageTaken && displayed != nil && !sessionLocked && !screensAsleep
            && !reduceMotion
    }

    // Keeps the window's Try buttons in step with the stage.
    func noteCanPlay() {
        let now = canPlay()
        guard encountersOpened, now != couldPlay else { return }
        couldPlay = now
        encountersWindow.refreshTry()
    }

    func play(_ spec: EncounterSpec) {
        guard canPlay() else { return }
        scripted = ScriptedPlayer(spec)
        scriptedClock = nil
        schedule(1.0 / 60)
    }

    func endScripted() {
        guard scripted != nil else { return }
        scripted = nil
        scriptedClock = nil
        animation.releaseGuest()
    }

    // Locked, hidden, perchless or reduced motion cancels the encounter; nothing is left behind.
    func advanceScripted(now: TimeInterval, perched: Bool) -> ScriptedShow? {
        guard var player = scripted else { return nil }
        guard perched && !sessionLocked && !reduceMotion else {
            endScripted()
            return nil
        }
        let dt = min(max(now - (scriptedClock ?? now), 0), 0.1)
        scriptedClock = now
        let step = player.advance(dt: dt)
        guard !player.finished else {
            endScripted()
            return nil
        }
        scripted = player
        // Without an asset the cat looks a little ahead of itself.
        let target = step.asset?.center ?? CGPoint(x: -20, y: CGFloat(CatGeometry.cornerY))
        switch step.ask {
        case .doze?: animation.dozeForGuest(peekingAt: nil)
        case .peek?: animation.dozeForGuest(peekingAt: target)
        case .attend(let level)?: animation.attendGuest(at: target, level: level)
        case nil: animation.releaseGuest()
        }
        return ScriptedShow(id: player.spec.id, shown: step.asset, extent: player.extent, rise: player.rise)
    }

    // Room for the guest on the perch's window, in cat units, never past the window's or the screen's left edge.
    func guestRoom(_ placement: Placement) -> CGFloat? {
        if shelfRoom != nil { return -ShelfSpec.board.minX - CrabRenderer.footprint.width }
        guard let window = frontWindow else { return nil }
        var left = window.frame.minX
        let x = placement.origin.x
        if let screen = NSScreen.screens.first(where: { $0.frame.minX <= x && x < $0.frame.maxX }) {
            left = max(left, screen.visibleFrame.minX)
        }
        return (x - left) / placement.scale - CrabRenderer.footprint.width
    }

    @objc func chooseSkin(_ sender: NSMenuItem) {
        guard let setting = sender.representedObject as? String, let choice = SkinChoice(setting: setting) else { return }
        choose(choice)
    }

    // Frames draw from the latest answer instead of waiting for the window server, so the perch can trail a
    // moving window by one frame but the cat never stalls.
    func lookUpFrontWindow() {
        let me = ProcessInfo.processInfo.processIdentifier
        guard let pid = frontPID, pid != me else {
            // Of MeltyCat's own windows the cat sits on the Encounters window, so Try plays right there, and on the
            // Settings window, so the size slider shows on the cat itself.
            let own = (encountersOpened ? encountersWindow.perchWindow : nil) ?? (settingsOpened ? settingsWindow.perchWindow : nil)
            frontWindow = own.map {
                FrontWindow(pid: me, id: CGWindowID($0.windowNumber),
                            frame: flipToTopLeft($0.frame, primaryHeight: primaryScreenHeight))
            }
            return
        }
        if lookingUp { return }
        // Every frame while the mouse is held, and for a moment after a click on the desktop, which slides the windows
        // aside: the cat sees the slide begin and can hop off before it is left behind.
        let holding = CGEventSource.buttonState(.combinedSessionState, button: .left) || frontIsFinder && secondsSinceClick < 1
        guard let query = windowLookup.next(now: CACurrentMediaTime(), app: pid, tracked: frontWindow, holding: holding)
        else { return }
        lookingUp = true
        let previous = frontWindow?.id
        let asked = CACurrentMediaTime()
        windowQueue.async { [weak self] in
            let window: FrontWindow?
            switch query {
            case .all: window = queryFrontWindow(of: pid, previous: previous)
            case .one(let id): window = queryWindow(id)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.lookingUp = false
                // An answer for an app that has since lost focus is stale.
                guard self.frontPID == pid else { return }
                // The followed window has gone: keep the cat where it is until the full list says where it goes.
                if case .one = query, window == nil {
                    self.windowLookup.lost()
                    return
                }
                let moved = window?.id != self.frontWindow?.id
                self.frontWindow = window
                self.windowMotion.add(window, at: asked)
                if moved && !self.screensAsleep { self.frame() }
            }
        }
    }

    var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    var secondsSinceClick: TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown)
    }

    // The leaving cat is drawn in the puff's own window, so the overlay can already be elsewhere.
    func puffOut(_ displayed: DisplayedFrame, now: TimeInterval, cloud: Bool) {
        let placement = displayed.placement
        let frame = flipToTopLeft(CGRect(origin: placement.origin, size: placement.size), primaryHeight: primaryScreenHeight)
        let poof = PoofWindow(around: frame, placement: placement, start: now,
                              leaving: (displayed.pose, spec, snowOnCat(displayed.snow)),
                              reduceMotion: !cloud)
        poof.orderFrontRegardless()
        poof.display()
        poofs.append(poof)
    }

    func puffIn(around frame: NSRect, placement: Placement, now: TimeInterval) {
        let poof = PoofWindow(around: frame, placement: placement, start: now, leaving: nil, reduceMotion: false)
        poof.orderFrontRegardless()
        poofs.append(poof)
    }

    // Display-linked frames are timed for when they reach the screen, so motion advances evenly.
    func frame(at time: TimeInterval = CACurrentMediaTime()) {
        noteCanPlay()
        lookUpFrontWindow()
        let now = max(time, lastFrameTime)
        lastFrameTime = now
        let holding = CGEventSource.buttonState(.combinedSessionState, button: .left)
        let stays = Settings.shelfMode == .always
        let hop = dismount.update(window: stays ? nil : frontWindow?.id, flung: windowMotion.flung(at: now), holding: holding,
                                  shown: frontWindow != nil && presence.shown == frontWindow?.id)
        // A window dragged by hand goes where the hand takes it, so only one moving on its own is led.
        let ordinary = stays ? findPerch(on: frontWindow, near: displayed?.placement.origin)
            : hop != .stay ? nil : frontWindow.flatMap { window in
            findPerch(on: holding ? window : FrontWindow(pid: window.pid, id: window.id, frame: windowMotion.frame(of: window, at: now)))
        }
        // Trying something on, the cat comes, moves and goes back at once and without a cloud.
        let tried = previewPerch(instead: ordinary), trying = tried != nil || onPreviewPerch
        onPreviewPerch = tried != nil
        let observed = tried ?? ordinary
        let event = tried.map { presence.show($0.windowID) } ?? (hop == .hop || trying && ordinary == nil ? presence.leave()
            : presence.update(now: now, observed: observed?.windowID, holding: holding))
        let puff = !trying && event.map { poofGate.cloud(for: $0, at: now, mode: Settings.poof) } == true
        let style = poofStyle(puff: puff, reduceMotion: reduceMotion)
        if event == .disappear, style != .none, let displayed { puffOut(displayed, now: now, cloud: style == .cloud) }
        let appearing = event == .appear
        if appearing {
            appearCloud = style == .cloud
            appearStart = style == .none ? nil : now
            if style == .none { overlay.alphaValue = 1 }
        }
        poofs = poofs.filter { $0.advance(to: now) }

        // Until a change has settled the cat stays where it was last drawn.
        var perch: Perch?
        if let shown = presence.shown {
            if observed?.windowID == shown {
                perch = observed
            } else if let displayed, displayed.windowID == shown {
                perch = Perch(windowID: shown, placement: displayed.placement, room: shelfRoom)
            }
        }
        if shelfLeaving { shelfLeaving = shelfWindow.advance(to: now) }
        if shelfRoom != nil, perch?.room == nil {
            shelfLeaving = shelfWindow.leave(now: now, style: event == .disappear ? style : .none)
        }
        shelfRoom = perch?.room
        let height = primaryScreenHeight
        let mouse = NSEvent.mouseLocation
        let cursor = CGPoint(x: mouse.x, y: height - mouse.y)
        let newPerch = displayed == nil || displayed?.windowID != perch?.windowID
        let samePlacement = perch != nil && displayed?.placement == perch?.placement
        var overCat = false
        if samePlacement, let perch, let displayed {
            let placement = perch.placement
            overCat = CatRenderer.hitsPettingArea(placement.localCursor(cursor), displayed.pose, spec: spec,
                                                  headroom: placement.topPadding / placement.scale)
        }
        // Mouse, buttons, wheel and keys alike; only the time is read, never the event.
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let windowMoving = windowLookup.moving(now: CACurrentMediaTime())
        animation.observe(now: now, cursor: cursor, inputTime: now - idle, scale: perch?.placement.scale ?? 1,
                          overCat: overCat)
        let heard = music.take()
        groove.add(beats: heard.beats)
        let heardMode = !musicOn || sessionLocked ? GrooveMode.off
            : mood.mode(now: now, lastSound: heard.lastSound, certainty: heard.certainty,
                        tempo: heard.tempo, lastBeat: heard.lastBeat)
        let playing = musicPresence.update(now: now, audible: heardMode != .off)
        animation.hearMusic(playing, now: now)
        animation.groove = groove.update(now: now, mode: reduceMotion ? .off : heardMode)
        var guest: EncounterRuntime.Guest?
        openStage(now: now)
        var show = advanceScripted(now: now, perched: perch != nil)
        let boardRoom = perch.flatMap { cardboardRoom($0.placement) }
        var board = advanceCardboard(now: now, placement: perch?.placement, room: boardRoom)
        let cardsFit = cardboardEnabled() && boardRoom.map { CardboardStage.cells(room: $0) != nil } == true
        let sleepDt = min(max(now - (sleepClock ?? now), 0), 0.1)
        sleepClock = now
        if scripted == nil && cardboard == nil && encounters == nil && cardboardEnabled() {
            rollCardboardAlone(dt: sleepDt, fits: cardsFit)
        }
        if scripted == nil && cardboard == nil && encounters != nil {
            let step = encounters!.advance(now: now, wallClock: Date().timeIntervalSince1970,
                                           asleep: animation.asleep, deepAsleep: animation.deepAsleep,
                                           playerHunting: animation.playerHunting, roused: animation.roused,
                                           locked: sessionLocked || opening.holding,
                                           catLooking: animation.catLooking,
                                           attentionOnGuest: animation.attentionOnGuest,
                                           bracedAtGuest: animation.bracedAtGuest,
                                           room: perch.flatMap { guestRoom($0.placement) }, reduceMotion: reduceMotion,
                                           otherFits: cardsFit && displayed != nil,
                                           otherTakes: { [unowned self] crabFits in cardboardTakesSleep(crabFits: crabFits) })
            guest = step.guest
            if encounters!.handedOff { startSleepCardboard() }
            switch (step.ask, step.guest?.target) {
            case (.doze?, _): animation.dozeForGuest(peekingAt: nil)
            case (.peek?, let target?): animation.dozeForGuest(peekingAt: target)
            case (.attend(let level)?, let target?): animation.attendGuest(at: target, level: level)
            default: animation.releaseGuest()
            }
        }
        // The crab comes of its own accord, so it is asked to wait on the very frame it came.
        openStage(now: now)
        if opening.holding {
            show = nil
            board = nil
            guest = nil
            animation.releaseGuest()
        }

        guard let perch else {
            snowWindow.clear()
            snowPointer = nil
            if displayed != nil { overlay.orderOut(nil) }
            displayed = nil
            appearStart = nil
            schedule(poofs.isEmpty ? frameInterval(perched: false, pose: nil, secondsSinceInput: idle, windowMoving: windowMoving,
                                                   secondsSinceClick: secondsSinceClick) : 1.0 / 60)
            return
        }
        let placement = perch.placement
        animation.holdsStill = displayed?.snow?.onCat == true || reduceMotion
        var pose = animation.sample(now: now, cursor: placement.localCursor(cursor),
                                    tailDirection: placement.tailDirection, newPerch: newPerch, huntTail: spec.huntTail)
        if pose.squint > 0 && reduceMotion {
            pose.purr = 0
            pose.nuzzle = 0
        }
        let snowScene = advanceSnow(now: now, placement: placement, alert: pose.alert, ear: pose.earTwitch,
                                    room: boardRoom ?? 0, newPerch: newPerch, pointer: placement.localCursor(cursor))
        if let shed = snow.shed, shed.shakes { pose = ShakeOff.pose(pose, age: shed.age, lying: shed.lying) }
        if let board { pose = CardboardStage.blend(pose, board.scene, board.weight) }
        let resting = pose.alert == 0 && pose.tailMotion == 0 && pose.dreamCount == 0 && pose.earTwitch == 0
            && pose.squint == 0 && pose.petSymbolCount == 0 && pose.grooveNod == 0 && pose.grooveTilt == 0
        // True through the frame that lands the cat in its exact pose, which must be drawn.
        let arriving = appearStart != nil
        if let start = appearStart {
            let progress = max(0, CGFloat((now - start) / poofDuration))
            let landed = progress >= 1
            if landed { appearStart = nil }
            overlay.alphaValue = landed ? 1 : appearCloud ? poofCatAlpha(appearing: true, progress: progress) : progress
        }
        if perch.room != nil {
            shelfLeaving = false
            if shelfWindow.spec == nil { refreshShelf() }
            shelfWindow.show(at: placement, alpha: overlay.alphaValue)
            shelfWindow.updateHit(placement.localCursor(cursor))
        }
        let encounterMoved = guestChanged(guest, shown: displayed?.guest) || eyesChanged(pose, shown: displayed?.pose)
            || show != displayed?.scripted || board != nil || displayed?.boxOut == true
        let snowMoved = snowScene != displayed?.snow
        let effects = !poofs.isEmpty || appearStart != nil || encounterMoved || snow.shed != nil || !snow.crumbs.isEmpty
        schedule(effects ? 1.0 / 60 : frameInterval(perched: true, pose: pose, secondsSinceInput: idle, windowMoving: windowMoving))
        let skinID = "\(worn.setting)#\(skinRevision)"
        if resting && samePlacement && displayed?.resting == true && displayed?.skin == skinID && !arriving
            && !encounterMoved && !snowMoved { return }
        if samePlacement && !newPerch && !arriving && !encounterMoved && !snowMoved, let shown = displayed, shown.skin == skinID,
           !ambientRedrawNeeded(from: shown.pose, to: pose, spec: spec,
                                pixelScale: placement.scale * overlay.backingScaleFactor) { return }

        let boardExtent = board != nil ? min(boardRoom ?? 0, CardboardStage.reach) : 0
        let reach = max(guest?.extent ?? show?.extent ?? boardExtent, snowScene?.reach ?? 0)
        let extent = reach * placement.scale
        let catFrame = CGRect(origin: placement.origin, size: placement.size)
        // Above the headroom, never past the top of the screen's usable area.
        let screenTop = NSScreen.screens.first { $0.frame.minX <= catFrame.minX && catFrame.minX < $0.frame.maxX }
            .map { flipToTopLeft($0.visibleFrame, primaryHeight: height).minY } ?? catFrame.minY
        let rise = max(show?.rise ?? 0, snowScene == nil ? 0 : SnowScene.rise)
        let lift = min(max(0, rise * placement.scale - placement.topPadding),
                       max(0, catFrame.minY - screenTop))
        let frame = flipToTopLeft(CGRect(x: catFrame.minX - extent, y: catFrame.minY - lift,
                                         width: catFrame.width + extent, height: catFrame.height + lift),
                                  primaryHeight: height)
        if overlay.frame != frame { overlay.setFrame(frame, display: false) }
        overlay.catView.pose = pose
        overlay.catView.spec = spec
        overlay.catView.placement = placement
        overlay.catView.guest = guest
        overlay.catView.scripted = show.map { ($0, scripted?.spec.asset) }
        overlay.catView.lift = lift
        overlay.catView.cardboard = board?.scene
        overlay.catView.extent = reach
        overlay.catView.snow = snowOnCat(snowScene)
        overlay.catView.needsDisplay = true
        updateBoxHit(cursor: cursor, placement: placement)
        if newPerch {
            overlay.orderFrontRegardless()
            if snowWindow.isVisible { snowWindow.orderFrontRegardless() }
        }
        // Ordered after the overlay so the cloud is in front of the cat it hides.
        if appearing && appearCloud {
            puffIn(around: flipToTopLeft(catFrame, primaryHeight: height), placement: placement, now: now)
        }
        displayed = DisplayedFrame(windowID: perch.windowID, placement: placement, pose: pose, skin: skinID,
                                   resting: resting, guest: guest, scripted: show, boxOut: board != nil,
                                   snow: snowScene)
    }
}

if let id = Bundle.main.bundleIdentifier, NSRunningApplication.runningApplications(withBundleIdentifier: id).count > 1 {
    exit(0)
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
