import CoreGraphics
import Foundation

// A dozing cat's tail and Zs drift a fraction of a pixel per frame; a frame is drawn once they have moved a pixel.
func ambientRedrawTests() {
    let spec = BuiltinSkins.spec(.liHua)
    var dozing = Driver(seed: 61)
    var base = dozing.still(12).last!
    base.tailWave = 0.5

    check(!ambientRedrawNeeded(from: base, to: base, spec: spec, pixelScale: 2), "ambient: nothing moved, nothing drawn")
    var drifted = base
    drifted.tailWavePhase = base.tailWavePhase + 0.002
    check(!ambientRedrawNeeded(from: base, to: drifted, spec: spec, pixelScale: 2), "ambient: a sub-pixel drift waits")
    drifted.tailWavePhase = base.tailWavePhase + 0.6
    check(ambientRedrawNeeded(from: base, to: drifted, spec: spec, pixelScale: 2), "ambient: a pixel's sway is drawn")
    var dream = base
    dream.dreamCount = base.dreamCount + 1
    check(ambientRedrawNeeded(from: base, to: dream, spec: spec, pixelScale: 2), "ambient: a new Z is drawn at once")
    var blink = base
    blink.eyeOpen = base.eyeOpen + 0.01
    check(ambientRedrawNeeded(from: base, to: blink, spec: spec, pixelScale: 2), "ambient: anything else is drawn at once")

    // The first light sleep, frame by frame as the app's 60-Hz link sees it.
    for skin in [Skin.liHua, .ragdoll] {
        let spec = BuiltinSkins.spec(skin)
        var d = Driver(seed: 67)
        let poses = d.still(34).dropFirst(8 * 60)
        var shown = poses.first!
        var drawn = 0, worst: CGFloat = 0
        for pose in poses.dropFirst() where ambientRedrawNeeded(from: shown, to: pose, spec: spec, pixelScale: 2) {
            worst = max(worst, CatRenderer.ambientMovement(from: shown, to: pose, spec: spec) * 2)
            shown = pose
            drawn += 1
        }
        check(drawn * 2 < poses.count, "ambient: \(skin) dozing draws under half its frames (\(drawn) of \(poses.count))")
        check(worst < 2.4, "ambient: \(skin) never jumps more than a step (\(worst) px)")
    }

    // Deep asleep: nothing is drawn but the Zs, and those drift smoothly however few pixels a screen has.
    for scale in [0.5, 1, 2] as [CGFloat] {
        var d = Driver(seed: 71)
        while !d.animation.deepAsleep { _ = d.still(1) }
        _ = d.still(6)
        var shown = d.still(1).last!
        var since = 0, longest = 0, drawn = 0, dreaming = 0, quiet = 0
        for pose in d.still(60) {
            let draw = ambientRedrawNeeded(from: shown, to: pose, spec: spec, pixelScale: scale)
            if pose.dreamCount > 0 {
                dreaming += 1
                since = draw ? 0 : since + 1
                longest = max(longest, since)
                drawn += draw ? 1 : 0
            } else {
                quiet += draw && shown.dreamCount == 0 && shown.earTwitch == 0 && pose.earTwitch == 0 ? 1 : 0
                since = 0
            }
            if draw { shown = pose }
        }
        check(dreaming > 600 && longest <= 1, "ambient: a Z moves 30 times a second at \(scale)x, longest wait \(longest + 1) frames")
        check(drawn <= dreaming / 2 + 40, "ambient: and no more often (\(drawn) of \(dreaming))")
        check(quiet == 0, "ambient: between the Zs a deep sleeper costs nothing (\(quiet))")
    }
}
