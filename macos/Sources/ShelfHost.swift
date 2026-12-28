import AppKit

extension AppDelegate {
    // A board under the pointer in the menu shows on the cat's perch at once, before it is chosen.
    func refreshShelf() {
        shelfWindow.spec = (shelfPreview ?? Settings.shelf).spec ?? ShelfChoice.first.spec
    }

    // The menu lets go of an item a moment before it says that the item was chosen, so the old board waits a little
    // before it comes back.
    func previewShelf(_ choice: ShelfChoice?) {
        shelfPreviewEnd?.cancel()
        shelfPreviewEnd = nil
        guard choice != shelfPreview else { return }
        if choice != nil {
            shelfPreview = choice
            refreshShelf()
            return
        }
        let end = DispatchWorkItem { [weak self] in
            self?.shelfPreview = nil
            self?.refreshShelf()
        }
        shelfPreviewEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: end)
    }

    func chooseShelf(_ choice: ShelfChoice) {
        Settings.shelf = choice
        if Settings.shelfMode == .off { Settings.shelfMode = .fullScreen }
        shelfPreviewEnd?.cancel()
        shelfPreviewEnd = nil
        shelfPreview = nil
        refreshShelf()
        rebuildMenu()
        if !screensAsleep { frame() }
    }

    func dragShelf(to corner: CGPoint) {
        guard let room = shelfRoom, let scale = displayed?.placement.scale else { return }
        Settings.shelfSpot = Shelf.spot(corner: corner, in: room, size: scale)
        frame()
    }

    func addShelfMenu(to menu: NSMenu) {
        let text = Settings.language.shelfText
        let choices = NSMenu()
        choices.delegate = self
        for (mode, name) in [(ShelfMode.off, text.off), (.fullScreen, text.inFullScreen), (.always, text.always)] {
            let item = choices.addItem(withTitle: name, action: #selector(pickShelfMode(_:)), keyEquivalent: "")
            item.target = self
            item.tag = ShelfMode.allCases.firstIndex(of: mode)!
            item.state = mode == Settings.shelfMode ? .on : .off
        }
        choices.addItem(.separator())
        let add = { (title: String, choice: ShelfChoice) in
            let item = choices.addItem(withTitle: title, action: #selector(self.pickShelf(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = choice.setting
            item.state = choice == Settings.shelf ? .on : .off
        }
        for (id, name) in zip(BuiltinShelves.order, text.names) { add(name, .builtin(id)) }
        let customs = CustomShelves.all()
        if !customs.isEmpty {
            choices.addItem(.separator())
            for custom in customs { add(custom.spec.name, .custom(custom.id)) }
        }
        choices.addItem(.separator())
        choices.addItem(withTitle: text.change, action: #selector(openShelfWindow), keyEquivalent: "").target = self
        choices.addItem(withTitle: text.reset, action: #selector(resetShelfSpot), keyEquivalent: "").target = self
        menu.addItem(withTitle: text.title, action: nil, keyEquivalent: "").submenu = choices
    }

    @objc func pickShelfMode(_ sender: NSMenuItem) {
        Settings.shelfMode = ShelfMode.allCases[sender.tag]
        rebuildMenu()
        if !screensAsleep { frame() }
    }

    @objc func resetShelfSpot() {
        Settings.shelfSpot = Shelf.home
        if !screensAsleep { frame() }
    }

    @objc func pickShelf(_ sender: NSMenuItem) {
        guard let setting = sender.representedObject as? String, let choice = ShelfChoice(setting: setting) else { return }
        chooseShelf(choice)
    }

    @objc func openShelfWindow() {
        skinWindow.show(current: skin, spec: spec, tab: .perch)
    }
}

extension AppDelegate: NSMenuDelegate, NSMenuItemValidation {
    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        previewShelf((item?.representedObject as? String).flatMap(ShelfChoice.init(setting:)))
    }

    func menuDidClose(_ menu: NSMenu) { previewShelf(nil) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action != #selector(resetShelfSpot) || Settings.shelfSpot != Shelf.home
    }
}
