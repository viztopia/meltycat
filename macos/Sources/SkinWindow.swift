import AppKit
import UniformTypeIdentifiers

// The paper everything lies on. Accepts dropped files or text anywhere, ⌘V, Esc and the left and right keys.
final class DropView: NSView {
    var onData: ((Data) -> Void)?
    var onPaste: (() -> Void)?
    // A drag is over the window.
    var onHover: ((Bool) -> Void)?
    var onStep: ((Int) -> Void)?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var focusRingType: NSFocusRingType { get { .none } set {} }

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .string])
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        Paint.paper.setFill()
        dirtyRect.fill()
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: window?.performClose(nil)
        case 123 where onStep != nil: onStep?(-1)
        case 124 where onStep != nil: onStep?(1)
        default: super.keyDown(with: event)
        }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        onHover?(true)
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { onHover?(false) }

    override func draggingEnded(_ sender: NSDraggingInfo) { onHover?(false) }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        onHover?(false)
        guard let data = DropView.data(from: sender.draggingPasteboard) else { return false }
        onData?(data)
        return true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "v" {
            onPaste?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    static func data(from pasteboard: NSPasteboard) -> Data? {
        if let url = (pasteboard.readObjects(forClasses: [NSURL.self]) as? [URL])?.first(where: \.isFileURL) {
            return try? Data(contentsOf: url)
        }
        return pasteboard.string(forType: .string).map { Data($0.utf8) }
    }
}

final class SkinWindowController: NSObject {
    var onImported: ((CustomSkin) -> Void)?
    var onDeleted: ((String) -> Void)?
    var onSelected: ((SkinChoice) -> Void)?
    var onShelfChosen: ((ShelfChoice) -> Void)?
    var onShelfDeleted: ((String) -> Void)?

    enum Tab: Int { case cat, perch }

    static let size = NSSize(width: 464, height: 440)

    private var tab = Tab.cat
    private var current = SkinChoice.builtin(.black)
    private var choices = WardrobeChoices(all: [], current: 0)
    private let window: NSWindow
    private let content = DropView(frame: NSRect(origin: .zero, size: size))
    private let scene = SkinScene()
    private let strip = DropStrip()
    private lazy var tabs = [PillButton(.tab, .cat, self, #selector(switchedTab(_:))),
                             PillButton(.tab, .shelf, self, #selector(switchedTab(_:)))]
    private lazy var previousButton = PillButton(.arrow, .back, self, #selector(previous))
    private lazy var nextButton = PillButton(.arrow, .forward, self, #selector(next))
    private lazy var nameButton = PillButton(.name, .down, self, #selector(showChoices))
    private lazy var deleteButton = PillButton(.danger, .trash, self, #selector(deleteCustom))
    private lazy var chooseButton = PillButton(.primary, .folder, self, #selector(chooseFile))
    private lazy var pasteButton = PillButton(.plain, .clipboard, self, #selector(paste))
    private lazy var guideButton = PillButton(.plain, .sparkles, self, #selector(copyGuide))
    private lazy var siteButton = PillButton(.link, .external, self, #selector(openPage))
    private var text = Settings.language.skinText

    override init() {
        window = NSWindow(contentRect: content.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = content
        super.init()

        let track = TabTrack()
        let places: [(NSView, NSRect)] = [
            (track, NSRect(x: 123, y: 9, width: 218, height: 36)),
            (tabs[0], NSRect(x: 126, y: 12, width: 106, height: 30)), (tabs[1], NSRect(x: 232, y: 12, width: 106, height: 30)),
            (scene, SkinScene.box.offsetBy(dx: 16, dy: 54)),
            (previousButton, NSRect(x: 28, y: 140, width: 36, height: 36)), (nextButton, NSRect(x: 400, y: 140, width: 36, height: 36)),
            (nameButton, .zero), (deleteButton, NSRect(x: 354, y: 266, width: 94, height: 32)),
            (strip, NSRect(x: 16, y: 303, width: 432, height: 49)),
            (chooseButton, NSRect(x: 16, y: 361, width: 148, height: 36)), (pasteButton, NSRect(x: 172, y: 361, width: 100, height: 36)),
            (guideButton, NSRect(x: 280, y: 361, width: 168, height: 36)), (siteButton, NSRect(x: 16, y: 403, width: 432, height: 28)),
        ]
        for (view, frame) in places {
            view.frame = frame
            content.addSubview(view)
        }
        for (index, button) in tabs.enumerated() { button.tag = index }
        content.onData = { [weak self] in self?.importData($0) }
        content.onPaste = { [weak self] in self?.paste() }
        content.onHover = { [weak self] in self?.strip.lit = $0 }
        content.onStep = { [weak self] in self?.browse($0) }
        window.initialFirstResponder = content
    }

    func show(current: SkinChoice, spec: SkinSpec, tab: Tab) {
        self.tab = tab
        prepare(current: current, spec: spec)
        if !window.isVisible {
            strip.say("")
            window.center()
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    var contentView: NSView? { window.contentView }

    // Fills the window without showing it.
    func prepare(current: SkinChoice, spec: SkinSpec) {
        text = Settings.language.skinText
        let perch = Settings.language.shelfText
        let bare = { (title: String) in title.trimmingCharacters(in: CharacterSet(charactersIn: "….")) }
        window.title = bare(tab == .cat ? text.changeSkin : perch.change)
        for (button, title) in zip(tabs, [perch.cats, perch.title]) {
            button.title = title
            button.chosen = button.tag == tab.rawValue
        }
        strip.hint = tab == .cat ? text.dropHint : perch.dropHint
        chooseButton.title = bare(text.chooseFile)
        pasteButton.title = text.paste
        guideButton.title = text.copyGuide
        deleteButton.title = text.delete
        siteButton.title = tab == .cat ? text.skinsPage : perch.perchesPage
        update(current: current, spec: spec)
    }

    func update(current: SkinChoice, spec: SkinSpec) {
        self.current = current
        scene.spec = spec
        scene.shelf = tab == .cat ? nil : Settings.shelf.spec ?? ShelfChoice.first.spec
        choices = tab == .cat ? .cats(Settings.language, CustomSkins.all(), worn: current)
            : .perches(Settings.language, CustomShelves.all(), used: Settings.shelf)
        nameButton.title = choices.now.title
        scene.setAccessibilityLabel(choices.now.title)
        previousButton.setAccessibilityLabel(choices.all[choices.stepped(-1)].title)
        nextButton.setAccessibilityLabel(choices.all[choices.stepped(1)].title)
        nameButton.frame = choices.now.imported ? NSRect(x: 112, y: 265, width: 240, height: 34) : NSRect(x: 82, y: 265, width: 300, height: 34)
        deleteButton.isHidden = !choices.now.imported
    }

    // After a perch was chosen or removed elsewhere.
    func refresh() {
        scene.spec.map { update(current: current, spec: $0) }
    }

    private func turn(to tab: Tab) {
        guard tab != self.tab, let spec = scene.spec else { return }
        self.tab = tab
        strip.say("")
        prepare(current: current, spec: spec)
    }

    @objc private func switchedTab(_ sender: NSButton) {
        turn(to: Tab(rawValue: sender.tag) ?? .cat)
    }

    private func select(_ index: Int) {
        guard index != choices.current, choices.all.indices.contains(index) else { return }
        strip.say("")
        let setting = choices.all[index].setting
        if tab == .cat { SkinChoice(setting: setting).map { onSelected?($0) } } else { ShelfChoice(setting: setting).map { onShelfChosen?($0) } }
        refresh()
    }

    private func browse(_ by: Int) { select(choices.stepped(by)) }

    @objc private func previous() { browse(-1) }
    @objc private func next() { browse(1) }

    @objc private func showChoices() {
        let menu = choices.menu(target: self, action: #selector(picked(_:)))
        menu.minimumWidth = 160
        menu.popUp(positioning: nil, at: NSPoint(x: (nameButton.bounds.width - menu.size.width) / 2, y: nameButton.bounds.maxY + 2),
                   in: nameButton)
    }

    @objc private func picked(_ sender: NSMenuItem) { select(sender.tag) }

    // A cat or a perch, whichever side is showing.
    func importData(_ data: Data) {
        do {
            if ShelfSpec.isPerch(data) {
                let shelf = try CustomShelves.save(data)
                turn(to: .perch)
                onShelfChosen?(.custom(shelf.id))
                refresh()
                strip.say(text.imported + Settings.language.colon + shelf.spec.name)
                return
            }
            let skin = try CustomSkins.save(data)
            turn(to: .cat)
            strip.say(text.imported + Settings.language.colon + skin.spec.name)
            onImported?(skin)
        } catch where SkinSpec.isAccessoryItem(data) {
            strip.say(text.accessoryFile)
        } catch {
            strip.say(text.importFailed + Settings.language.colon + "\(error)", error: true)
        }
    }

    @objc private func openPage() {
        NSWorkspace.shared.open(tab == .cat ? Settings.language.skinsPageURL : Settings.language.perchesPageURL)
    }

    @objc private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
            self?.importData(data)
        }
    }

    @objc private func paste() {
        guard let data = DropView.data(from: .general) else { return }
        importData(data)
    }

    // The guide plus two complete skins for the AI to start from.
    @objc private func copyGuide() {
        if tab == .perch { return copyPerchGuide() }
        guard let resources = Bundle.main.resourceURL,
              let guide = try? String(contentsOf: resources.appendingPathComponent("AI-GUIDE.md"), encoding: .utf8) else { return }
        var text = guide
        for (title, file) in [("shorthair template (li-hua)", "li-hua"), ("longhair template (ragdoll)", "ragdoll")] {
            if let skin = try? String(contentsOf: resources.appendingPathComponent("skins/\(file).meltycat"), encoding: .utf8) {
                text += "\n\n## Appendix: \(title)\n\n```json\n\(skin)```\n"
            }
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        strip.say(self.text.guideCopied)
    }

    private func copyPerchGuide() {
        guard let perches = Bundle.main.resourceURL?.appendingPathComponent("perches"),
              var guide = try? String(contentsOf: perches.appendingPathComponent("GUIDE.md"), encoding: .utf8) else { return }
        for id in ["maple", "branch"] {
            if let perch = try? String(contentsOf: perches.appendingPathComponent("\(id).meltyperch"), encoding: .utf8) {
                guide += "\n\n## Example: \(id)\n\n```json\n\(perch)```\n"
            }
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(guide, forType: .string)
        strip.say(Settings.language.shelfText.guideCopied)
    }

    @objc private func deleteCustom() {
        strip.say("")
        if tab == .cat, case .custom(let id)? = SkinChoice(setting: choices.now.setting) {
            CustomSkins.delete(id)
            onDeleted?(id)
        } else if case .custom(let id)? = ShelfChoice(setting: choices.now.setting) {
            CustomShelves.delete(id)
            onShelfDeleted?(id)
        }
        refresh()
    }
}
