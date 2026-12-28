import AppKit
import UniformTypeIdentifiers

// A small picture of an encounter for its row: the crab by its own renderer, an imported asset by its shapes.
final class EncounterThumbnail: NSView {
    enum Look { case crab, cardboard, asset(EncounterSpec.Asset), none }

    static let size = NSSize(width: 68, height: 56)
    var look = Look.none { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        Sky.draw(in: g, bounds, radius: 12, plain: true)
        g.clip(to: bounds)
        switch look {
        case .crab:
            let size = CrabRenderer.footprint, scale = min(46 / size.width, 34 / size.height)
            g.translateBy(x: (bounds.width - size.width * scale) / 2, y: (bounds.height - size.height * scale) / 2)
            g.scaleBy(x: scale, y: scale)
            // The renderer puts the footprint's left edge at -distance - width and its bottom on the cat's corner.
            g.translateBy(x: 0, y: size.height - CGFloat(CatGeometry.cornerY))
            CrabRenderer.draw(in: g, distance: -size.width, walk: 0, blink: 0, alpha: 1)
        case .cardboard:
            // The closed box as it first arrives, before any bite.
            var scene = CardboardScore.sample(1, CardboardVisit.autoPlan, longhair: false)
            scene.box.x = 0
            scene.box.y = 0
            scene.box.a = 0
            let scale: CGFloat = 0.58
            g.translateBy(x: bounds.midX, y: bounds.midY + 3)
            g.scaleBy(x: scale, y: scale)
            g.translateBy(x: 0, y: -55)
            CardboardRenderer.drawBack(in: g, scene)
            CardboardRenderer.drawFront(in: g, scene)
        case .asset(let asset):
            let scale = min(36 / asset.size.width, 36 / asset.size.height, 2)
            g.translateBy(x: bounds.midX, y: bounds.midY)
            g.scaleBy(x: scale, y: scale)
            ScriptedRenderer.draw(asset, ScriptedPlayer.Shown(center: .zero, opacity: 1), in: g)
        case .none:
            Sign.sparkles.draw(in: g, Paint.link, at: CGPoint(x: bounds.midX, y: bounds.midY), scale: 1.3)
        }
    }
}

// On or off, in the window's own yellow.
final class SlideSwitch: NSButton {
    static let size = NSSize(width: 38, height: 22)

    init(on: Bool, _ target: AnyObject?, _ action: Selector) {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        setButtonType(.pushOnPushOff)
        isBordered = false
        title = ""
        state = on ? .on : .off
        self.target = target
        self.action = action
        setAccessibilityRole(.checkBox)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 11, yRadius: 11).fill() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

    override func draw(_ dirtyRect: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        let on = state == .on, track = bounds.insetBy(dx: 0.5, dy: 0.5)
        g.setFillColor((on ? Paint.yellow : Paint.lilac).cgColor)
        g.setStrokeColor((on ? Paint.yellowDown : Paint.buttonEdge).cgColor)
        g.addPath(roundedPath(track, 11))
        g.drawPath(using: .fillStroke)
        g.setFillColor((on ? Paint.onYellow : Paint.dropSign).cgColor)
        g.fillEllipse(in: CGRect(x: on ? bounds.maxX - 18 : 4, y: 4, width: 14, height: 14))
    }
}

// One encounter: its picture, what it is, and what one can do with it.
final class EncounterCard: NSView {
    struct Words {
        var name: String, badge: String, note = "", about: String
        var status = ""
    }

    static let left: CGFloat = 94, right: CGFloat = 16

    private let words: Words
    private let thumbnail = EncounterThumbnail()
    private let actions: [PillButton]
    private let toggle: SlideSwitch
    private var aboutFrame = NSRect.zero, statusFrame = NSRect.zero

    init(_ look: EncounterThumbnail.Look, _ words: Words, actions: [PillButton], toggle: SlideSwitch, width: CGFloat) {
        self.words = words
        self.actions = actions
        self.toggle = toggle
        super.init(frame: .zero)
        thumbnail.look = look
        toggle.setAccessibilityLabel(words.name)
        ([thumbnail, toggle] + actions).forEach(addSubview)

        let space = width - Self.left - Self.right
        var y: CGFloat = 38
        let place = { (text: NSAttributedString) -> NSRect in
            let frame = NSRect(x: Self.left, y: y, width: space, height: text.size(within: space).height)
            y = frame.maxY
            return frame
        }
        if !words.about.isEmpty { aboutFrame = place(about) }
        if !words.status.isEmpty {
            y += 6
            statusFrame = NSRect(x: Self.left + 12, y: y, width: space - 12, height: status.size(within: space - 12).height)
            y = statusFrame.maxY
        }
        if !actions.isEmpty {
            y += 9
            var x = Self.left
            for button in actions {
                button.frame = NSRect(x: x, y: y, width: min(button.fittingWidth, width - Self.right - x), height: 28)
                x = button.frame.maxX + 8
            }
            y += 28
        }
        frame.size = NSSize(width: width, height: max(y + 14, EncounterThumbnail.size.height + 28))
        thumbnail.frame = NSRect(origin: NSPoint(x: 14, y: 14), size: EncounterThumbnail.size)
        toggle.frame.origin = NSPoint(x: width - Self.right - SlideSwitch.size.width, y: 14)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    private var about: NSAttributedString { label(words.about, 12, Paint.muted) }
    private var status: NSAttributedString { label(words.status, 11, Paint.muted) }

    override func draw(_ dirtyRect: NSRect) {
        guard let g = NSGraphicsContext.current?.cgContext else { return }
        g.setFillColor(Paint.card.cgColor)
        g.setStrokeColor(Paint.line.cgColor)
        g.addPath(roundedPath(bounds.insetBy(dx: 0.5, dy: 0.5), 14))
        g.drawPath(using: .fillStroke)
        let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        let clipped = options.union(.truncatesLastVisibleLine)
        let tags = [words.badge, words.note].filter { !$0.isEmpty }.map { label($0, 11, Paint.muted) }
        let widths = tags.map { min(ceil($0.size().width), 150) + 14 }
        let name = label(words.name, 14, Paint.ink, semibold: true)
        let space = toggle.frame.minX - Self.left - 18 - widths.reduce(0) { $0 + $1 + 6 }
        let width = min(ceil(name.size().width), space)
        name.draw(with: CGRect(x: Self.left, y: 15, width: width + 1, height: 20), options: clipped)
        var x = Self.left + width + 8
        for (tag, width) in zip(tags, widths) {
            g.setFillColor(Paint.lilac.cgColor)
            g.addPath(roundedPath(CGRect(x: x, y: 16, width: width, height: 18), 9))
            g.fillPath()
            tag.draw(with: CGRect(x: x + 7, y: 18, width: width - 13, height: 14), options: clipped)
            x += width + 6
        }
        about.draw(with: aboutFrame, options: options)
        guard !words.status.isEmpty else { return }
        status.draw(with: statusFrame, options: options)
        g.setFillColor(Paint.dropLitEdge.cgColor)
        g.fillEllipse(in: CGRect(x: Self.left + 1, y: statusFrame.minY + 4.5, width: 5, height: 5))
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    override func accessibilityLabel() -> String? {
        [words.name, words.badge, words.note, words.about, words.status].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

private final class Cards: NSView {
    override var isFlipped: Bool { true }
}

final class EncountersWindowController: NSObject, NSWindowDelegate {
    var onToggle: (() -> Void)?
    // Whether the crab is on, and its runtime; nil when off, so an open window never reads the signal directory.
    var state: (() -> (enabled: Bool, runtime: EncounterRuntime?))?
    var canPlay: (() -> Bool)?
    var onTry: ((EncounterSpec) -> Void)?
    var onTryCardboard: (() -> Void)?
    var onCardboardSwitch: ((Bool) -> Void)?
    var canPlayCardboard: (() -> Bool)?
    var onWorksChanged: (() -> Void)?
    // Ends the Encounter with this id at once if it is on stage: switched off, removed or updated.
    var onCancel: ((String) -> Void)?

    private let window: NSWindow
    private let content = DropView(frame: NSRect(x: 0, y: 0, width: width, height: 300))
    private let intro = NSTextField(wrappingLabelWithString: "")
    private let list = NSScrollView()
    private let strip = DropStrip()
    private lazy var importButton = PillButton(.primary, .folder, self, #selector(chooseFile))
    private lazy var pasteButton = PillButton(.plain, .clipboard, self, #selector(paste))
    private var tryButtons: [PillButton] = []
    private var cardboardTry: PillButton?
    private var shown: [String]?
    private var refresh: Timer?
    private var copiedUntil = Date.distantPast

    static let width: CGFloat = 464
    // Beyond this the cards scroll.
    static let listHeight: CGFloat = 520

    override init() {
        window = NSWindow(contentRect: content.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = content
        super.init()
        window.delegate = self
        window.initialFirstResponder = content

        intro.textColor = Paint.muted
        intro.isSelectable = false
        intro.font = .systemFont(ofSize: 13)
        list.drawsBackground = false
        list.documentView = Cards()
        list.autohidesScrollers = true
        list.verticalScrollElasticity = .none
        for view in [intro, list, strip, importButton, pasteButton] { content.addSubview(view) }
        content.onData = { [weak self] in self?.importData($0) }
        content.onPaste = { [weak self] in self?.paste() }
        content.onHover = { [weak self] in self?.strip.lit = $0 }
    }

    // Fills the window without showing it.
    func prepare() {
        let text = Settings.language.encountersText, words = worksText
        let bare = { (title: String) in title.trimmingCharacters(in: CharacterSet(charactersIn: "….")) }
        window.title = bare(text.menuTitle)
        intro.stringValue = words.intro
        importButton.title = bare(Settings.language.skinText.chooseFile)
        pasteButton.title = Settings.language.skinText.paste
        strip.hint = words.dropHint
        if !window.isVisible { strip.say("") }
        shown = nil
        update()
    }

    func show() {
        prepare()
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        // As often as the reader looks at the signals.
        refresh?.invalidate()
        refresh = Timer.scheduledTimer(withTimeInterval: EncounterRuntime.pollInterval, repeats: true) { [weak self] _ in
            self?.update()
        }
    }

    var contentView: NSView? { window.contentView }

    // The window the cat may sit on while it is in front: not while a sheet or panel covers it.
    var perchWindow: NSWindow? { window.isVisible && window.isKeyWindow ? window : nil }

    private var library: EncounterLibrary? { EncounterLibrary.standard }

    // The cards are laid out anew whenever something on them reads differently.
    func update() {
        guard let (enabled, runtime) = state?() else { return }
        let works = library?.list() ?? []
        let status = crabStatus(enabled, runtime), copied = Date() < copiedUntil
        let next = works.map { "\($0.id)@\($0.version)" } + ["\(enabled)", status, "\(copied)"]
        if next != shown {
            shown = next
            rebuild(works, crab: enabled, status, copied: copied)
        }
        refreshTry()
    }

    private func crabStatus(_ enabled: Bool, _ runtime: EncounterRuntime?) -> String {
        let visit = runtime?.visit ?? EncounterRuntime.Visit.none
        let lines = EncounterRuntime.statusLines(Settings.language.encountersText, enabled: enabled, visit: visit,
                                                 heard: runtime?.lastHeard, now: Date().timeIntervalSince1970)
        // The first line only repeats the switch when the crab is simply on.
        return enabled ? lines.dropFirst(visit == EncounterRuntime.Visit.none ? 1 : 0).joined(separator: " · ") : ""
    }

    func refreshTry() {
        let free = canPlay?() ?? false
        tryButtons.forEach { $0.isEnabled = free }
        cardboardTry?.isEnabled = canPlayCardboard?() ?? false
    }

    private func rebuild(_ works: [EncounterSpec], crab enabled: Bool, _ status: String, copied: Bool) {
        let text = Settings.language.encountersText, words = worksText, language = Settings.language.setting
        let width = Self.width - 32
        let toggle = { (on: Bool, action: Selector, id: String) -> SlideSwitch in
            let toggle = SlideSwitch(on: on, self, action)
            toggle.identifier = NSUserInterfaceItemIdentifier(id)
            return toggle
        }
        let button = { (look: PillButton.Look, sign: Sign, title: String, action: Selector, id: String) -> PillButton in
            let button = PillButton(look, sign, size: 12, self, action)
            button.title = title
            button.identifier = NSUserInterfaceItemIdentifier(id)
            return button
        }
        let crab = BuiltInEncounters.crab
        let boxTry = button(.plain, .play, words.tryButton, #selector(tryCardboard), CardboardStage.id)
        cardboardTry = boxTry
        tryButtons = []
        var cards = [
            EncounterCard(.crab, .init(name: crab?.name(for: language) ?? "", badge: words.builtIn,
                                       about: crab?.description(for: language) ?? "", status: status),
                          actions: [button(.plain, .sparkles, copied ? text.copied : text.copyGuide, #selector(copyInstallGuide), "crab")],
                          toggle: toggle(enabled, #selector(switchedCrab), "crab"), width: width),
            EncounterCard(.cardboard, .init(name: CardboardStage.name(for: language), badge: words.builtIn, note: words.windowOnly,
                                            about: words.cardboardAbout, status: words.asleep),
                          actions: [boxTry],
                          toggle: toggle(Settings.encounterEnabled(CardboardStage.id), #selector(switchedCardboard(_:)), CardboardStage.id),
                          width: width),
        ]
        let builtIns = BuiltInEncounters.scripted
        let imported = works.sorted { $0.name(for: language).localizedStandardCompare($1.name(for: language)) == .orderedAscending }
        for spec in builtIns + imported {
            let builtIn = builtIns.contains { $0.id == spec.id }
            let tryIt = button(.plain, .play, words.tryButton, #selector(tryWork(_:)), spec.id)
            tryButtons.append(tryIt)
            let remove = builtIn ? [] : [button(.danger, .trash, words.removeButton, #selector(removeWork(_:)), spec.id)]
            cards.append(EncounterCard(spec.asset.map(EncounterThumbnail.Look.asset) ?? .none,
                                       .init(name: spec.name(for: language), badge: builtIn ? words.builtIn : words.by(spec.author, spec.version),
                                             about: spec.description(for: language), status: words.trigger(spec.trigger)),
                                       actions: [tryIt] + remove,
                                       toggle: toggle(Settings.encounterEnabled(spec.id), #selector(switchedWork(_:)), spec.id), width: width))
        }
        lay(cards)
    }

    private func lay(_ cards: [EncounterCard]) {
        guard let holder = list.documentView else { return }
        let scrolled = list.contentView.bounds.origin
        holder.subviews.forEach { $0.removeFromSuperview() }
        var y: CGFloat = 0
        for card in cards {
            card.frame.origin = NSPoint(x: 0, y: y)
            holder.addSubview(card)
            y = card.frame.maxY + 10
        }
        holder.frame = NSRect(x: 0, y: 0, width: Self.width - 32, height: y - 10)

        let introHeight = intro.attributedStringValue.size(within: Self.width - 44).height
        intro.frame = NSRect(x: 18, y: 14, width: Self.width - 36, height: introHeight)
        list.frame = NSRect(x: 16, y: intro.frame.maxY + 12, width: Self.width - 32, height: min(holder.frame.height, Self.listHeight))
        strip.frame = NSRect(x: 16, y: list.frame.maxY + 12, width: Self.width - 32, height: 49)
        let half = (Self.width - 40) / 2, buttons = strip.frame.maxY + 10
        importButton.frame = NSRect(x: 16, y: buttons, width: half, height: 36)
        pasteButton.frame = NSRect(x: 24 + half, y: buttons, width: half, height: 36)
        list.contentView.scroll(to: scrolled)
        list.reflectScrolledClipView(list.contentView)

        // The title bar stays where it is.
        let size = NSSize(width: Self.width, height: buttons + 52), top = window.frame.maxY
        if window.contentView?.frame.size != size {
            window.setContentSize(size)
            window.setFrameTopLeftPoint(NSPoint(x: window.frame.minX, y: top))
        }
    }

    func windowWillClose(_ notification: Notification) {
        refresh?.invalidate()
        refresh = nil
    }

    @objc private func copyInstallGuide() {
        guard let encounters = Bundle.main.resourceURL?.appendingPathComponent("encounters"),
              let guide = EncounterRuntime.guide(in: encounters) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(guide, forType: .string)
        copiedUntil = Date(timeIntervalSinceNow: 2)
        update()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.05) { [weak self] in self?.update() }
    }

    @objc private func switchedCardboard(_ sender: NSButton) {
        Settings.setEncounterEnabled(CardboardStage.id, sender.state == .on)
        onCardboardSwitch?(sender.state == .on)
        update()
    }

    @objc private func tryCardboard() {
        onTryCardboard?()
        update()
    }

    @objc private func switchedCrab() {
        onToggle?()
        update()
    }

    private func spec(_ sender: NSView) -> EncounterSpec? {
        (BuiltInEncounters.scripted + (library?.list() ?? [])).first { $0.id == sender.identifier?.rawValue }
    }

    @objc private func switchedWork(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        Settings.setEncounterEnabled(id, sender.state == .on)
        if sender.state == .off { onCancel?(id) }
        onWorksChanged?()
    }

    @objc private func tryWork(_ sender: NSButton) {
        guard let spec = spec(sender) else { return }
        onTry?(spec)
        update()
    }

    @objc private func removeWork(_ sender: NSButton) {
        guard let spec = spec(sender) else { return }
        let words = worksText, name = spec.name(for: Settings.language.setting)
        let alert = NSAlert()
        alert.messageText = words.removeTitle(name)
        alert.addButton(withTitle: words.removeButton)
        alert.addButton(withTitle: words.cancel)
        alert.beginSheetModal(for: window) { [weak self] answer in
            guard answer == .alertFirstButtonReturn, let self else { return }
            onCancel?(spec.id)
            library?.remove(spec.id)
            Settings.setEncounterEnabled(spec.id, nil)
            onWorksChanged?()
            strip.say(words.removed(name))
            update()
        }
    }

    @objc private func paste() {
        guard let data = DropView.data(from: .general) else { return }
        importData(data)
    }

    @objc private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [UTType(exportedAs: "io.github.viztopia.meltycat.encounter")]
        panel.beginSheetModal(for: window) { [weak self] answer in
            guard answer == .OK, let url = panel.url, let self else { return }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? Int.max
            let data = size <= EncounterMetadata.maxBytes ? try? Data(contentsOf: url) : nil
            DispatchQueue.main.async { self.importData(data ?? Data(count: EncounterMetadata.maxBytes + 1)) }
        }
    }

    func importData(_ data: Data) {
        guard let library else { return }
        let words = worksText
        let spec: EncounterSpec
        do { spec = try EncounterSpec.parse(data) } catch {
            strip.say(words.refused + Settings.language.colon + "\(error)", error: true)
            return
        }
        let name = spec.name(for: Settings.language.setting)
        let commit = { [weak self] in
            guard let self else { return }
            do {
                onCancel?(spec.id)
                if try library.install(data) == .added { Settings.setEncounterEnabled(spec.id, true) }
                strip.say(words.imported(name))
            } catch {
                strip.say(words.refused + Settings.language.colon + "\(error)", error: true)
            }
            onWorksChanged?()
            update()
        }
        guard library.existing(data) != nil else { return commit() }
        let alert = NSAlert()
        alert.messageText = words.updateTitle(name, spec.version)
        alert.addButton(withTitle: words.update)
        alert.addButton(withTitle: words.cancel)
        alert.beginSheetModal(for: window) { answer in
            if answer == .alertFirstButtonReturn { commit() }
        }
    }
}

// Prototype wording for imported encounters; the full table joins Localization.swift once the format settles.
struct WorksText {
    var intro, dropHint, builtIn, tryButton, removeButton, refused, update, cancel, trash: String
    var byFormat, removeFormat, removedFormat, importedFormat, updateFormat: String
    // The box needs more room beside the cat than a perch has.
    var cardboardAbout = "", asleep = "", windowOnly = ""

    func by(_ author: String, _ version: String) -> String {
        byFormat.replacingOccurrences(of: "{author}", with: author).replacingOccurrences(of: "{version}", with: version)
    }
    func trigger(_ trigger: EncounterSpec.Trigger) -> String {
        switch trigger { case .trash: trash }
    }
    func removeTitle(_ name: String) -> String { removeFormat.replacingOccurrences(of: "{name}", with: name) }
    func removed(_ name: String) -> String { removedFormat.replacingOccurrences(of: "{name}", with: name) }
    func imported(_ name: String) -> String { importedFormat.replacingOccurrences(of: "{name}", with: name) }
    func updateTitle(_ name: String, _ version: String) -> String {
        updateFormat.replacingOccurrences(of: "{name}", with: name).replacingOccurrences(of: "{version}", with: version)
    }
}

var worksText: WorksText {
    Settings.language.setting.hasPrefix("zh")
        ? WorksText(intro: "小猫在桌面上会遇到的小事。每件可以单独开关。",
                    dropHint: "把际遇文件拖到这里，或粘贴它的内容", builtIn: "内置", tryButton: "试一下",
                    removeButton: "卸载", refused: "无法导入", update: "更新", cancel: "取消",
                    trash: "把文件移到废纸篓时", byFormat: "{author} · {version}", removeFormat: "卸载「{name}」？",
                    removedFormat: "已卸载「{name}」", importedFormat: "已导入「{name}」",
                    updateFormat: "用 {version} 更新「{name}」？",
                    cardboardAbout: "有个纸箱送上门，小猫会咬上几口。趁它咬的时候抓住纸箱，左右喂到它嘴边。",
                    asleep: "小猫睡着时", windowOnly: "仅限窗口")
        : WorksText(intro: "Little things that happen to your cat on the desktop. Each can be switched on or off.",
                    dropHint: "Drop an encounter file here, or paste its text",
                    builtIn: "Built in", tryButton: "Try", removeButton: "Remove", refused: "Couldn't import",
                    update: "Update", cancel: "Cancel", trash: "When you move a file to the Trash",
                    byFormat: "{author} · {version}", removeFormat: "Remove “{name}”?", removedFormat: "Removed “{name}”",
                    importedFormat: "Imported “{name}”", updateFormat: "Update “{name}” to {version}?",
                    cardboardAbout: "A box turns up and the cat bites it. Grab the box while it bites and feed it to its mouth.",
                    asleep: "While the cat sleeps", windowOnly: "Not on a perch")
}
