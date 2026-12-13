import CoreGraphics
import Foundation

// The shared test skins for fades, outlines and eye layers in tests/skins are read and drawn the same way on every
// platform.
func sharedStyleTests() {
    let folder = BuiltinSkins.directory!.deletingLastPathComponent().appendingPathComponent("tests/skins")
    func load(_ name: String) -> (spec: SkinSpec, raw: [String: Any])? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("\(name).meltycat")),
              let raw = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let spec = try? SkinSpec.parse(data) else {
            check(false, "tests/skins/\(name).meltycat parses")
            return nil
        }
        return (spec, raw)
    }
    func hex(_ value: Any?) -> Argb? {
        guard let text = value as? String, text.hasPrefix("#"), let v = UInt32(text.dropFirst(), radix: 16) else { return nil }
        let rgba = text.count == 7 ? v << 8 | 0xFF : v
        return Argb(CGFloat(rgba & 0xFF), CGFloat(rgba >> 24 & 0xFF), CGFloat(rgba >> 16 & 0xFF), CGFloat(rgba >> 8 & 0xFF))
    }
    func styled(_ name: String, _ what: String, _ shapes: Any?, _ read: [Mark]) {
        let shapes = shapes as? [[String: Any]] ?? []
        check(!shapes.isEmpty && shapes.count == read.count, "\(name): every one of its \(what) is read")
        for (i, (shape, mark)) in zip(shapes, read).enumerated() {
            let at = "\(name) \(what)[\(i)]"
            check(mark.fadeTo == hex(shape["fadeTo"]), "\(at): fadeTo")
            check(mark.stroke == hex(shape["stroke"]), "\(at): stroke")
            check(mark.strokeWidth == CGFloat(min(max(shape["strokeWidth"] as? Double ?? 1, 0.1), 6)), "\(at): strokeWidth, 0.1 to 6")
            check((mark.asleep != nil) == (shape["asleep"] != nil) && (mark.braced != nil) == (shape["braced"] != nil), "\(at): morphs")
        }
    }
    func plain(_ spec: SkinSpec) -> SkinSpec {
        var flat = spec
        for i in flat.marks.indices { flat.marks[i].fadeTo = nil; flat.marks[i].stroke = nil }
        for i in flat.accessories.indices { flat.accessories[i].mark.fadeTo = nil; flat.accessories[i].mark.stroke = nil }
        return flat
    }
    // Pixels within a few levels of a colour.
    func near(_ pixels: [UInt8], _ color: (Int, Int, Int)) -> Int {
        var count = 0
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] > 250 {
            let r = abs(Int(pixels[i]) - color.0), g = abs(Int(pixels[i + 1]) - color.1), b = abs(Int(pixels[i + 2]) - color.2)
            if r + g + b < 12 { count += 1 }
        }
        return count
    }
    var asleep = Pose.awake
    asleep.alert = 0; asleep.eyeOpen = 0; asleep.tailMotion = 0

    if let (spec, raw) = load("fades-outlines") {
        styled("fades-outlines", "marks", raw["marks"], spec.marks)
        styled("fades-outlines", "accessories", raw["accessories"], spec.accessories.map(\.mark))
        check(render(.awake, spec: spec) != render(.awake, spec: plain(spec)), "fades-outlines: its fades and outlines are drawn")
    }
    for name in ["drawn-eyes", "over-eyes"] {
        guard let (spec, raw) = load(name) else { continue }
        let layers = raw["eyeLayers"] as? [[String: Any]] ?? []
        styled(name, "eyeLayers", layers, spec.eyeLayers.map(\.mark))
        for (i, (layer, read)) in zip(layers, spec.eyeLayers).enumerated() {
            check(read.followPupil == (layer["followPupil"] as? Bool ?? false) && read.closed == (layer["closed"] as? Bool ?? false)
                  && read.over == (layer["over"] as? Bool ?? false), "\(name) eyeLayers[\(i)]: followPupil, closed, over")
        }
        var bare = spec
        bare.eyeLayers = []
        check(render(.awake, spec: spec) != render(.awake, spec: bare), "\(name): its open eye layers are drawn")
        check(render(asleep, spec: spec) != render(asleep, spec: bare), "\(name): its closed eye layers are drawn")
    }
    if let (spec, _) = load("drawn-eyes") {
        var bare = spec
        bare.eyeLayers = []
        let iris = (0xCF, 0xF5, 0x4F)
        check(near(render(.awake, spec: bare), iris) > 50 && near(render(.awake, spec: spec), iris) == 0,
              "drawn-eyes: a full pair takes the place of the cat's own eye")
        var still = spec
        for i in still.eyeLayers.indices { still.eyeLayers[i].mark.asleep = nil }
        check(render(asleep, spec: spec) != render(asleep, spec: still), "drawn-eyes: a closed layer morphs while asleep")
    }
    if let (spec, _) = load("over-eyes") {
        var bare = spec, replacing = spec
        bare.eyeLayers = []
        for i in replacing.eyeLayers.indices { replacing.eyeLayers[i].over = false }
        let iris = (0xBC, 0xD9, 0x72), lid = (0x74, 0x4F, 0x2A)
        let own = near(render(.awake, spec: bare), iris)
        check(own > 50 && near(render(.awake, spec: spec), iris) * 10 > own * 7 && near(render(.awake, spec: replacing), iris) * 10 < own,
              "over-eyes: over layers keep the cat's own eye under them")
        let line = near(render(asleep, spec: bare), lid)
        check(line > 10 && near(render(asleep, spec: spec), lid) * 10 > line * 7 && near(render(asleep, spec: replacing), lid) * 10 < line,
              "over-eyes: an over closed layer keeps the shut lid's own line")
    }
}
