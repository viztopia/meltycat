import AppKit

// addItem(withTitle:) drops an earlier item of the same title, so items go in through the menu and are found by id.
func fillSkinPopup(_ popup: NSPopUpButton, skins: [CustomSkin], current: SkinChoice) {
    var chosen: String?
    if case .custom(let id) = current { chosen = id }
    fill(popup, skins.map { ($0.id, $0.spec.name) }, chosen: chosen)
}

func fillSkinPopup(_ popup: NSPopUpButton, shelves: [CustomShelf], current: ShelfChoice) {
    var chosen: String?
    if case .custom(let id) = current { chosen = id }
    fill(popup, shelves.map { ($0.id, $0.spec.name) }, chosen: chosen)
}

private func fill(_ popup: NSPopUpButton, _ items: [(id: String, name: String)], chosen: String?) {
    popup.removeAllItems()
    for (id, name) in items {
        let item = NSMenuItem(title: name, action: nil, keyEquivalent: "")
        item.representedObject = id
        popup.menu?.addItem(item)
    }
    popup.selectItem(at: chosen.map { popup.indexOfItem(withRepresentedObject: $0) } ?? -1)
}
