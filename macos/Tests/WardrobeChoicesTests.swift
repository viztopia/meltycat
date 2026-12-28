import AppKit

func wardrobeChoicesTests() {
    let skin = { (id: String, name: String) in
        CustomSkin(id: id, spec: try! SkinSpec.parse(Data(##"{"formatVersion": 1, "name": "\##(name)", "body": "shorthair", "palette": {"coat": "#EEEEEE", "iris": "#88AAFF"}}"##.utf8)))
    }
    let english = Language.all.first { $0.setting == "en" }!
    let imports = [skin("a", "Calico"), skin("s1", "Snowman Cat"), skin("s2", "Snowman Cat")]
    let cats = WardrobeChoices.cats(english, imports, worn: .custom("s2"))
    check(cats.all.count == Skin.menuOrder.count + 3, "wardrobe: every cat is in the list, built in or brought home")
    check(cats.all.prefix(2).map(\.title) == ["Ragdoll", "Ragdoll Mix"] && cats.all.first?.imported == false, "wardrobe: in menu order")
    check(cats.current == cats.all.count - 1 && cats.now.setting == "custom:s2" && cats.now.imported, "wardrobe: opens on the worn cat")
    check(cats.stepped(1) == 0 && cats.stepped(-1) == cats.current - 1, "wardrobe: the arrows go round")

    let menu = cats.menu(target: nil, action: nil)
    let rows = menu.items.filter { !$0.isSeparatorItem }
    check(rows.map(\.tag) == Array(cats.all.indices), "wardrobe: imports sharing a name each keep a row")
    check(rows.filter { $0.state == .on }.map(\.tag) == [cats.current], "wardrobe: the worn cat alone is ticked")
    check(menu.items.firstIndex { $0.isSeparatorItem } == Skin.menuOrder.count, "wardrobe: imports stand apart")

    check(WardrobeChoices.cats(english, [], worn: .custom("gone")).current == 0, "wardrobe: a cat that has gone falls back to the first")
    let perch = CustomShelf(id: "p", spec: ShelfSpec(name: "Plank", author: "", shapes: []))
    let perches = WardrobeChoices.perches(english, [perch], used: .builtin("sisal"))
    check(perches.all.map(\.title) == ["Maple", "Honey Wood", "Dipped", "Branch", "Sisal", "Live Edge", "Plank"], "wardrobe: the perches by name")
    check(perches.now.setting == "sisal" && perches.all.last?.setting == "custom:p", "wardrobe: opens on the perch in use")
    for language in Language.all {
        let zh = language.setting.hasPrefix("zh") ? "zh/" : ""
        check(language.perchesPageURL.absoluteString == "https://meltycat.app/\(zh)skins/#perches", "\(language.setting): its page of perches")
        check(language.skinsPageURL.absoluteString == "https://meltycat.app/\(zh)skins/", "\(language.setting): its page of cats")
        check(language.shelfText.perchesPage.contains("meltycat.app"), "\(language.setting): says where more perches are")
    }
}

// Under a pointer in the menu a cat comes and goes at once, however long an ordinary change waits to settle.
func previewPresenceTests() {
    var presence = PerchPresence()
    check(presence.show(7) == .appear && presence.shown == 7, "preview: a hidden cat is there at once")
    check(presence.show(7) == nil, "preview: and stays")
    check(presence.show(8) == .move && presence.shown == 8, "preview: or changes places at once")
    check(presence.update(now: 0, observed: nil, holding: false) == nil, "preview: afterwards a loss settles as ever")
    check(presence.show(8) == nil && presence.update(now: 5, observed: nil, holding: false) == nil,
          "preview: which starts its wait afresh")
}
