import AppKit

// What the skin window leafs through: every cat, or every perch, the imported ones last.
struct WardrobeChoices {
    struct Choice: Equatable {
        var setting: String
        var title: String
        var imported: Bool
    }

    var all: [Choice]
    var current: Int

    var now: Choice { all[current] }

    static func cats(_ language: Language, _ imports: [CustomSkin], worn: SkinChoice) -> WardrobeChoices {
        choices(zip(Skin.menuOrder, language.skinNames).map { ($0.setting, $1) },
                imports.map { (SkinChoice.custom($0.id).setting, $0.spec.name) }, worn.setting)
    }

    static func perches(_ language: Language, _ imports: [CustomShelf], used: ShelfChoice) -> WardrobeChoices {
        choices(Array(zip(BuiltinShelves.order, language.shelfText.names)),
                imports.map { (ShelfChoice.custom($0.id).setting, $0.spec.name) }, used.setting)
    }

    private static func choices(_ builtin: [(String, String)], _ imports: [(String, String)], _ setting: String) -> WardrobeChoices {
        let all = builtin.map { Choice(setting: $0.0, title: $0.1, imported: false) }
            + imports.map { Choice(setting: $0.0, title: $0.1, imported: true) }
        return WardrobeChoices(all: all, current: all.firstIndex { $0.setting == setting } ?? 0)
    }

    func stepped(_ by: Int) -> Int { (current + by + all.count) % all.count }

    // Rows are told apart by their tags, since imports may share a name.
    func menu(target: AnyObject?, action: Selector?) -> NSMenu {
        let menu = NSMenu()
        for (index, choice) in all.enumerated() {
            if index > 0 && choice.imported && !all[index - 1].imported { menu.addItem(.separator()) }
            let item = menu.addItem(withTitle: choice.title, action: action, keyEquivalent: "")
            item.target = target
            item.tag = index
            item.state = index == current ? .on : .off
        }
        return menu
    }
}
