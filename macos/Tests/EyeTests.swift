import CoreGraphics
import Foundation

func eyeTests() {
    func skin(_ layers: String) -> SkinSpec? {
        let json = ##"{"formatVersion": 1, "name": "T", "body": "shorthair", "palette": {"coat": "#F0F0F0", "iris": "#2060E0"}, "eyeLayers": ["##
            + layers + "]}"
        return try? SkinSpec.parse(Data(json.utf8))
    }
    func red(_ pixels: [UInt8], _ xs: ClosedRange<Int>, _ ys: ClosedRange<Int>) -> Int {
        var count = 0
        for y in ys {
            for x in xs {
                let i = (y * CatGeometry.width + x) * 4
                if pixels[i] > 200 && pixels[i + 1] < 80 && pixels[i + 2] < 80 { count += 1 }
            }
        }
        return count
    }
    let bare = skin("")!
    check(bare.eyeLayers.isEmpty, "eyeLayers: a skin without eye layers has none")

    let square = ##"{"color": "#FF0000", "path": "M -3 -3 L 3 -3 L 3 3 L -3 3 Z"}"##
    let plain = skin(square)
    check(plain?.eyeLayers.count == 1, "eyeLayers: a layer is read")
    check(plain?.eyeLayers.first?.followPupil == false, "eyeLayers: a layer stays on the eye unless it follows the pupil")
    check(plain?.eyeLayers.first?.closed == false, "eyeLayers: a layer is for the open eye unless it says closed")
    check(skin(##"{"color": "#FFFFFF", "followPupil": true, "path": "M -1 -1 L 1 -1 L 1 1 Z"}"##)?.eyeLayers.first?.followPupil == true,
          "eyeLayers: a layer can follow the pupil")
    check(skin(##"{"color": "#102060", "closed": true, "path": "M -9 -1 L 9 -1 L 9 1 Z"}"##)?.eyeLayers.first?.closed == true,
          "eyeLayers: a layer can be for the closed eye")
    check(skin(##"{"color": "#FFFFFF", "path": "M 0 0 L 1 0 L 1 1 Z", "braced": "M 0 0 L 1 0 Z"}"##) == nil,
          "eyeLayers: a braced shape must use the same commands")
    check(skin(##"{"path": "M 0 0 L 1 0 L 1 1 Z"}"##) == nil, "eyeLayers: a layer needs a colour")
    let styled = skin(##"{"color": "#FFFFFF", "fadeTo": "#000080", "stroke": "#102040", "strokeWidth": 0.6, "path": "M 0 0 L 1 0 L 1 1 Z"}"##)
    check(styled?.eyeLayers.first?.mark.fadeTo != nil && styled?.eyeLayers.first?.mark.stroke != nil
          && styled?.eyeLayers.first?.mark.strokeWidth == 0.6, "eyeLayers: a layer can fade and have an outline")
    let many = Array(repeating: ##"{"color": "#FFFFFF", "path": "M 0 0 L 1 0 L 1 1 Z"}"##, count: 33).joined(separator: ",")
    check(skin(many) == nil, "eyeLayers: at most 32 layers")

    // Open layers are the whole eye: the built-in iris, pupil and shine give way to them.
    let speck = skin(##"{"color": "#FF0000", "path": "M 6 6 L 7 6 L 7 7 L 6 7 Z"}"##)!
    let speckEyes = render(.awake, spec: speck), bareEyes = render(.awake, spec: bare)
    expectPixel(speckEyes, 70, 52, (240, 240, 240, 255), "eyeLayers: no built-in pupil under the layers")
    expectPixel(speckEyes, 42, 52, (240, 240, 240, 255), "eyeLayers: no built-in pupil in the left eye either")
    check(bareEyes[(52 * CatGeometry.width + 70) * 4] < 200, "eyeLayers: without layers the built-in pupil is drawn")

    // The left eye is a mirror copy: a shape on the right eye's outer side is on the left eye's outer side too.
    let outer = skin(##"{"color": "#FF0000", "path": "M 3 -2 L 8 -2 L 8 2 L 3 2 Z"}"##)!
    let mirrored = render(.awake, spec: outer)
    check(red(mirrored, 73...78, 49...55) > 10 && red(mirrored, 34...39, 49...55) > 10, "eyeLayers: drawn on both eyes' outer sides")
    check(red(mirrored, 62...67, 49...55) == 0 && red(mirrored, 45...50, 49...55) == 0, "eyeLayers: nothing on the inner sides")

    // A pupil layer moves with the gaze; an eye layer stays put in the eye.
    let follow = skin(##"{"color": "#FF0000", "followPupil": true, "path": "M -3 -3 L 3 -3 L 3 3 L -3 3 Z"}"##)!
    check(render(.awake, spec: plain!) == render(.awake, spec: follow), "eyeLayers: looking straight ahead the pupil is centred")
    let looking = Pose(cursor: CGPoint(x: CatRenderer.faceCenter.x + 80, y: CatRenderer.faceCenter.y + 20))
    check(render(looking, spec: plain!) != render(looking, spec: follow), "eyeLayers: a pupil layer moves as the cat looks around")

    // The braced shape is the hunting eye: a pupil opening into a snowflake.
    let bloom = skin(##"{"color": "#FF0000", "path": "M -1 -1 L 1 -1 L 1 1 L -1 1 Z", "braced": "M -4 -4 L 4 -4 L 4 4 L -4 4 Z"}"##)!
    let bud = skin(##"{"color": "#FF0000", "path": "M -1 -1 L 1 -1 L 1 1 L -1 1 Z"}"##)!
    var hunting = Pose.awake
    hunting.hunt = 1
    check(render(.awake, spec: bloom) == render(.awake, spec: bud), "eyeLayers: the braced shape waits for the hunt")
    check(render(hunting, spec: bloom) != render(hunting, spec: bud), "eyeLayers: a hunting eye takes the braced shape")

    // Closed layers replace the lid line of a shut eye; a skin with only closed layers keeps the built-in open eye.
    let lash = skin(##"{"color": "#102060", "closed": true, "path": "M -9 -1 L 9 -1 L 9 1.5 L -9 1.5 Z"}"##)!
    var asleep = Pose.awake
    asleep.alert = 0; asleep.eyeOpen = 0; asleep.tailMotion = 0
    check(render(.awake, spec: lash) == bareEyes, "eyeLayers: closed layers leave the open eye alone")
    check(render(asleep, spec: lash) != render(asleep, spec: bare), "eyeLayers: closed layers draw the shut eye")
    check(render(asleep, spec: speck) == render(asleep, spec: bare), "eyeLayers: open layers leave the shut eye's lid line alone")
    var petting = Pose.awake
    petting.squint = 1; petting.eyeOpen = 0.07
    var flat = petting
    flat.squint = 0
    check(render(petting, spec: lash) != render(flat, spec: lash), "eyeLayers: a closed layer bends with the happy squint")

    // An `over` layer sits on the cat's own eye instead of replacing it: lashes or a sparkle on any eye colour.
    func differing(_ a: [UInt8], _ b: [UInt8]) -> Int { stride(from: 0, to: a.count, by: 4).filter { a[$0..<$0 + 4] != b[$0..<$0 + 4] }.count }
    let overLash = skin(##"{"color": "#FF0000", "over": true, "path": "M 6 -9 L 11 -9 L 11 -7 L 6 -7 Z"}"##)!
    let replaceLash = skin(##"{"color": "#FF0000", "path": "M 6 -9 L 11 -9 L 11 -7 L 6 -7 Z"}"##)!
    check(overLash.eyeLayers.first?.over == true && plain?.eyeLayers.first?.over == false, "eyeLayers: a layer replaces the eye unless it says over")
    let overEyes = render(.awake, spec: overLash)
    check(overEyes != bareEyes, "eyeLayers: an over layer is drawn")
    check(overEyes[(52 * CatGeometry.width + 70) * 4] == bareEyes[(52 * CatGeometry.width + 70) * 4],
          "eyeLayers: under an over layer the cat's own pupil stays")
    check(differing(overEyes, bareEyes) < differing(render(.awake, spec: replaceLash), bareEyes),
          "eyeLayers: an over layer changes only its own pixels")
    let mixed = skin(##"{"color": "#FF0000", "path": "M 6 6 L 7 6 L 7 7 L 6 7 Z"}, {"color": "#00FF00", "over": true, "path": "M 6 -9 L 11 -9 L 11 -7 Z"}"##)!
    expectPixel(render(.awake, spec: mixed), 70, 52, (240, 240, 240, 255), "eyeLayers: one replacing layer still replaces the eye")
    let overShut = skin(##"{"color": "#FF0000", "closed": true, "over": true, "path": "M 7 1 L 10 3 L 8 3.4 Z"}"##)!
    let replaceShut = skin(##"{"color": "#FF0000", "closed": true, "path": "M 7 1 L 10 3 L 8 3.4 Z"}"##)!
    let shut = render(asleep, spec: bare), overShutEyes = render(asleep, spec: overShut)
    check(overShutEyes != shut && differing(overShutEyes, shut) < differing(render(asleep, spec: replaceShut), shut),
          "eyeLayers: an over closed layer adds to the shut lid's line instead of replacing it")
    check(render(.awake, spec: overShut) == bareEyes, "eyeLayers: an over closed layer leaves the open eye alone")
}
