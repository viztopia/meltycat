import AppKit
import ServiceManagement

// One small window for the settings that used to be menu items, so the menu keeps to cats, Encounters and music.
// The cat sits on this window while it is in front, so the size slider shows its effect on the cat itself.
final class SettingsWindowController: NSObject, NSWindowDelegate {
    var onSize: (() -> Void)?
    var onLanguage: (() -> Void)?
    var onPoof: (() -> Void)?
    var onLogin: (() -> Void)?

    private let window: NSWindow
    private let sizeLabel = NSTextField(labelWithString: "")
    private let slider = NSSlider(value: 1, minValue: Double(CatSize.range.lowerBound),
                                  maxValue: Double(CatSize.range.upperBound), target: nil, action: nil)
    private let sizeValue = NSTextField(labelWithString: "")
    private let poofLabel = NSTextField(labelWithString: "")
    private let poofPopup = NSPopUpButton()
    private let languageLabel = NSTextField(labelWithString: "")
    private let languagePopup = NSPopUpButton()
    private let login = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let updates = NSButton(checkboxWithTitle: "", target: nil, action: nil)

    private let content = SettingsPaper(frame: NSRect(x: 0, y: 0, width: 384, height: 210))

    override init() {
        window = NSWindow(contentRect: content.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        super.init()
        window.delegate = self

        slider.numberOfTickMarks = CatSize.ticks.count
        slider.isContinuous = true
        slider.target = self
        slider.action = #selector(sizeChanged)
        sizeValue.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        sizeValue.alignment = .right
        sizeValue.textColor = Paint.link
        poofPopup.target = self
        poofPopup.action = #selector(poofChanged)
        languagePopup.target = self
        languagePopup.action = #selector(languageChanged)
        login.target = self
        login.action = #selector(loginChanged)
        updates.target = self
        updates.action = #selector(updatesChanged)
        for (label, control) in [(sizeLabel, slider), (poofLabel, poofPopup), (languageLabel, languagePopup)] as [(NSTextField, NSControl)] {
            label.textColor = Paint.ink
            control.setAccessibilityTitleUIElement(label)
        }
        for view in [sizeLabel, slider, sizeValue, poofLabel, poofPopup, languageLabel, languagePopup, login, updates] { content.addSubview(view) }
        window.contentView = content
        window.initialFirstResponder = content
    }

    // Longer words push the second column to the right; the window keeps its width.
    private func lay() {
        let labels = [sizeLabel, poofLabel, languageLabel], right = content.bounds.width - 20
        let column = max(108, labels.map { ceil($0.intrinsicContentSize.width) }.max()! + 34)
        let place = { (view: NSView, x: CGFloat, middle: CGFloat, width: CGFloat) in
            let height = view.intrinsicContentSize.height
            view.frame = view.frame(forAlignmentRect: NSRect(x: x, y: middle - height / 2, width: width, height: height))
        }
        for (label, middle) in zip(labels, [26, 62, 99] as [CGFloat]) { place(label, 20, middle, column - 26) }
        place(slider, column, 26, right - column - 50)
        place(sizeValue, right - 48, 26, 48)
        place(poofPopup, column, 62, right - column)
        place(languagePopup, column, 99, right - column)
        place(login, 20, 148, right - 20)
        place(updates, 20, login.isHidden ? 148 : 179, right - 20)
        window.setContentSize(NSSize(width: 384, height: login.isHidden ? 179 : 210))
    }

    // The window the cat may sit on while it is in front.
    var perchWindow: NSWindow? { window.isVisible && window.isKeyWindow ? window : nil }

    func show() {
        prepare()
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    // Refills every row from the current settings and language.
    func prepare() {
        let language = Settings.language
        window.title = language.settingsText.menuTitle.trimmingCharacters(in: CharacterSet(charactersIn: "…."))
        sizeLabel.stringValue = language.settingsText.size
        poofLabel.stringValue = language.poofText.title
        languageLabel.stringValue = language.menuLabel
        slider.doubleValue = Double(Settings.catSize)
        sizeValue.stringValue = CatSize.percent(Settings.catSize)

        poofPopup.removeAllItems()
        for (mode, title) in zip(PoofMode.allCases, language.poofText.modes) {
            poofPopup.addItem(withTitle: title)
            poofPopup.lastItem?.representedObject = mode.setting
            if mode == Settings.poof { poofPopup.select(poofPopup.lastItem) }
        }
        languagePopup.removeAllItems()
        for choice in Language.all {
            languagePopup.addItem(withTitle: choice.name)
            languagePopup.lastItem?.representedObject = choice.setting
            if choice == language { languagePopup.select(languagePopup.lastItem) }
        }
        login.title = language.loginText.openAtLogin
        if #available(macOS 13.0, *) {
            login.isHidden = false
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        } else {
            login.isHidden = true
        }
        updates.title = language.updateText.automatically
        updates.state = Settings.autoCheckUpdates ? .on : .off
        lay()
    }

    @objc private func sizeChanged() {
        let size = CatSize.snapped(CGFloat(slider.doubleValue))
        slider.doubleValue = Double(size)
        sizeValue.stringValue = CatSize.percent(size)
        guard size != Settings.catSize else { return }
        Settings.catSize = size
        onSize?()
    }

    @objc private func poofChanged() {
        guard let setting = poofPopup.selectedItem?.representedObject as? String, let mode = PoofMode(setting: setting)
        else { return }
        Settings.poof = mode
        onPoof?()
    }

    @objc private func languageChanged() {
        guard let setting = languagePopup.selectedItem?.representedObject as? String,
              let language = Language(setting: setting) else { return }
        Settings.language = language
        prepare()
        onLanguage?()
    }

    @objc private func loginChanged() {
        onLogin?()
        prepare()
    }

    @objc private func updatesChanged() {
        Settings.autoCheckUpdates = updates.state == .on
    }
}

private final class SettingsPaper: NSView {
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { window?.performClose(nil) } else { super.keyDown(with: event) }
    }

    override func draw(_ dirtyRect: NSRect) {
        Paint.paper.setFill()
        bounds.fill()
        Paint.line.setFill()
        NSRect(x: 20, y: 125, width: bounds.width - 40, height: 1).fill()
    }
}
