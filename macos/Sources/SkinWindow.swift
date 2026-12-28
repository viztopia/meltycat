import AppKit
import UniformTypeIdentifiers

// The cat on a window ledge, as it will appear, for checking a skin before and after import.
final class SkinPreview: NSView {
    var spec: SkinSpec? { didSet { needsDisplay = true } }
    // Given, the cat lies on this instead of a window.
    var shelf: ShelfSpec? { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 260, height: 226) }

    override func draw(_ dirtyRect: NSRect) {
        guard let spec, let g = NSGraphicsContext.current?.cgContext else { return }
        // Views no longer clip to their bounds by default on recent macOS.
        g.clip(to: bounds)
        if let shelf {
            let area = ShelfSpec.area.union(CGRect(x: 0, y: 0, width: 200, height: 176))
            let scale = min(bounds.width / area.width, bounds.height / area.height)
            g.translateBy(x: (bounds.width - area.width * scale) / 2, y: 0)
            g.scaleBy(x: scale, y: scale)
            g.translateBy(x: -area.minX, y: -area.minY)
            ShelfRenderer.draw(in: g, shelf)
            CatRenderer.draw(in: g, pose: .awake, spec: spec, headroom: CGFloat(CatGeometry.topPadding))
            return
        }
        // The ledge starts a little left of the head and the longhair tail reaches x = 200: centre that span.
        let left: CGFloat = -6, right: CGFloat = 200
        g.translateBy(x: (bounds.width - left - right) / 2, y: 6)
        let ledge = CGRect(x: left, y: CGFloat(CatGeometry.topPadding + CatGeometry.cornerY),
                           width: CGFloat(CatGeometry.cornerX) - left, height: bounds.height)
        g.addPath(CGPath(roundedRect: ledge, cornerWidth: 8, cornerHeight: 8, transform: nil))
        g.setFillColor(NSColor.windowBackgroundColor.blended(withFraction: 0.5, of: .gray)?.cgColor ?? .white)
        g.fillPath()
        g.translateBy(x: 0, y: CGFloat(CatGeometry.topPadding))
        CatRenderer.draw(in: g, pose: .awake, spec: spec, headroom: CGFloat(CatGeometry.topPadding))
    }
}

// Accepts dropped files or text anywhere in the window, and ⌘V.
final class DropView: NSView {
    var onData: ((Data) -> Void)?
    var onPaste: (() -> Void)?
    // A drag is over the window.
    var onHover: ((Bool) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .string])
    }

    required init?(coder: NSCoder) { nil }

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

// Where to drop a file: a dashed box with the hint and the buttons that do the same, lit while a drag is over the
// window. The whole window takes the drop; the box only shows where it goes.
final class DropZone: NSView {
    let hint = NSTextField(wrappingLabelWithString: "")
    private let icon = NSImageView()
    var lit = false { didSet { needsDisplay = true; icon.contentTintColor = lit ? .controlAccentColor : .tertiaryLabelColor } }

    init(buttons: [NSButton]) {
        super.init(frame: .zero)
        icon.image = NSImage(systemSymbolName: "square.and.arrow.down", accessibilityDescription: nil)
        icon.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 22, weight: .light)
        icon.contentTintColor = .tertiaryLabelColor
        hint.alignment = .center
        hint.textColor = .secondaryLabelColor
        let row = NSStackView(views: buttons)
        let stack = NSStackView(views: [icon, hint, row])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            hint.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -32),
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10)
        if lit {
            NSColor.controlAccentColor.withAlphaComponent(0.08).setFill()
            box.fill()
        }
        box.lineWidth = lit ? 2 : 1.2
        box.setLineDash([5, 4], count: 2, phase: 0)
        (lit ? NSColor.controlAccentColor : NSColor.tertiaryLabelColor).setStroke()
        box.stroke()
    }
}

final class SkinWindowController: NSObject {
    var onImported: ((CustomSkin) -> Void)?
    var onDeleted: ((String) -> Void)?
    var onSelected: ((SkinChoice) -> Void)?
    var onShelfChosen: ((ShelfChoice) -> Void)?
    var onShelfDeleted: ((String) -> Void)?

    enum Tab: Int { case cat, perch }

    private var tab = Tab.cat
    private var current = SkinChoice.builtin(.black)
    private let window: NSWindow
    private let tabs = NSSegmentedControl(labels: ["", ""], trackingMode: .selectOne, target: nil, action: nil)
    private let preview = SkinPreview()
    private let status = NSTextField(wrappingLabelWithString: "")
    private let chooseButton = NSButton(title: "", target: nil, action: nil)
    private let pasteButton = NSButton(title: "", target: nil, action: nil)
    private let guideButton = NSButton(title: "", target: nil, action: nil)
    private let customs = NSPopUpButton()
    private let deleteButton = NSButton(title: "", target: nil, action: nil)
    private let siteButton = NSButton(title: "", target: nil, action: nil)
    private lazy var customRow = NSStackView(views: [customs, deleteButton])
    private lazy var zone = DropZone(buttons: [chooseButton, pasteButton])
    private var text = Settings.language.skinText

    override init() {
        let content = DropView(frame: NSRect(x: 0, y: 0, width: 420, height: 466))
        window = NSWindow(contentRect: content.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = content
        super.init()

        status.alignment = .center
        status.isSelectable = true
        for (button, action) in [(chooseButton, #selector(chooseFile)), (pasteButton, #selector(paste)),
                                 (guideButton, #selector(copyGuide)), (deleteButton, #selector(deleteCustom))] {
            button.bezelStyle = .rounded
            button.target = self
            button.action = action
        }
        customs.target = self
        customs.action = #selector(selectCustom)
        siteButton.isBordered = false
        siteButton.target = self
        siteButton.action = #selector(openSkinsPage)

        tabs.target = self
        tabs.action = #selector(switchedTab)

        let stack = NSStackView(views: [tabs, preview, zone, guideButton, siteButton, status, customRow])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 20, bottom: 20, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor),
            zone.widthAnchor.constraint(equalToConstant: 360),
            status.widthAnchor.constraint(equalToConstant: 360),
        ])
        content.onData = { [weak self] in self?.importData($0) }
        content.onPaste = { [weak self] in self?.paste() }
        content.onHover = { [weak self] in self?.zone.lit = $0 }
    }

    func show(current: SkinChoice, spec: SkinSpec, tab: Tab) {
        self.tab = tab
        prepare(current: current, spec: spec)
        if !window.isVisible {
            status.stringValue = ""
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
        window.title = (tab == .cat ? text.changeSkin : perch.change).trimmingCharacters(in: CharacterSet(charactersIn: "…."))
        tabs.setLabel(perch.cats, forSegment: 0)
        tabs.setLabel(perch.title, forSegment: 1)
        tabs.selectedSegment = tab.rawValue
        zone.hint.stringValue = tab == .cat ? text.dropHint : perch.dropHint
        // The site has no perches yet.
        siteButton.isHidden = tab == .perch
        chooseButton.title = text.chooseFile
        pasteButton.title = text.paste
        guideButton.title = text.copyGuide
        deleteButton.title = text.delete
        siteButton.attributedTitle = NSAttributedString(string: text.skinsPage, attributes: [
            .foregroundColor: NSColor.linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue,
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)])
        update(current: current, spec: spec)
    }

    func update(current: SkinChoice, spec: SkinSpec) {
        self.current = current
        preview.spec = spec
        preview.shelf = tab == .cat ? nil : Settings.shelf.spec ?? ShelfChoice.first.spec
        if tab == .cat {
            fillSkinPopup(customs, skins: CustomSkins.all(), current: current)
        } else {
            fillSkinPopup(customs, shelves: CustomShelves.all(), current: Settings.shelf)
        }
        deleteButton.isEnabled = customs.selectedItem != nil
        customRow.isHidden = customs.numberOfItems == 0
    }

    private func turn(to tab: Tab) {
        guard tab != self.tab, let spec = preview.spec else { return }
        self.tab = tab
        status.stringValue = ""
        prepare(current: current, spec: spec)
    }

    @objc private func switchedTab() {
        turn(to: Tab(rawValue: tabs.selectedSegment) ?? .cat)
    }

    private func refresh() {
        preview.spec.map { update(current: current, spec: $0) }
    }

    // A cat or a perch, whichever side is showing.
    func importData(_ data: Data) {
        do {
            if ShelfSpec.isPerch(data) {
                turn(to: .perch)
                let shelf = try CustomShelves.save(data)
                onShelfChosen?(.custom(shelf.id))
                refresh()
                status.textColor = .labelColor
                status.stringValue = text.imported + Settings.language.colon + shelf.spec.name
                return
            }
            let skin = try CustomSkins.save(data)
            turn(to: .cat)
            status.textColor = .labelColor
            status.stringValue = text.imported + Settings.language.colon + skin.spec.name
            onImported?(skin)
        } catch where SkinSpec.isAccessoryItem(data) {
            status.textColor = .labelColor
            status.stringValue = text.accessoryFile
        } catch {
            status.textColor = .systemRed
            status.stringValue = text.importFailed + Settings.language.colon + "\(error)"
        }
    }

    @objc private func openSkinsPage() {
        NSWorkspace.shared.open(Settings.language.skinsPageURL)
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
        status.textColor = .labelColor
        status.stringValue = self.text.guideCopied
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
        status.textColor = .labelColor
        status.stringValue = Settings.language.shelfText.guideCopied
    }

    @objc private func selectCustom() {
        guard let id = customs.selectedItem?.representedObject as? String else { return }
        if tab == .cat { onSelected?(.custom(id)) } else { onShelfChosen?(.custom(id)) }
        refresh()
    }

    @objc private func deleteCustom() {
        guard let id = customs.selectedItem?.representedObject as? String else { return }
        status.stringValue = ""
        if tab == .cat {
            CustomSkins.delete(id)
            onDeleted?(id)
        } else {
            CustomShelves.delete(id)
            onShelfDeleted?(id)
        }
        refresh()
    }
}
