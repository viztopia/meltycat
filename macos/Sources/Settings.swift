import CoreGraphics
import Foundation

// What is in the air: always around the cat, unlike a guest, who comes and goes.
enum Ambience: String {
    case none, snow
}

enum Settings {
    // Built-in values match the Windows build's meltycat-skin.txt; imported skins are "custom:<id>".
    static var skin: SkinChoice {
        get { UserDefaults.standard.string(forKey: "skin").flatMap(SkinChoice.init(setting:)) ?? .builtin(.black) }
        set { UserDefaults.standard.set(newValue.setting, forKey: "skin") }
    }

    static var poof: PoofMode {
        get { UserDefaults.standard.string(forKey: "poof").flatMap(PoofMode.init(setting:)) ?? .quiet }
        set { UserDefaults.standard.set(newValue.setting, forKey: "poof") }
    }

    static var autoCheckUpdates: Bool {
        get { UserDefaults.standard.object(forKey: "autoCheckUpdates") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "autoCheckUpdates") }
    }

    static var lastUpdateCheck: Date? {
        get { UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "lastUpdateCheck") }
    }

    static var encounters: Bool {
        get { UserDefaults.standard.object(forKey: "encounters") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "encounters") }
    }

    // Every guest but the crab, by id; the built-in ones start on. Kept here, never in the encounter file.
    static func encounterEnabled(_ id: String) -> Bool {
        UserDefaults.standard.dictionary(forKey: "encounterEnabled")?[id] as? Bool ?? ["cardboard", "paper-ball"].contains(id)
    }

    static func setEncounterEnabled(_ id: String, _ enabled: Bool?) {
        var all = UserDefaults.standard.dictionary(forKey: "encounterEnabled") ?? [:]
        all[id] = enabled
        UserDefaults.standard.set(all, forKey: "encounterEnabled")
    }

    // Music prototype: off unless switched on from the menu, so nothing listens by default.
    static var musicTest: Bool {
        get { UserDefaults.standard.bool(forKey: "musicTest") }
        set { UserDefaults.standard.set(newValue, forKey: "musicTest") }
    }

    static var ambience: Ambience {
        get { UserDefaults.standard.string(forKey: "ambience").flatMap(Ambience.init(rawValue:)) ?? .none }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "ambience") }
    }

    // All the time, or only while the cat sleeps.
    static var snowsAlways: Bool {
        get { UserDefaults.standard.string(forKey: "ambienceWhen") == "always" }
        set { UserDefaults.standard.set(newValue ? "always" : "asleep", forKey: "ambienceWhen") }
    }

    // The perch the cat brings along: when it shows, which one, and where it hangs.
    static var shelfMode: ShelfMode {
        get { UserDefaults.standard.string(forKey: "perchShows").flatMap(ShelfMode.init) ?? .off }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "perchShows") }
    }

    static var shelf: ShelfChoice {
        get { UserDefaults.standard.string(forKey: "perch").flatMap(ShelfChoice.init(setting:)) ?? .first }
        set { UserDefaults.standard.set(newValue.setting, forKey: "perch") }
    }

    static var shelfSpot: CGPoint {
        get {
            guard let spot = UserDefaults.standard.array(forKey: "perchSpot") as? [Double], spot.count == 2,
                  spot.allSatisfy(\.isFinite) else { return Shelf.home }
            return CGPoint(x: spot[0], y: spot[1])
        }
        set { UserDefaults.standard.set([Double(newValue.x), Double(newValue.y)], forKey: "perchSpot") }
    }

    // 50%–150% of the usual cat, from the Settings window's slider.
    static var catSize: CGFloat {
        get { CatSize.stored(UserDefaults.standard.object(forKey: "catSize") as? Double) }
        set { UserDefaults.standard.set(Double(newValue), forKey: "catSize") }
    }

    // Follows the system until a language is picked from the menu.
    static var language: Language {
        get { UserDefaults.standard.string(forKey: "language").flatMap(Language.init(setting:)) ?? Language.system() }
        set { UserDefaults.standard.set(newValue.setting, forKey: "language") }
    }
}
