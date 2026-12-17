import AppKit

func skinPopupTests() {
    let skin = { (id: String, name: String) in
        CustomSkin(id: id, spec: try! SkinSpec.parse(Data(##"{"formatVersion": 1, "name": "\##(name)", "body": "shorthair", "palette": {"coat": "#EEEEEE", "iris": "#88AAFF"}}"##.utf8)))
    }
    let skins = [skin("a", "Calico"), skin("s1", "Snowman Cat"), skin("s2", "Snowman Cat"), skin("ls", "Little Snowman")]
    let popup = NSPopUpButton()
    fillSkinPopup(popup, skins: skins, current: .custom("ls"))
    check(popup.itemArray.compactMap { $0.representedObject as? String } == ["a", "s1", "s2", "ls"],
          "skin popup: imports sharing a name each keep a row")
    check(popup.selectedItem?.representedObject as? String == "ls", "skin popup: the worn skin is the one selected")
    fillSkinPopup(popup, skins: skins, current: .builtin(.black))
    check(popup.selectedItem == nil, "skin popup: nothing is selected while a built-in skin is worn")
}
