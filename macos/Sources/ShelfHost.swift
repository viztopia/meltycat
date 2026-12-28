import AppKit

// What the pointer rests on in the menu: the cat tries it on at once, and nothing is kept until it is chosen.
enum MenuPreview: Equatable {
    case cat(SkinChoice), perch(ShelfChoice)

    init?(_ item: NSMenuItem?) {
        guard let item, let setting = item.representedObject as? String else { return nil }
        if item.action == #selector(AppDelegate.chooseSkin(_:)), let choice = SkinChoice(setting: setting) {
            self = .cat(choice)
        } else if item.action == #selector(AppDelegate.pickShelf(_:)), let choice = ShelfChoice(setting: setting) {
            self = .perch(choice)
        } else {
            return nil
        }
    }
}

extension AppDelegate {
    func refreshShelf() {
        var choice = Settings.shelf
        if case .perch(let tried)? = menuPreview { choice = tried }
        shelfWindow.spec = choice.spec ?? ShelfChoice.first.spec
    }

    // The menu lets go of an item a moment before it says that the item was chosen, so the old look waits a little
    // before it comes back.
    func preview(_ next: MenuPreview?) {
        menuPreviewEnd?.cancel()
        menuPreviewEnd = nil
        guard next != menuPreview else { return }
        guard next == nil else { return tryOn(next) }
        let end = DispatchWorkItem { [weak self] in self?.tryOn(nil) }
        menuPreviewEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: end)
    }

    private func tryOn(_ next: MenuPreview?) {
        menuPreview = next
        refreshShelf()
        var wanted = skin
        if case .cat(let tried)? = next { wanted = tried }
        if wanted != worn, let look = look(of: wanted) {
            worn = wanted
            spec = look
        }
        if !screensAsleep { frame() }
    }

    // What was tried on has been chosen: it stays as it is.
    func endPreview() {
        menuPreviewEnd?.cancel()
        menuPreviewEnd = nil
        menuPreview = nil
    }

    func look(of choice: SkinChoice) -> SkinSpec? {
        switch choice {
        case .builtin(let builtin): BuiltinSkins.spec(builtin)
        case .custom(let id): CustomSkins.spec(id)
        }
    }

    // A place to show what is tried on: a perch when one is tried and none is up, or when the cat has nowhere to lie.
    func previewPerch(instead ordinary: Perch?) -> Perch? {
        switch menuPreview {
        case .perch? where ordinary?.room == nil, .cat? where ordinary == nil: break
        default: return nil
        }
        let mouse = NSEvent.mouseLocation
        return findPerch(on: nil, near: CGPoint(x: mouse.x, y: primaryScreenHeight - mouse.y), shows: .always)
    }

    func chooseShelf(_ choice: ShelfChoice) {
        Settings.shelf = choice
        if Settings.shelfMode == .off { Settings.shelfMode = .fullScreen }
        endPreview()
        refreshShelf()
        rebuildMenu()
        skinWindow.refresh()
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
        preview(MenuPreview(item))
    }

    func menuDidClose(_ menu: NSMenu) { preview(nil) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item.action != #selector(resetShelfSpot) || Settings.shelfSpot != Shelf.home
    }
}
