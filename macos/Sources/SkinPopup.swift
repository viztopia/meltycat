import AppKit

// addItem(withTitle:) drops an earlier item of the same title, so items go in through the menu and are found by id.
func fillSkinPopup(_ popup: NSPopUpButton, skins: [CustomSkin], current: SkinChoice) {
    popup.removeAllItems()
    for skin in skins {
        let item = NSMenuItem(title: skin.spec.name, action: nil, keyEquivalent: "")
        item.representedObject = skin.id
        popup.menu?.addItem(item)
    }
    var index = -1
    if case .custom(let id) = current { index = popup.indexOfItem(withRepresentedObject: id) }
    popup.selectItem(at: index)
}
