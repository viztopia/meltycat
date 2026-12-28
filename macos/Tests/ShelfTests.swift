import CoreGraphics
import Foundation

private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
private let work = CGRect(x: 0, y: 25, width: 1440, height: 805)

private func perchFile(_ change: (inout [String: Any]) -> Void = { _ in }) -> Data {
    var root: [String: Any] = ["format": "meltycat-perch", "formatVersion": 1, "name": "Plank", "author": "me",
                               "shapes": [["color": "#AABBCC", "path": "M -54 72 L 152 72 L 152 106 L -54 106 Z"]]]
    change(&root)
    return try! JSONSerialization.data(withJSONObject: root)
}

private func refusal(_ change: (inout [String: Any]) -> Void) -> String? {
    do { _ = try ShelfSpec.parse(perchFile(change)) } catch { return "\(error)" }
    return nil
}

func shelfFileTests(_ perches: URL) {
    let plank = try! ShelfSpec.parse(perchFile())
    check(plank.name == "Plank" && plank.author == "me" && plank.shapes.count == 1, "a perch file loads")
    check(ShelfSpec.isPerch(perchFile()), "a perch file is known by its format")
    check(!ShelfSpec.isPerch(try! Data(contentsOf: BuiltinSkins.directory!.appendingPathComponent("black.meltycat"))),
          "a cat is not a perch")
    check(refusal { $0["format"] = "meltycat-skin" }?.contains("format") == true, "a cat file is refused")
    check(refusal { $0["formatVersion"] = 2 }?.contains("newer meltycat") == true, "a later version is refused")
    check(refusal { $0["name"] = "  " }?.contains("name") == true, "a perch needs a name")
    check(refusal { $0["shapes"] = [Any]() }?.contains("shapes") == true, "a perch needs shapes")
    check(refusal { $0["shapes"] = [["color": "#AABBCC", "path": "M 0 0 A 1 1"]] }?.contains("shapes[0].path") == true,
          "a bad path names its shape")
    check(refusal { $0["shapes"] = Array(repeating: ["color": "#AABBCC", "path": "M 0 0 L 1 1 Z"], count: 201) } != nil,
          "too many shapes are refused")

    BuiltinShelves.directory = perches
    let files = try! FileManager.default.contentsOfDirectory(atPath: perches.path).filter { $0 != "GUIDE.md" && !$0.hasPrefix(".") }
    check(files.sorted() == BuiltinShelves.order.map { "\($0).meltyperch" }.sorted(), "a perch file is a .meltyperch")
    check(BuiltinShelves.order == ["maple", "honey", "dipped", "branch", "sisal", "bark"], "the perches in menu order")
    for id in BuiltinShelves.order {
        guard let spec = BuiltinShelves.spec(id) else { check(false, "\(id) loads"); continue }
        let pixels = shelfPixels(spec)
        let board = pixels(100, 90), above = pixels(50, 30)
        check(board.3 == 255, "\(id): the board is solid where the cat lies")
        check(above.3 == 0, "\(id): nothing hangs where the cat is")
        // The last two float: a perch need not hang on anything.
        let hangs = !["sisal", "bark"].contains(id), places = [CGPoint(x: -44, y: -24), CGPoint(x: -42, y: 20)]
        check([-44, 144].allSatisfy { (pixels($0, -24).3 == 255) == hangs }, "\(id): both cups are there, or neither")
        check(ShelfRenderer.hits(spec, CGPoint(x: 20, y: 90)) && places.allSatisfy { ShelfRenderer.hits(spec, $0) == hangs },
              "\(id): the hand can take the board, and a cup or a cord where there is one")
        check(!ShelfRenderer.hits(spec, CGPoint(x: 50, y: 30)) && !ShelfRenderer.hits(spec, CGPoint(x: 60, y: 130)),
              "\(id): the window behind keeps its clicks")
        check(spec.shapes.allSatisfy { $0.path.allSatisfy { $0.points.allSatisfy { ShelfSpec.area.contains($0) } } },
              "\(id): everything lies inside the drawn area")
    }
}

private func shelfPixels(_ spec: ShelfSpec) -> (Int, Int) -> (Int, Int, Int, Int) {
    let area = ShelfSpec.area, width = Int(area.width), height = Int(area.height)
    let g = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    g.translateBy(x: 0, y: CGFloat(height))
    g.scaleBy(x: 1, y: -1)
    g.translateBy(x: -area.minX, y: -area.minY)
    ShelfRenderer.draw(in: g, spec)
    let data = g.makeImage()!.dataProvider!.data! as Data
    return { x, y in
        let i = ((y - Int(area.minY)) * width + x - Int(area.minX)) * 4
        return (Int(data[i]), Int(data[i + 1]), Int(data[i + 2]), Int(data[i + 3]))
    }
}

func shelfPlaceTests() {
    let ordinary = CGRect(x: 100, y: 100, width: 900, height: 600)
    for window in [screen, work, ordinary, nil] {
        check(Shelf.room(for: window, screen: screen, work: work, shows: .always) == work, "a perch that is always there needs no window")
        check(Shelf.room(for: window, screen: screen, work: work, shows: .off) == nil, "one that is off never comes")
    }
    check(ShelfMode(rawValue: "always") == .always && ShelfMode(rawValue: "x") == nil, "when it shows survives as text")
    check(Shelf.room(for: nil, screen: screen, work: work) == nil, "no window, no perch")
    check(Shelf.room(for: screen, screen: screen, work: work) == screen, "a full screen window has a perch")
    check(Shelf.room(for: work, screen: screen, work: work) == work, "so does one zoomed to the work area")
    let notched = CGRect(x: 0, y: 32, width: 1440, height: 868)
    check([screen, work, notched].allSatisfy { findPlacement(frame: $0, screen: screen, work: work) == nil }, "none of these has a ledge")
    check(Shelf.room(for: notched, screen: screen, work: work) == notched, "and one under the camera housing")
    check(Shelf.room(for: CGRect(x: 0, y: 72, width: 1440, height: 828), screen: screen, work: work) == nil,
          "a window low enough for a cat on it keeps its cat")
    check(Shelf.room(for: CGRect(x: 100, y: 100, width: 900, height: 600), screen: screen, work: work) == nil,
          "an ordinary window has not: the cat sits on it")
    check(Shelf.room(for: CGRect(x: 0, y: 25, width: 720, height: 805), screen: screen, work: work) == nil, "nor half a screen")

    // Stretched by hand until it looks full: every edge within a few points of the work area's.
    let wide = CGRect(x: 0, y: 0, width: 1920, height: 1080), free = CGRect(x: 0, y: 25, width: 1920, height: 985)
    check(Shelf.room(for: CGRect(x: -16, y: 29, width: 1920, height: 981), screen: wide, work: free) == CGRect(x: 0, y: 29, width: 1904, height: 981),
          "a window that all but fills the screen has a perch, inside the part of it that shows")
    let gap = Shelf.nearly, almost = free.insetBy(dx: gap, dy: gap)
    check(Shelf.room(for: almost, screen: wide, work: free) == almost, "so has one with the same gap all round")
    for edge in [CGRectEdge.minXEdge, .maxXEdge, .minYEdge, .maxYEdge] {
        let less = almost.divided(atDistance: 2, from: edge).remainder
        check(Shelf.room(for: less, screen: wide, work: free) == nil, "one edge too far in and it has none")
    }
    for size in CatSize.ticks {
        check(findPlacement(frame: almost, screen: wide, work: free, size: size) == nil, "never where the cat has a ledge, at size \(size)")
    }

    for size in [0.5, 1, 1.5] as [CGFloat] {
        for spot in [Shelf.home, CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 1), CGPoint(x: 4, y: -3)] {
            guard let ledge = Shelf.ledge(in: screen, spot: spot, size: size) else { check(false, "it fits"); continue }
            let all = CGRect(x: ledge.maxX - (CGFloat(CatGeometry.cornerX) - ShelfSpec.area.minX) * size,
                             y: ledge.minY - (CGFloat(CatGeometry.cornerY) - ShelfSpec.area.minY) * size,
                             width: ShelfSpec.area.width * size, height: ShelfSpec.area.height * size)
            check(screen.insetBy(dx: -1, dy: -1).contains(all), "cups and board stay on the screen at \(spot), size \(size)")
            let placement = findPlacement(frame: ledge, screen: screen, work: screen, size: size)
            check(placement?.scale == size && placement?.tailDirection == 1 && placement?.topPadding == 24 * size,
                  "the cat fits on it with its tail out at \(spot), size \(size)")
            check(near(placement.map { $0.origin.x + 152 * size } ?? 0, ledge.maxX, 0.01), "its haunch on the board's end")
            check(near(ledge.width, 206 * size, 0.01) && near(ledge.height, 34 * size, 0.01), "the board is its own ledge")
            let back = Shelf.spot(corner: CGPoint(x: ledge.maxX, y: ledge.minY), in: screen, size: size)
            check(near(back.x, min(max(spot.x, 0), 1), 0.001) && near(back.y, min(max(spot.y, 0), 1), 0.001),
                  "a spot survives the trip there and back")
        }
    }
    let home = Shelf.ledge(in: screen, spot: Shelf.home, size: 1)!
    check(home.minY > 450 && home.minY < 650 && home.maxX > 1300, "at first it hangs right of the middle, a little low")
    check(Shelf.ledge(in: CGRect(x: 0, y: 0, width: 200, height: 150), spot: Shelf.home, size: 1) == nil, "no room, no perch")
    let second = CGRect(x: 1440, y: -200, width: 2560, height: 1440)
    check(second.contains(Shelf.ledge(in: second, spot: Shelf.home, size: 1)!), "on a second screen it hangs on that one")
}

func shelfLibraryTests() {
    let en = Language(setting: "en")!.shelfText
    for language in Language.all {
        let text = language.shelfText
        let all = text.names + [text.title, text.off, text.inFullScreen, text.always, text.change, text.reset, text.cats, text.guideCopied]
        check(text.names.count == BuiltinShelves.order.count && !all.contains("") && Set(text.names).count == text.names.count,
              "\(language.setting) names every perch")
        check(text.dropHint.contains("⌘V") && text.change.hasSuffix("…"), "\(language.setting) says how to bring one in")
        check(language.setting == "en" || (text.title != en.title && text.change != en.change && text.reset != en.reset
              && text.dropHint != en.dropHint && text.guideCopied != en.guideCopied), "\(language.setting) has its own perch strings")
    }
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("meltycat-perches-\(UUID().uuidString)")
    CustomShelves.directory = folder
    defer { try? FileManager.default.removeItem(at: folder) }
    check(CustomShelves.all().isEmpty, "no imported perches at first")
    let saved = try! CustomShelves.save(perchFile())
    check(CustomShelves.all().map(\.spec.name) == ["Plank"], "an imported perch is kept")
    check((try? CustomShelves.save(perchFile { $0["name"] = "" })) == nil && CustomShelves.all().count == 1,
          "a broken file is not")
    check(ShelfChoice(setting: "sisal") == .builtin("sisal") && ShelfChoice(setting: "custom:a")?.setting == "custom:a",
          "a choice survives as text")
    check(ShelfChoice(setting: "gone") == nil, "an unknown one does not")
    check(ShelfChoice.custom(saved.id).spec?.name == "Plank", "the chosen one is found")
    CustomShelves.delete(saved.id)
    check(ShelfChoice.custom(saved.id).spec == nil && CustomShelves.all().isEmpty, "and gone once deleted")
}
