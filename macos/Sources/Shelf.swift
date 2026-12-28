import CoreGraphics
import Foundation

// The perch the cat brings along when a window fills the screen and leaves it no ledge, or all the time: a board, as a
// rule on two cords. The code says shelf, since a Perch here is wherever the cat sits. A file is a picture in the cat's
// own units, back to front; the board's top edge is always the cat's ledge.
struct ShelfSpec {
    struct Shape {
        var color: Argb
        var path: [PathCommand]
        var stroke: Argb?
        var strokeWidth: CGFloat
    }

    static let maxShapes = 200
    // The board: its top edge is the ledge, its right end the corner the cat lies over.
    static let board = CGRect(x: -54, y: CatGeometry.cornerY, width: 206, height: 34)
    // Nothing is drawn outside this.
    static let area = CGRect(x: -64, y: -44, width: 226, height: 176)

    var name: String
    var author: String
    var shapes: [Shape]

    static func isPerch(_ data: Data) -> Bool {
        guard data.count <= SkinSpec.maxBytes else { return false }
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["format"] as? String == "meltycat-perch"
    }

    static func parse(_ data: Data) throws -> ShelfSpec {
        if data.count > SkinSpec.maxBytes { throw SkinError("file is larger than \(SkinSpec.maxBytes / 1024) KB") }
        guard let json = try? JSONSerialization.jsonObject(with: data) else { throw SkinError("not valid JSON") }
        guard let root = json as? [String: Any] else { throw SkinError("the top level must be a JSON object") }
        let fields = Fields(root, at: "")
        guard try fields.string("format") == "meltycat-perch" else { throw SkinError("format: expected \"meltycat-perch\"") }
        guard let version = try fields.number("formatVersion") else { throw SkinError("formatVersion: required") }
        if version > 1 { throw SkinError("formatVersion \(Int(version)) needs a newer meltycat") }
        if version != 1 { throw SkinError("formatVersion: expected 1") }
        let name = (try fields.string("name") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { throw SkinError("name: required") }
        let author = (try fields.string("author") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let list = try fields.array("shapes") ?? []
        if list.isEmpty { throw SkinError("shapes: required") }
        if list.count > maxShapes { throw SkinError("shapes: at most \(maxShapes)") }
        let shapes = try list.enumerated().map { index, item in
            guard let object = item as? [String: Any] else { throw SkinError("shapes[\(index)]: must be an object") }
            let fields = Fields(object, at: "shapes[\(index)].")
            guard let color = try fields.color("color") else { throw SkinError("shapes[\(index)].color: required") }
            guard let path = try fields.string("path") else { throw SkinError("shapes[\(index)].path: required") }
            return Shape(color: color, path: try SkinSpec.parsePath(path, at: "shapes[\(index)].path"),
                         stroke: try fields.color("stroke"),
                         strokeWidth: (try fields.number("strokeWidth")).map { min(max($0, 0.1), 6) } ?? 1)
        }
        return ShelfSpec(name: String(name.prefix(40)), author: String(author.prefix(40)), shapes: shapes)
    }
}

enum ShelfRenderer {
    // Anywhere on the perch, with a little to spare round it, since a cord is only a point or two wide.
    static func hits(_ spec: ShelfSpec, _ p: CGPoint) -> Bool {
        guard ShelfSpec.area.contains(p) else { return false }
        if ShelfSpec.board.insetBy(dx: -2, dy: -2).contains(p) { return true }
        let spare = [CGPoint(x: 0, y: 0), CGPoint(x: -4, y: 0), CGPoint(x: 4, y: 0), CGPoint(x: 0, y: -4), CGPoint(x: 0, y: 4)]
        return spec.shapes.contains { shape in
            let path = path(shape)
            return spare.contains { path.contains(CGPoint(x: p.x + $0.x, y: p.y + $0.y), using: .evenOdd) }
        }
    }

    private static func path(_ shape: ShelfSpec.Shape) -> CGPath {
        let path = CGMutablePath()
        for command in shape.path {
            switch command {
            case .move(let p): path.move(to: p)
            case .line(let p): path.addLine(to: p)
            case .quad(let c, let p): path.addQuadCurve(to: p, control: c)
            case .cubic(let a, let b, let p): path.addCurve(to: p, control1: a, control2: b)
            case .close: path.closeSubpath()
            }
        }
        return path
    }

    static func draw(in g: CGContext, _ spec: ShelfSpec) {
        g.saveGState()
        g.clip(to: ShelfSpec.area)
        g.setLineJoin(.round)
        g.setLineCap(.round)
        for shape in spec.shapes {
            let path = path(shape)
            g.addPath(path)
            g.setFillColor(shape.color.cg)
            g.fillPath(using: .evenOdd)
            guard let stroke = shape.stroke else { continue }
            g.addPath(path)
            g.setStrokeColor(stroke.cg)
            g.setLineWidth(shape.strokeWidth)
            g.strokePath()
        }
        g.restoreGState()
    }
}

enum ShelfMode: String, CaseIterable {
    case off, fullScreen, always
}

// Where the perch hangs, as a fraction of the way it can go, so it finds a like place on a screen of another size.
enum Shelf {
    static let home = CGPoint(x: 0.99, y: 0.61)

    // On a Mac with a camera housing a full screen window starts below it.
    static let housing: CGFloat = 40

    // How far every edge of a window stretched by hand may stop short and still look full. Less than the room even the
    // smallest cat needs above a window, so such a window never has a ledge.
    static let nearly: CGFloat = 32

    // The space inside a window that fills its screen or, all but, the work area; nil for any other, ledge or none. A
    // perch that is always there hangs in the work area whatever is on the screen.
    static func room(for frame: CGRect?, screen: CGRect, work: CGRect, shows: ShelfMode = .fullScreen) -> CGRect? {
        if shows == .always { return work }
        guard shows == .fullScreen, let frame else { return nil }
        var below = screen
        below.origin.y += housing
        below.size.height -= housing
        return covers(frame, below) || covers(frame, work.insetBy(dx: nearly, dy: nearly)) ? frame.intersection(screen) : nil
    }

    private static func corners(in room: CGRect, size: CGFloat) -> CGRect? {
        let area = ShelfSpec.area, corner = CGPoint(x: CatGeometry.cornerX, y: CatGeometry.cornerY)
        let left = room.minX + (corner.x - area.minX) * size, right = room.maxX - (CGFloat(CatGeometry.width) - corner.x) * size
        let top = room.minY + (corner.y - area.minY) * size, bottom = room.maxY - (CGFloat(CatGeometry.height) - corner.y) * size
        return left <= right && top <= bottom ? CGRect(x: left, y: top, width: right - left, height: bottom - top) : nil
    }

    private static func clamp01(_ v: CGFloat) -> CGFloat { min(max(v, 0), 1) }

    // The board as a ledge for the cat, in whole points so it stays sharp.
    static func ledge(in room: CGRect, spot: CGPoint, size: CGFloat) -> CGRect? {
        guard let corners = corners(in: room, size: size) else { return nil }
        let board = ShelfSpec.board
        return CGRect(x: corners.minX + clamp01(spot.x) * corners.width - board.width * size,
                      y: corners.minY + clamp01(spot.y) * corners.height,
                      width: board.width * size, height: board.height * size)
    }

    static func spot(corner: CGPoint, in room: CGRect, size: CGFloat) -> CGPoint {
        guard let corners = corners(in: room, size: size) else { return home }
        return CGPoint(x: clamp01((corner.x - corners.minX) / max(corners.width, 1)),
                       y: clamp01((corner.y - corners.minY) / max(corners.height, 1)))
    }
}

enum BuiltinShelves {
    static let order = ["maple", "honey", "dipped", "branch", "sisal", "bark"]
    // The app bundle's Resources/perches; tests point it at the repository's perches folder.
    static var directory = Bundle.main.resourceURL?.appendingPathComponent("perches")
    private static var cache: [String: ShelfSpec] = [:]

    static func spec(_ id: String) -> ShelfSpec? {
        if let cached = cache[id] { return cached }
        guard order.contains(id), let url = directory?.appendingPathComponent("\(id).meltyperch"),
              let data = try? Data(contentsOf: url), let spec = try? ShelfSpec.parse(data) else { return nil }
        cache[id] = spec
        return spec
    }
}

enum ShelfChoice: Equatable {
    case builtin(String)
    case custom(String)

    private static let customPrefix = "custom:"
    static let first = ShelfChoice.builtin(BuiltinShelves.order[0])

    init?(setting: String) {
        if setting.hasPrefix(Self.customPrefix) {
            self = .custom(String(setting.dropFirst(Self.customPrefix.count)))
        } else if BuiltinShelves.order.contains(setting) {
            self = .builtin(setting)
        } else {
            return nil
        }
    }

    var setting: String {
        switch self {
        case .builtin(let id): id
        case .custom(let id): Self.customPrefix + id
        }
    }

    var spec: ShelfSpec? {
        switch self {
        case .builtin(let id): BuiltinShelves.spec(id)
        case .custom(let id): CustomShelves.spec(id)
        }
    }
}

struct CustomShelf {
    var id: String
    var spec: ShelfSpec
}

// Imported perches live beside the imported skins, one file each with its original text.
enum CustomShelves {
    static var directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
        .appendingPathComponent("meltycat/perches", isDirectory: true)

    static func all() -> [CustomShelf] {
        guard let directory,
              let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        return files.filter { $0.pathExtension == "meltyperch" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { url in
                let id = url.deletingPathExtension().lastPathComponent
                return spec(id).map { CustomShelf(id: id, spec: $0) }
            }
    }

    static func spec(_ id: String) -> ShelfSpec? {
        guard let url = directory?.appendingPathComponent("\(id).meltyperch"), let data = try? Data(contentsOf: url) else { return nil }
        return try? ShelfSpec.parse(data)
    }

    static func save(_ data: Data) throws -> CustomShelf {
        let spec = try ShelfSpec.parse(data)
        guard let directory else { throw SkinError("no Application Support folder") }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = "perch-\(Int(Date().timeIntervalSince1970 * 1000))"
        try data.write(to: directory.appendingPathComponent("\(id).meltyperch"), options: .atomic)
        return CustomShelf(id: id, spec: spec)
    }

    static func delete(_ id: String) {
        guard let url = directory?.appendingPathComponent("\(id).meltyperch") else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
