import CoreGraphics
import Foundation
import ImageIO

BuiltinSkins.directory = URL(fileURLWithPath: CommandLine.arguments[1])
let goldenDirectory = URL(fileURLWithPath: CommandLine.arguments[2])

var failures = 0

func check(_ condition: Bool, _ message: String) {
    if !condition {
        failures += 1
        print("FAIL: \(message)")
    }
}

func render(_ pose: Pose, skin: Skin = .black) -> [UInt8] { render(pose, spec: BuiltinSkins.spec(skin)) }

func render(_ pose: Pose, spec: SkinSpec) -> [UInt8] {
    let width = CatGeometry.width, height = CatGeometry.height
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    CatRenderer.draw(in: context, pose: pose, spec: spec, headroom: CGFloat(CatGeometry.topPadding))
    let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
    return Array(UnsafeBufferPointer(start: bytes, count: width * height * 4))
}

func expectPixel(_ pixels: [UInt8], _ x: Int, _ y: Int, _ rgba: (Int, Int, Int, Int),
                 _ label: String) {
    let i = (y * CatGeometry.width + x) * 4
    let actual = (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]), Int(pixels[i + 3]))
    let close = abs(actual.0 - rgba.0) <= 3 && abs(actual.1 - rgba.1) <= 3 && abs(actual.2 - rgba.2) <= 3
        && abs(actual.3 - rgba.3) <= 3
    check(close, "\(label) at (\(x), \(y)): expected \(rgba), got \(actual)")
}

let coat = (25, 25, 29, 255)
let iris = (207, 245, 79, 255)
let clear = (0, 0, 0, 0)

let pixels = render(.awake)
expectPixel(pixels, 4, 4, clear, "empty corner")
expectPixel(pixels, 56, 36, coat, "forehead")
expectPixel(pixels, 42, 52, coat, "left pupil")
expectPixel(pixels, 75, 52, iris, "right iris")
expectPixel(pixels, 37, 52, iris, "left iris")
expectPixel(pixels, 150, 100, coat, "haunch")
expectPixel(pixels, 130, 100, clear, "gap under belly")
expectPixel(pixels, 161, 150, coat, "tail")
expectPixel(pixels, 70, 86, coat, "far paw")

// Uni's pale belly reaches the body's lower edge between the paws, leaving no strip of black fur under it.
do {
    let uni = render(.awake, skin: .uni)
    for x in [84, 88, 92] {
        for y in 77...78 {
            check(uni[(y * CatGeometry.width + x) * 4] > 150, "uni belly is pale at (\(x), \(y)) between the paws")
        }
    }
}


struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

func near(_ a: CGFloat, _ b: CGFloat, _ tolerance: CGFloat = 1e-4) -> Bool { abs(a - b) <= tolerance }

do {
    let animation = Animation(random: SplitMix64(state: 1))
    let start = CGPoint(x: 10, y: 20), target = CGPoint(x: 110, y: 60)
    let first = animation.sample(now: 0, cursor: start, tailDirection: 1, newPerch: true)
    check(first.cursor == start, "new perch snaps gaze to cursor, got \(first.cursor)")
    let follow = 1 - exp(-19 * 0.016)
    let second = animation.sample(now: 0.016, cursor: target, tailDirection: 1, newPerch: false)
    check(near(second.cursor.x, 10 + 100 * follow) && near(second.cursor.y, 20 + 40 * follow),
          "gaze eases toward cursor, got \(second.cursor)")
    let clamped = animation.sample(now: 5, cursor: start, tailDirection: 1, newPerch: false)
    let step = 1 - exp(-19 * 0.08)
    check(near(clamped.cursor.x, second.cursor.x + (start.x - second.cursor.x) * step),
          "frame gap is capped at 0.08 s, got \(clamped.cursor)")
}

struct Driver {
    let animation: Animation
    var time: Double = 0
    var lastInput: Double = 0
    var cursor = CatRenderer.faceCenter
    var first = true
    var huntTail = SkinSpec.HuntTail.sharp

    init(seed: UInt64) { animation = Animation(random: SplitMix64(state: seed)) }

    mutating func step(to next: CGPoint, overCat: Bool = false, input: Bool = false) -> Pose {
        time += 1.0 / 60
        if next != cursor || input { lastInput = time }
        cursor = next
        animation.observe(now: time, cursor: next, inputTime: lastInput, scale: 1, overCat: overCat)
        let pose = animation.sample(now: time, cursor: next, tailDirection: 1, newPerch: first, huntTail: huntTail)
        first = false
        return pose
    }

    mutating func run(_ seconds: Double, overCat: Bool = false, path: (Int) -> CGPoint) -> [Pose] {
        (0..<Int((seconds * 60).rounded())).map { step(to: path($0), overCat: overCat) }
    }

    mutating func still(_ seconds: Double) -> [Pose] { let c = cursor; return run(seconds) { _ in c } }
    // Small back-and-forth moves: enough travel to wake the cat, far too slow to hunt.
    mutating func jiggle(_ seconds: Double) -> [Pose] {
        run(seconds) { CGPoint(x: 56 + ($0 % 2 == 0 ? 0 : 3), y: 53) }
    }
    mutating func shake(_ seconds: Double) -> [Pose] {
        run(seconds) { CGPoint(x: 56 + ($0 % 2 == 0 ? -25 : 25), y: 53) }
    }
    mutating func stroke(_ seconds: Double) -> [Pose] {
        run(seconds, overCat: true) { i in
            let phase = i % 20
            return CGPoint(x: 50 + 3 * CGFloat(phase < 10 ? phase : 20 - phase), y: 40)
        }
    }
}

do {
    var d = Driver(seed: 7)
    check(d.still(2).last!.alert == 0, "starts asleep")
    var minEye: CGFloat = 1, maxCurl: CGFloat = 0, maxWave: CGFloat = 0
    var swings = Set<Int>()
    let poses = d.jiggle(0.5) + (0..<12).flatMap { _ in d.jiggle(5) }
    for pose in poses.dropFirst(60) {
        minEye = min(minEye, pose.eyeOpen)
        maxCurl = max(maxCurl, pose.curl)
        maxWave = max(maxWave, pose.tailWave)
        swings.insert(Int((pose.swing * 10).rounded()))
    }
    check(poses.dropFirst(60).allSatisfy { $0.alert == 1 }, "stays awake while the mouse moves")
    check(minEye < 0.18, "blinks within a minute, min eyeOpen \(minEye)")
    check(maxCurl > 0.9, "curls its tail within a minute, max curl \(maxCurl)")
    check(maxWave > 0.9, "waves its tail within a minute, max wave \(maxWave)")
    check(swings.count > 8, "tail swings, distinct swing values \(swings.count)")
}

do {
    var d = Driver(seed: 3)
    _ = d.still(1)
    check(d.jiggle(0.5).last!.alert == 1, "a burst of mouse travel wakes the cat")
    check(d.still(5.5).last!.alert == 1, "stays awake for 6 s after the last activity")
    check(d.still(1).last!.alert == 0, "falls asleep after 6 s idle")

    let light = d.still(25)
    check(abs(light[4 * 60].tailMotion - 1) < 1e-6, "tail keeps swinging for the first 5 s of sleep")
    check(abs(light.last!.tailMotion - 0.5) < 1e-6, "a light sleeper's tail slows to a lazy swing by 12.5 s")
    check(!d.animation.deepAsleep && light.allSatisfy { $0.dreamCount == 0 && $0.earTwitch == 0 },
          "light sleep: no Zs, ears still")
    check(light.allSatisfy { $0.eyeOpen == 0 && $0.alert == 0 }, "eyes stay shut while asleep")

    let deep = d.still(40)
    check(d.animation.deepAsleep, "sleeps deeply after 30 s of light sleep")
    check(deep.last!.tailMotion == 0, "a deep sleeper's tail rests")
    check(deep.contains { $0.dreamCount > 0 }, "Zs float up in deep sleep")
    check(deep.contains { $0.earTwitch != 0 }, "ears twitch now and then in deep sleep")
}

do {
    var d = Driver(seed: 17)
    _ = d.still(20)
    check(!d.animation.deepAsleep && d.jiggle(0.5).last!.alert == 1, "ordinary input wakes a light sleeper")

    _ = d.still(6.5 + 31)
    check(d.animation.deepAsleep, "deep asleep again")
    let stirred = d.jiggle(0.5) + d.still(0.6)
    check(stirred.allSatisfy { $0.alert == 0 } && d.animation.deepAsleep, "ordinary mouse travel doesn't wake a deep sleeper")
    check(stirred.contains { $0.earTwitch != 0 }, "but twitches an ear")
    _ = d.still(3)
    _ = d.step(to: d.cursor, input: true)
    _ = d.still(0.3)
    _ = d.step(to: d.cursor, input: true)
    check(d.still(0.5).last!.alert == 0, "nor do two key presses, as when switching windows")

    let petted = d.stroke(12)
    check(petted.allSatisfy { $0.alert == 0 } && petted.contains { $0.petSymbolCount > 0 },
          "petting a deep sleeper draws hearts without waking it")

    _ = d.still(2)
    let shaken = d.shake(0.5)
    check(shaken.last!.alert > 0.5 && shaken.last!.hunt > 0.5 && !d.animation.deepAsleep,
          "a shake wakes a deep sleeper straight into the hunt")
}

do {
    var d = Driver(seed: 19)
    var seconds = 0
    while !d.animation.deepAsleep && seconds < 60 {
        _ = d.still(1)
        seconds += 1
    }
    let deepFrom = seconds
    var lastSecond: [Pose] = []
    while d.animation.deepAsleep && seconds < 300 {
        lastSecond = d.still(1)
        seconds += 1
    }
    check((30...31).contains(deepFrom), "the first light sleep lasts 30 s, got \(deepFrom) s")
    check((120...181).contains(seconds - deepFrom), "deep sleep lasts 2 to 3 minutes, got \(seconds - deepFrom) s")
    let stir = lastSecond + d.still(3)
    check(stir.contains { $0.tailWave > 0.2 } && stir.filter { $0.earTwitch != 0 }.count > 10,
          "coming up from deep sleep the cat stirs: a tail ripple and a double ear flick")
    check(stir.suffix(30).allSatisfy { $0.dreamCount == 0 }, "back in light sleep the Zs stop")
    check(d.jiggle(0.5).last!.alert == 1, "and ordinary input wakes it again")
}

// The eyes and the head turn together.
do {
    var d = Driver(seed: 5)
    let from = d.jiggle(1).last!.cursor.x
    let turned = d.run(0.1) { _ in CGPoint(x: -160, y: 53) }
    let left = (turned.last!.cursor.x + 160) / (from + 160)
    check(abs(left - exp(-1.9)) < 0.01, "the cat turns at its usual pace, \(left) of the way left after 0.1 s")
}

// Waking.
do {
    func risen(from seed: UInt64) -> Driver {
        var d = Driver(seed: seed)
        while !d.animation.deepAsleep { _ = d.still(1) }
        while d.animation.deepAsleep { _ = d.still(1) }
        return d
    }
    func largestDrop(_ poses: [Pose]) -> CGFloat { zip(poses, poses.dropFirst()).map { $0.yawn - $1.yawn }.max()! }

    var d = risen(from: 19)
    let woken = d.jiggle(0.5) + d.still(5)
    check(woken.map(\.yawn).max()! > 0.99, "a cat that has slept deeply yawns when it wakes")
    check(woken.prefix(60).allSatisfy { $0.yawn == 0 }, "but not before it has its eyes open")
    check(woken.last!.yawn == 0 && woken.last!.eyeOpen > 0.9 && woken.last!.headNudge == HeadNudge(), "and is itself again afterwards")

    // In, up to the top where it strains, and out again, none of it hurried.
    let gape = woken.filter { $0.yawn > 0.02 }, top = woken.firstIndex { $0.yawn > 0.9 }!
    let shutting = woken[woken.lastIndex { $0.yawn > 0.9 }!...].prefix { $0.yawn > 0.02 }
    check((160...200).contains(gape.count), "the mouth is open for about three seconds, got \(gape.count) frames")
    check(top - woken.firstIndex { $0.yawn > 0.02 }! > 48, "it opens slowly")
    check(shutting.count > 30, "and shuts without a snap, in \(shutting.count) frames")
    let turns = woken.map(\.headNudge.angle), steps = zip(turns, turns.dropFirst()).map { $1 - $0 }
    let quivers = zip(steps, steps.dropFirst()).filter { $0 * $1 < 0 && max(abs($0), abs($1)) > 0.15 }.count
    check(quivers >= 12, "at the top the head quivers, \(quivers) turns")
    check(steps.map(abs).max()! < 1.2, "a little, largest step \(steps.map(abs).max()!) degrees")
    check(woken.map(\.stretch).max()! > 0.9 && woken.last!.stretch == 0, "and the chest rises with it and settles again")
    check(woken.prefix(60).allSatisfy { $0.stretch == 0 }, "not before the yawn")

    check((UInt64(1)...8).allSatisfy { seed in
        var d = risen(from: seed)
        return (d.jiggle(0.5) + d.still(4)).contains { $0.yawn > 0.99 }
    }, "every time")
    check((UInt64(1)...8).allSatisfy { seed in
        var d = Driver(seed: seed)
        _ = d.still(28)
        return (d.jiggle(0.5) + d.still(4)).allSatisfy { $0.yawn == 0 }
    }, "no yawn after a short nap")

    let blinks = (UInt64(1)...40).map { seed -> Int in
        var d = Driver(seed: seed)
        _ = d.still(12)
        var open = false, count = 0
        for pose in d.jiggle(0.5) + d.still(1.5) {
            if pose.eyeOpen > 0.9 { open = true }
            if open && pose.eyeOpen < 0.5 { open = false; count += 1 }
        }
        return count
    }
    check(Set(blinks) == [0, 1], "waking, it blinks once or not at all, got \(blinks)")

    var snowed = risen(from: 19)
    snowed.animation.holdsStill = true
    check((snowed.jiggle(0.5) + snowed.still(4)).allSatisfy { $0.yawn == 0 && $0.headNudge == HeadNudge() },
          "nor while something lies on the cat")

    // Under snow it shakes itself first, so the yawn waits until the snow is off.
    snowed = risen(from: 19)
    snowed.animation.holdsStill = true
    let shaking = snowed.jiggle(0.5) + snowed.still(1.5)
    snowed.animation.holdsStill = false
    let clear = snowed.still(4)
    check(shaking.allSatisfy { $0.yawn == 0 } && clear.map(\.yawn).max()! > 0.99, "it yawns once the snow is off")
    check(clear.allSatisfy { $0.alert == 1 } && clear.last!.yawn == 0, "without dozing off over it")

    // Shaken out of a deep sleep it hunts first and yawns after.
    var shaken = Driver(seed: 19)
    while !shaken.animation.deepAsleep { _ = shaken.still(1) }
    _ = shaken.still(5)
    let hunting = shaken.shake(1.5), after1 = shaken.still(7)
    check(hunting.last!.hunt > 0.9 && hunting.allSatisfy { $0.yawn == 0 }, "no yawn while it hunts")
    check(after1.map(\.yawn).max()! > 0.99, "but one when the hunt is over")
    check(after1.allSatisfy { $0.yawn == 0 || $0.hunt == 0 }, "and not before")
    check((shaken.jiggle(1) + shaken.shake(1.5) + shaken.still(5)).allSatisfy { $0.yawn == 0 }, "and only one")
    var dozer = Driver(seed: 19)
    _ = dozer.still(20)
    check((dozer.shake(1.5) + dozer.still(5)).allSatisfy { $0.yawn == 0 }, "none when it was only dozing")
    var petted = risen(from: 19)
    petted.animation.holdsStill = true
    _ = petted.jiggle(0.5) + petted.stroke(5)
    petted.animation.holdsStill = false
    check(petted.still(5).allSatisfy { $0.yawn == 0 }, "and none once a hand has come")

    var stroked = risen(from: 19)
    let petting = stroked.stroke(5), handed = petting.lastIndex { $0.yawn > 0.9 }!
    check(petting.map(\.yawn).max()! > 0.9 && petting[(handed + 15)...].allSatisfy { $0.yawn == 0 && $0.stretch == 0 }, "a hand ends the yawn")
    check(largestDrop(petting) < 0.15, "and the mouth closes rather than vanishing, largest step \(largestDrop(petting))")

    // Nothing is touched after the shake, and a cat dozes off after six seconds of that, but not in mid-yawn.
    var late = Driver(seed: 19)
    while !late.animation.deepAsleep { _ = late.still(1) }
    late.animation.holdsStill = true
    _ = late.shake(0.5) + late.still(4)
    late.animation.holdsStill = false
    let last = late.still(4.5)
    check(last.map(\.yawn).max()! > 0.99 && largestDrop(last) < 0.15, "it finishes its yawn before it dozes off again")
    check(late.still(3).last!.alert == 0, "and then does")
}

// Sustained hunting: a sharp tail (the default) twitches fast at the tip, a gentle one flicks slowly.
do {
    func fastestTip(_ huntTail: SkinSpec.HuntTail, longhair: Bool) -> CGFloat {
        var d = Driver(seed: 11)
        d.huntTail = huntTail
        _ = d.jiggle(0.5)
        let tips = d.shake(10).suffix(120).map {
            CatRenderer.tailSpine($0, longhair: longhair, gentle: huntTail == .gentle).last!
        }
        return zip(tips, tips.dropFirst()).map { hypot($0.x - $1.x, $0.y - $1.y) }.max() ?? 0
    }
    let sharp = fastestTip(.sharp, longhair: false), gentle = fastestTip(.gentle, longhair: false)
    check(sharp > 2.4 && sharp > 1.5 * gentle, "a sharp tail tip twitches fast during sustained hunting (\(sharp) vs \(gentle))")
    check(gentle > 0 && gentle < 2, "a gentle tail tip flicks slowly during sustained hunting (\(gentle))")
    check(fastestTip(.gentle, longhair: true) < fastestTip(.sharp, longhair: true), "a gentle longhair tail flicks slower too")
}

do {
    var d = Driver(seed: 5)
    _ = d.still(1)
    _ = d.step(to: d.cursor, input: true)
    check(d.still(1).last!.alert == 0, "a single key press does not wake the cat")
    _ = d.step(to: d.cursor, input: true)
    _ = d.still(0.3)
    _ = d.step(to: d.cursor, input: true)
    check(d.still(0.5).last!.alert == 1, "two presses within 700 ms wake the cat")
}

do {
    var d = Driver(seed: 11)
    _ = d.jiggle(0.5)
    let levelOne = d.shake(0.3)
    check(levelOne.last!.hunt > 0.5 && levelOne.last!.brace == 0, "a fast shake rounds the pupils (Level 1)")
    check(d.shake(1.5).allSatisfy { $0.brace == 0 }, "1.5 s more of shaking is not yet Level 2")
    let levelTwo = d.shake(0.7)
    check(levelTwo.last!.brace > 0 && levelTwo.last!.chatter == 0, "about 2 s of shaking raises the body (Level 2)")
    check(d.shake(2.5).allSatisfy { $0.chatter < 0.1 }, "2.5 s more is not yet Level 3")
    let levelThree = d.shake(9.5)
    check(levelThree.prefix(70).contains { $0.chatter > 0.9 }, "about 3.5 s more starts chattering (Level 3)")
    check(levelThree.last!.chatter > 0.9 && levelThree.last!.brace > 0.99, "keeps chattering while the shaking goes on")
    var codes: [String] = []
    for pose in levelThree where codes.last != pose.chatterCode { codes.append(pose.chatterCode) }
    codes.removeAll { $0.isEmpty }
    check(codes.prefix(4) == ["..-.", "---", "---", "-.."], "chatters FOOD in Morse, got \(codes.prefix(6))")
    let hold = d.still(0.5)
    check(hold.last!.chatter < 0.1 && hold.last!.brace > 0.99, "stopping drops to Level 2 but holds the pose")
    let release = d.still(3)
    check(release.last!.brace < 0.05 && release.last!.hunt < 0.05, "relaxes after the 2 s hold")
}

do {
    var d = Driver(seed: 13)
    _ = d.jiggle(0.5)
    let onset = d.stroke(2.8)
    check(onset.last!.squint == 0, "petting needs 3 s of stroking before it starts")
    let petting = d.stroke(0.7)
    check(petting.last!.squint > 0.9 && petting.last!.alert == 1, "stroking the head narrows the eyes")
    let symbols = d.stroke(9)
    check(symbols.contains { $0.petSymbolCount > 0 }, "hearts or a note appear while petting")
    check(symbols.allSatisfy { $0.hunt == 0 }, "no hunting while petting")
    check(symbols.prefix(84).contains { $0.petSymbolCount > 0 && !$0.petIsNote }, "first heart follows the squint")
    let released = d.still(2).last!
    check(released.purr == 0 && released.nuzzle == 0, "the cat relaxes after petting")
}

do {
    let awake = Pose.awake
    let headroom = CGFloat(CatGeometry.topPadding)
    check(CatRenderer.hitsPettingArea(CatRenderer.faceCenter, awake, spec: BuiltinSkins.spec(.black), headroom: headroom), "the head is pettable")
    check(CatRenderer.hitsPettingArea(CGPoint(x: 150, y: 100), awake, spec: BuiltinSkins.spec(.black), headroom: headroom), "the haunch is pettable")
    check(!CatRenderer.hitsPettingArea(CGPoint(x: 130, y: 100), awake, spec: BuiltinSkins.spec(.black), headroom: headroom), "the gap under the belly is not")
    check(!CatRenderer.hitsPettingArea(CGPoint(x: 4, y: 4), awake, spec: BuiltinSkins.spec(.black), headroom: headroom), "empty space is not")
}

do {
    var dreaming = Pose.awake
    dreaming.alert = 0; dreaming.eyeOpen = 0; dreaming.dreamCount = 1; dreaming.dreamAge = dreamLifetime / 2
    let dreamPixels = render(dreaming)
    // The solid upper and lower strokes straddle the diagonal at half life.
    for y in [21, 25, 28] {
        check(dreamPixels[(y * CatGeometry.width + 107) * 4 + 3] > 100, "draws a Z while dreaming")
    }

    var hearts = Pose.awake
    hearts.petSymbolCount = 1; hearts.petSymbolAge = 0.775
    let heartPixels = render(hearts)
    expectPixel(heartPixels, 106, 23, (246, 146, 177, 246), "pink heart")

    var chattering = Pose.awake
    chattering.chatter = 1
    let fangPixels = render(chattering)
    expectPixel(fangPixels, 51, 68, (255, 246, 221, 255), "left fang")

    // Over the ten equally likely rolls: 40% of naps keep both paws out, 20% tuck the left, 20% the right, 20% both.
    let tucks = (0...9).map { Animation.pawTuck(roll: $0) }
    check(tucks.filter { !$0.left && !$0.right }.count == 4 && tucks.filter { $0.left && !$0.right }.count == 2
          && tucks.filter { !$0.left && $0.right }.count == 2 && tucks.filter { $0.left && $0.right }.count == 2,
          "paw tucks split 40/20/20/20")

    var tucked = Pose.awake
    tucked.pawTuckLeft = 1; tucked.pawTuckRight = 1
    let tuckedPixels = render(tucked)
    let untuckedPixels = render(.awake)
    expectPixel(untuckedPixels, 108, 90, coat, "near paw")
    expectPixel(tuckedPixels, 70, 86, clear, "far paw tucked away")
    expectPixel(tuckedPixels, 108, 90, clear, "near paw tucked away")
}

do {
    // Frames recorded from Finder renaming a file and Chrome's extensions menu, front to back.
    let finder = [CGRect(x: 341, y: 245, width: 75, height: 23), CGRect(x: 104, y: 161, width: 1313, height: 731),
                  CGRect(x: 194, y: 393, width: 1352, height: 512)]
    check(perchWindowIndex(finder) == 1, "skips Finder's rename field for the window it sits in")
    let chrome = [CGRect(x: 1179, y: 258, width: 320, height: 205), CGRect(x: 315, y: 178, width: 1280, height: 900),
                  CGRect(x: 348, y: 230, width: 1197, height: 765)]
    check(perchWindowIndex(chrome) == 1, "skips Chrome's extensions menu for the window it hangs from")
    let terminals = [CGRect(x: 455, y: 313, width: 1220, height: 648), CGRect(x: 233, y: 101, width: 860, height: 499)]
    check(perchWindowIndex(terminals) == 0, "keeps the front window when it only overlaps another")
    let twins = [CGRect(x: 100, y: 100, width: 800, height: 500), CGRect(x: 100, y: 100, width: 800, height: 500)]
    check(perchWindowIndex(twins) == 0, "keeps the front of two windows with the same frame")
    // Chrome in full screen, as listed: two strips waiting above the screen, the toolbar, then the page.
    let full = [CGRect(x: 0, y: -47, width: 1920, height: 41), CGRect(x: 0, y: -53, width: 1920, height: 47),
                CGRect(x: 0, y: 0, width: 1920, height: 132), CGRect(x: 0, y: 0, width: 1920, height: 1080)]
    check(perchWindowIndex(full) == 3, "skips the strips a full screen window keeps above the screen")
    check(perchWindowIndex([full[0].offsetBy(dx: 0, dy: 25), full[3]]) == 1, "and one sliding into view")
    check(perchWindowIndex([CGRect(x: 100, y: 80, width: 700, height: 300), CGRect(x: 100, y: 110, width: 700, height: 500)]) == 0,
          "keeps a front window that stands a little above one as wide")
    check(perchWindowIndex([CGRect(x: 300, y: 70, width: 200, height: 40), CGRect(x: 100, y: 110, width: 700, height: 500)]) == 0,
          "keeps a small window that lies on top of a wider one")
    check(perchWindowIndex([]) == nil, "finds nothing without windows")

    // Every app's windows, front to back. Clicking the desktop, or dragging from it, brings Finder forward without
    // raising its windows.
    let editor = FrontWindow(pid: 2, id: 20, frame: CGRect(x: 200, y: 100, width: 1000, height: 700))
    let buried = FrontWindow(pid: 1, id: 10, frame: CGRect(x: 300, y: 200, width: 800, height: 500))
    let open = FrontWindow(pid: 1, id: 11, frame: CGRect(x: 1300, y: 200, width: 400, height: 300))
    check(perchWindow(in: [editor, buried], app: 1, previous: 20) == editor,
          "stays on the previous window when the front app's window is buried under it")
    check(perchWindow(in: [editor, buried], app: 1, previous: 99) == editor,
          "takes the top window when the previous one is gone")
    check(perchWindow(in: [editor, buried], app: 1, previous: 10) == editor,
          "never stays on a previous window that is now buried, as after the desktop was shown and hidden again")
    let small = FrontWindow(pid: 3, id: 30, frame: CGRect(x: 1100, y: 50, width: 200, height: 200))
    check(perchWindow(in: [small, editor, buried], app: 1, previous: 20) == small,
          "nor on one whose corner another window now covers")
    check(perchWindow(in: [editor, open, buried], app: 1, previous: 20) == editor,
          "stays when the front app's windows were not raised, even one whose corner shows, as after dragging a file from the desktop")
    check(perchWindow(in: [open, editor, buried], app: 1, previous: 20) == open,
          "moves to the front app's window once it is raised above the others")
    let beside = FrontWindow(pid: 2, id: 21, frame: CGRect(x: 0, y: 600, width: 400, height: 300))
    check(perchWindow(in: [beside, buried], app: 1, previous: 21) == beside,
          "stays on a window that is still above the front app's, even away from its corner")
    check(perchWindow(in: [buried, beside], app: 1, previous: 21) == buried,
          "moves once the front app's window is raised over it")
    let field = FrontWindow(pid: 1, id: 12, frame: CGRect(x: 1000, y: 210, width: 90, height: 20))
    check(perchWindow(in: [field, buried], app: 1, previous: 20) == buried,
          "the app's own small windows don't count as covering it")
    check(perchWindow(in: [editor], app: 1, previous: 20) == editor,
          "stays on the previous window when the front app has none, as Finder after a click on the desktop")
    check(perchWindow(in: [editor], app: 1, previous: nil) == editor, "takes the top window with none before")
    check(perchWindow(in: [], app: 1, previous: 20) == nil, "finds nothing on an empty screen")

    // Between full window lists only the window the cat sits on is asked for, which costs the window server far less.
    var lookup = WindowLookup()
    check(lookup.next(now: 0, app: 1, tracked: nil, holding: false) == .all, "lookup: the first look lists every window")
    check(lookup.next(now: 0.07, app: 1, tracked: editor, holding: false) == .one(20),
          "lookup: then follows just the window it sits on")
    check(lookup.next(now: 0.09, app: 1, tracked: editor, holding: false) == nil,
          "lookup: left alone, a window is asked after at most 15 times a second")
    check(lookup.next(now: 0.09, app: 1, tracked: editor, holding: true) == .one(20),
          "lookup: but every frame while the mouse is held, as when dragging it")
    check(lookup.next(now: 0.11, app: 1, tracked: editor, holding: true) == .one(20), "lookup: frame after frame")
    check(lookup.next(now: 0.26, app: 1, tracked: editor, holding: false) == .all,
          "lookup: a full list a few times a second, for windows that come to cover it")
    check(lookup.next(now: 0.28, app: 2, tracked: editor, holding: false) == .all,
          "lookup: and at once when another app comes forward")
    check(lookup.next(now: 0.30, app: 2, tracked: nil, holding: false) == .all, "lookup: with no window to follow, the full list")
    check(lookup.next(now: 0.40, app: 2, tracked: editor, holding: false) == .one(20), "lookup: following again")
    lookup.lost()
    check(lookup.next(now: 0.41, app: 2, tracked: editor, holding: false) == .all,
          "lookup: a followed window that has gone brings the full list back at once")

    // A window that moves on its own, as when a click on the wallpaper slides every window aside, is followed every
    // frame until it has been still for a moment, so the cat keeps up without the mouse held.
    var sliding = WindowLookup()
    let moved = { (x: CGFloat) in FrontWindow(pid: 1, id: 20, frame: CGRect(origin: CGPoint(x: x, y: editor.frame.minY), size: editor.frame.size)) }
    check(sliding.next(now: 0, app: 1, tracked: editor, holding: false) == .all, "sliding: a first full list")
    check(sliding.next(now: 0.07, app: 1, tracked: editor, holding: false) == .one(20), "sliding: following")
    check(sliding.next(now: 0.08, app: 1, tracked: editor, holding: false) == nil, "sliding: still, so 15 times a second")
    check(sliding.next(now: 0.14, app: 1, tracked: moved(1100), holding: false) == .one(20), "sliding: it has moved")
    check(sliding.next(now: 0.15, app: 1, tracked: moved(1180), holding: false) == .one(20),
          "sliding: while it moves, every frame")
    check(sliding.next(now: 0.17, app: 1, tracked: moved(1260), holding: false) == .one(20), "sliding: frame after frame")
    check(sliding.next(now: 0.18, app: 1, tracked: moved(1260), holding: false) == .one(20),
          "sliding: a frame where it seems to pause keeps up too")
    check(sliding.next(now: 0.26, app: 1, tracked: moved(1260), holding: false) == .all,
          "sliding: the full lists go on as before")
    check(sliding.next(now: 0.40, app: 1, tracked: moved(1260), holding: false) == .one(20), "sliding: settling")
    check(sliding.next(now: 0.41, app: 1, tracked: moved(1260), holding: false) == .one(20),
          "sliding: under half a second after it stopped, still every frame")
    check(sliding.next(now: 0.72, app: 1, tracked: moved(1260), holding: false) == .all, "sliding: a full list")
    check(sliding.next(now: 0.73, app: 1, tracked: moved(1260), holding: false) == nil,
          "sliding: settled, only 15 times a second again")
    check(sliding.moving(now: 0.41) && !sliding.moving(now: 0.73), "sliding: moving until still for half a second")

    // The answer about a sliding window is a frame old, and moving the cat's own window takes another, so the cat is
    // placed where the window's corner will be by then, from how fast it moved between the last answers.
    let frame = 1.0 / 60
    let slid = moved(880).frame.offsetBy(dx: -240, dy: 0)
    var motion = WindowMotion()
    for (i, x) in [1000, 1000, 1000].enumerated() { motion.add(moved(CGFloat(x)), at: Double(i) * frame) }
    check(motion.frame(of: moved(1000), at: 4 * frame) == moved(1000).frame, "motion: a window at rest stays put")
    motion = WindowMotion()
    for (i, x) in [1120, 1000, 880].enumerated() { motion.add(moved(CGFloat(x)), at: Double(i) * frame) }
    check(motion.frame(of: moved(880), at: 4 * frame) == slid, "motion: a sliding window is met where it will be")
    check(motion.frame(of: moved(880), at: 2 * frame + 0.09) == slid, "motion: never led by more than two frames")
    check(motion.frame(of: moved(880), at: 2 * frame + 0.2) == moved(880).frame, "motion: an old answer is not led")
    motion.add(moved(880), at: 3 * frame)
    check(motion.frame(of: moved(880), at: 4 * frame) == slid,
          "motion: an answer from before the window server moved it again keeps the lead, so the cat does not step back")
    var easing = WindowMotion()
    for (i, x) in [1030, 1015, 1000].enumerated() { easing.add(moved(CGFloat(x)), at: Double(i) * frame) }
    check(easing.frame(of: moved(1000), at: 4 * frame).minX == 1000 - 15,
          "motion: a slowing window is led less, so the cat settles onto the corner as it stops")
    motion.add(moved(860), at: 3.5 * frame)
    check(motion.frame(of: moved(860), at: 4.5 * frame).minX == slid.minX,
          "motion: the cat never steps back against the slide, it waits for the window to catch up")
    var snap = WindowMotion()
    for (i, x) in [1000, 1000, 200].enumerated() { snap.add(moved(CGFloat(x)), at: Double(i) * frame) }
    check(snap.frame(of: moved(200), at: 3 * frame) == moved(200).frame, "motion: a window that jumps once is not flung on")
    var turn = WindowMotion()
    for (i, x) in [1000, 880, 1000].enumerated() { turn.add(moved(CGFloat(x)), at: Double(i) * frame) }
    check(turn.frame(of: moved(1000), at: 3 * frame) == moved(1000).frame, "motion: a turn back is not led")
    var other = WindowMotion()
    for (i, x) in [1120, 1000, 880].enumerated() { other.add(moved(CGFloat(x)), at: Double(i) * frame) }
    let elsewhere = FrontWindow(pid: 1, id: 21, frame: moved(880).frame)
    other.add(elsewhere, at: 3 * frame)
    check(other.frame(of: elsewhere, at: 4 * frame) == elsewhere.frame, "motion: another window starts afresh")

    // Flung: thirty points a frame or more, twice running, as when a click on the wallpaper slides the windows aside.
    var fling = WindowMotion()
    for (i, x) in [1000, 1000, 1000, 880, 760].enumerated() { fling.add(moved(CGFloat(x)), at: Double(i) * frame) }
    check(!WindowMotion().flung(at: 0), "fling: nothing known, nothing flung")
    check(fling.flung(at: 4 * frame), "fling: seen at the second fast step after rest")
    fling.add(moved(760), at: 5 * frame)
    check(fling.flung(at: 5 * frame), "fling: an answer from before the window server moved it again keeps the fling")
    check(!fling.flung(at: 4 * frame + 0.2), "fling: over once the window has been still a moment")
    var resting = WindowMotion()
    for (i, x) in [1000, 1000, 1000].enumerated() { resting.add(moved(CGFloat(x)), at: Double(i) * frame) }
    check(!resting.flung(at: 2 * frame), "fling: a window at rest")
    var slow = WindowMotion()
    for (i, x) in [1000, 990, 980].enumerated() { slow.add(moved(CGFloat(x)), at: Double(i) * frame) }
    check(!slow.flung(at: 2 * frame), "fling: a slow move is followed, not hopped off")
    check(!snap.flung(at: 2 * frame), "fling: a window that jumps once is followed")

    // The cat hops off a window the system flings aside rather than trail it, and rides one that slides back in.
    var hop = Dismount()
    check(hop.update(window: 20, flung: false, holding: false, shown: true) == .stay, "hop: a still window keeps its cat")
    check(hop.update(window: 20, flung: true, holding: false, shown: true) == .hop, "hop: flung with the cat on it, it hops off")
    check(hop.update(window: 20, flung: true, holding: false, shown: false) == .away, "hop: and stays off while it flies")
    check(hop.update(window: 20, flung: false, holding: false, shown: false) == .stay, "hop: free to come back once it slows")
    check(hop.update(window: 20, flung: true, holding: false, shown: false) == .stay, "hop: a window flung back in, cat away")
    check(hop.update(window: 20, flung: true, holding: false, shown: true) == .stay, "hop: is ridden once the cat is back on")
    var dragging = Dismount()
    check(dragging.update(window: 20, flung: true, holding: true, shown: true) == .stay, "hop: never off a window dragged by hand")
    var switching = WindowLookup()
    _ = switching.next(now: 0, app: 1, tracked: editor, holding: false)
    _ = switching.next(now: 0.07, app: 1, tracked: editor, holding: false)
    check(switching.next(now: 0.08, app: 1, tracked: FrontWindow(pid: 1, id: 21, frame: CGRect(x: 0, y: 0, width: 50, height: 50)),
                         holding: false) == nil,
          "sliding: moving to another window is not the window moving")

    // One window's description as the window server gives it.
    let info: [String: Any] = [
        kCGWindowOwnerPID as String: Int32(4), kCGWindowLayer as String: 0, kCGWindowAlpha as String: 1.0,
        kCGWindowNumber as String: UInt32(40), kCGWindowIsOnscreen as String: true,
        kCGWindowBounds as String: CGRect(x: 10, y: 20, width: 300, height: 200).dictionaryRepresentation,
    ]
    check(listedWindow(info) == FrontWindow(pid: 4, id: 40, frame: CGRect(x: 10, y: 20, width: 300, height: 200)),
          "reads a window's owner, number and frame")
    var away = info
    away.removeValue(forKey: kCGWindowIsOnscreen as String)
    check(listedWindow(away) == nil, "skips a window that is minimised or on another Space")
    var menu = info
    menu[kCGWindowLayer as String] = 25
    check(listedWindow(menu) == nil, "skips menus and panels above ordinary windows")
    // The window server reads the ids as the array's raw values; numbers in it name no window at all.
    let ids = windowIDArray([40, 7])
    check(CFArrayGetCount(ids) == 2 && CFArrayGetValueAtIndex(ids, 0) == UnsafeRawPointer(bitPattern: 40)
          && CFArrayGetValueAtIndex(ids, 1) == UnsafeRawPointer(bitPattern: 7), "window ids go in as raw values")
}

do {
    // Top-left origin, like CGWindowList: a 1440x900 display with a 25 pt menu bar.
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let work = CGRect(x: 0, y: 25, width: 1440, height: 875)

    let normal = findPlacement(frame: CGRect(x: 100, y: 300, width: 800, height: 500), screen: screen, work: work)
    check(normal?.origin == CGPoint(x: 748, y: 204) && normal?.tailDirection == 1 && normal?.topPadding == 24
          && normal?.scale == 1, "perches on the top-right corner, got \(String(describing: normal))")
    if let normal {
        check(normal.localCursor(CGPoint(x: 748 + 56, y: 204 + 24 + 53)) == CGPoint(x: 56, y: 53),
              "maps screen cursor to cat-local coordinates")
    }

    let rightEdge = findPlacement(frame: CGRect(x: 630, y: 300, width: 800, height: 500), screen: screen, work: work)
    check(rightEdge?.origin.x == 1440 - 167 && rightEdge?.tailDirection == -1,
          "folds the tail inward at the right edge, got \(String(describing: rightEdge))")

    let nearTop = findPlacement(frame: CGRect(x: 100, y: 110, width: 800, height: 500), screen: screen, work: work)
    check(nearTop?.origin.y == 25 && nearTop?.topPadding == 13,
          "shrinks the headroom near the top, got \(String(describing: nearTop))")

    let flush = findPlacement(frame: CGRect(x: 100, y: 97, width: 800, height: 500), screen: screen, work: work)
    check(flush?.origin.y == 25 && flush?.topPadding == 0, "lies on a window with just enough room above it, got \(String(describing: flush))")

    // Pushed back inside the screen the cat would float over the window instead of lying on its corner.
    check(findPlacement(frame: CGRect(x: 100, y: 95, width: 800, height: 500), screen: screen, work: work) == nil,
          "hides when the window is too close to the top")
    check(findPlacement(frame: CGRect(x: 100, y: 25, width: 800, height: 500), screen: screen, work: work) == nil,
          "hides on a window right under the menu bar")
    check(findPlacement(frame: CGRect(x: 700, y: 300, width: 800, height: 500), screen: screen, work: work) == nil,
          "hides when the window's top-right corner is off the right edge")
    check(findPlacement(frame: CGRect(x: -100, y: 300, width: 200, height: 500), screen: screen, work: work) == nil,
          "hides when the head would be off the left edge")
    check(findPlacement(frame: CGRect(x: 100, y: 784, width: 800, height: 500), screen: screen, work: work) == nil,
          "hides when the cat would hang below the bottom")
    check(findPlacement(frame: CGRect(x: 100, y: 782, width: 800, height: 500), screen: screen, work: work) != nil,
          "still lies on a low window that leaves room for the cat")

    check(findPlacement(frame: screen, screen: screen, work: work) == nil, "skips full-screen windows")
    check(findPlacement(frame: work, screen: screen, work: work) == nil, "skips zoomed windows that fill the work area")
    check(findPlacement(frame: CGRect(x: 1500, y: 300, width: 400, height: 300), screen: screen, work: work) == nil,
          "skips windows outside the work area")

    let small = CGRect(x: 0, y: 0, width: 200, height: 150)
    let scaled = findPlacement(frame: CGRect(x: 40, y: 57, width: 120, height: 80), screen: small, work: small)
    check(scaled.map { abs($0.scale - 150.0 / 190) < 1e-6 } == true, "shrinks on a tiny work area, got \(String(describing: scaled))")

    check(flipToTopLeft(CGRect(x: 10, y: 0, width: 100, height: 50), primaryHeight: 900)
          == CGRect(x: 10, y: 850, width: 100, height: 50), "converts AppKit rects to top-left coordinates")
}


do {
    check(Skin.menuOrder.map(\.setting) == ["ragdoll", "ragdoll-mix", "maine-coon", "siberian", "orange-tabby", "black",
                                           "li-hua", "classic-tuxedo", "tuxedo"], "menu order and saved values match Windows")
    check(Skin(setting: "tuxedo") == .uni && Skin(setting: "unknown") == nil, "legacy and unknown settings")
    check(Skin.menuOrder.filter(\.isLonghair) == [.ragdoll, .ragdollMix, .maineCoon, .siberian], "four longhair skins")

    let irises: [(Skin, (Int, Int, Int, Int))] = [
        (.ragdoll, (125, 176, 210, 255)), (.ragdollMix, (110, 174, 200, 255)), (.maineCoon, (223, 187, 132, 255)), (.siberian, (163, 185, 195, 255)),
        (.orangeTabby, (188, 217, 114, 255)), (.black, (207, 245, 79, 255)), (.liHua, (190, 204, 128, 255)),
        (.tuxedo, (200, 214, 141, 255)), (.uni, (242, 204, 86, 255)),
    ]
    for (skin, iris) in irises {
        expectPixel(render(.awake, skin: skin), 75, 52, iris, "\(skin.setting) iris")
    }
    expectPixel(render(.awake, skin: .ragdollMix), 56, 36, (253, 247, 236, 255), "ragdoll mix ivory forehead")
    expectPixel(render(.awake, skin: .ragdoll), 56, 50, (253, 251, 248, 255), "ragdoll white blaze between the eyes")
    let english = Language(setting: "en")!, chinese = Language(setting: "zh-CN")!
    check(english.skinNames[1] == "Ragdoll Mix" && chinese.skinNames[1] == "布偶混血", "the ragdoll mix is named")

    // Asleep, a shorthair's lower left cheek spreads where the face presses on the ledge, and a longhair's cheek
    // fur rests on it.
    let asleepPose = goldenPoses().first { $0.0 == "asleep" }!.1
    func leftmost(_ pixels: [UInt8], row y: Int) -> Int {
        (0..<CatGeometry.width).first { pixels[(y * CatGeometry.width + $0) * 4 + 3] > 128 } ?? CatGeometry.width
    }
    check(leftmost(render(asleepPose, skin: .black), row: 80) <= 34, "a sleeping shorthair's cheek spreads onto the ledge")
    for skin in Skin.menuOrder where skin.isLonghair {
        let pixels = render(asleepPose, skin: skin)
        let alpha = { (x: Int, y: Int) in pixels[(y * CatGeometry.width + x) * 4 + 3] }
        check(alpha(33, 85) == 0, "\(skin.setting): the ledge holds the sleeping cheek fur level instead of letting it sag")
        check(alpha(33, 81) > 250, "\(skin.setting): the levelled cheek fur is still there")
    }

    // Asleep with both paws tucked, every cat lies flat: the bottom of the head lines up with the belly, as a loaf.
    var loaf = asleepPose
    loaf.pawTuckLeft = 1
    loaf.pawTuckRight = 1
    for skin in Skin.menuOrder {
        let pixels = render(loaf, skin: skin)
        func bottom(_ columns: Range<Int>) -> Int {
            let rows: [Int] = columns.map { x in (0..<120).filter { pixels[($0 * CatGeometry.width + x) * 4 + 3] > 128 }.max() ?? 0 }
            return rows.sorted()[rows.count / 2]
        }
        let head = bottom(30..<50), belly = bottom(105..<130)
        check(abs(head - belly) <= 1, "\(skin.setting) sleeps flat: head bottom \(head), belly bottom \(belly)")
    }

    var folded = Pose.awake
    folded.tailDirection = -1
    for skin in Skin.menuOrder where skin.isLonghair {
        let pixels = render(folded, skin: skin)
        var outside = 0
        for y in 0..<CatGeometry.height {
            for x in CatGeometry.foldedRight..<CatGeometry.width where pixels[(y * CatGeometry.width + x) * 4 + 3] > 0 {
                outside += 1
            }
        }
        check(outside == 0, "\(skin.setting) folded plume stays inside x < \(CatGeometry.foldedRight), \(outside) pixels out")
    }
}


do {
    var asleep = Pose.awake
    asleep.alert = 0; asleep.eyeOpen = 0; asleep.tailMotion = 0
    var hunting = Pose.awake
    hunting.hunt = 0.5
    var petting = Pose.awake
    petting.squint = 1
    check(frameInterval(perched: false, pose: nil, secondsSinceInput: 0) == 0.25, "polls slowly with no perch")
    check(frameInterval(perched: false, pose: nil, secondsSinceInput: 5, windowMoving: true) == 1.0 / 60,
          "full rate with no perch while the window it left moves, so the cat is back once its corner shows")
    check(frameInterval(perched: false, pose: nil, secondsSinceInput: 5, secondsSinceClick: 0.3) == 1.0 / 60,
          "full rate with no perch just after a click, which may bring the windows back")
    check(frameInterval(perched: false, pose: nil, secondsSinceInput: 0, secondsSinceClick: 2) == 0.25,
          "typing with no perch stays slow")
    check(frameInterval(perched: true, pose: .awake, secondsSinceInput: 0.2) == 1.0 / 60, "full rate right after input")
    check(frameInterval(perched: true, pose: hunting, secondsSinceInput: 5) == 1.0 / 60, "full rate while hunting")
    check(frameInterval(perched: true, pose: petting, secondsSinceInput: 5) == 1.0 / 60, "full rate while petting")
    check(frameInterval(perched: true, pose: .awake, secondsSinceInput: 3) == 1.0 / 60, "full rate while the tail sways")
    var stillTail = Pose.awake
    stillTail.tailMotion = 0
    check(frameInterval(perched: true, pose: stillTail, secondsSinceInput: 20) == 1.0 / 30, "half rate when awake and still")
    check(frameInterval(perched: true, pose: asleep, secondsSinceInput: 30) == 1.0 / 15, "quarter rate asleep")
    check(frameInterval(perched: true, pose: asleep, secondsSinceInput: 30, windowMoving: true) == 1.0 / 60,
          "full rate while its window moves on its own")
    var grooving = asleep
    grooving.grooveTilt = 0.4
    check(frameInterval(perched: true, pose: grooving, secondsSinceInput: 30) == 1.0 / 30, "half rate asleep to music")
    check(frameInterval(perched: true, pose: asleep, secondsSinceInput: 0.1) == 1.0 / 60, "input while asleep wakes the rate")
    var dozing = asleep
    dozing.alert = 0.5; dozing.eyeOpen = 0.5; dozing.tailMotion = 1
    check(frameInterval(perched: true, pose: dozing, secondsSinceInput: 7) == 1.0 / 60, "full rate while dozing off")
    let crab = EncounterRuntime.Guest(distance: 180, walk: 0, blink: 0, alpha: 1, bubbleAge: 0, bubblePop: 0, extent: 210)
    var stepped = crab
    stepped.distance -= 0.2
    check(!guestChanged(nil, shown: nil) && !guestChanged(crab, shown: crab), "a still or absent guest keeps the cat's rate")
    check(guestChanged(crab, shown: nil) && guestChanged(stepped, shown: crab) && guestChanged(nil, shown: crab),
          "a guest that appears, moves or goes needs a frame drawn at full rate")
    var peeking = asleep
    peeking.eyeOpen = 0.3
    check(eyesChanged(peeking, shown: asleep) && eyesChanged(asleep, shown: peeking) && eyesChanged(peeking, shown: nil),
          "eyes opening or closing in a peek need a frame drawn at full rate")
    check(!eyesChanged(peeking, shown: peeking) && !eyesChanged(asleep, shown: asleep), "eyes held still keep the cat's rate")
    var settling = asleep
    settling.tailMotion = 0.3
    check(frameInterval(perched: true, pose: settling, secondsSinceInput: 15) == 1.0 / 60, "full rate until the tail is still")
    var dreaming = asleep
    dreaming.dreamCount = 2; dreaming.dreamAge = 0.5
    check(frameInterval(perched: true, pose: dreaming, secondsSinceInput: 25) == 1.0 / 60, "full rate while Zs float")
    var twitching = asleep
    twitching.earTwitch = 0.6
    check(frameInterval(perched: true, pose: twitching, secondsSinceInput: 30) == 1.0 / 60, "full rate during an ear twitch")
}

do {
    // Hunting must still trigger when the shake begins during the 15 Hz sleep cadence and the app speeds up.
    var d = Driver(seed: 17)
    _ = d.jiggle(0.5)
    for i in 0..<6 {
        d.time += 1.0 / 15 - 1.0 / 60
        _ = d.step(to: CGPoint(x: 56 + (i % 2 == 0 ? -25 : 25), y: 53))
    }
    check(d.shake(0.3).last!.hunt > 0.5, "hunting still triggers after a slow-cadence start")
}


do {
    check(Language.all.map(\.setting) == ["zh-CN", "zh-TW", "en", "ja", "ko", "es", "fr", "ru", "th", "vi", "de", "id",
                                         "pt", "tr", "it"], "15 languages in the Windows order")
    check(Language.all.allSatisfy { $0.skinNames.count == Skin.menuOrder.count }, "every language names every skin")
    check(Language(setting: "ja")?.quit == "meltycat を終了" && Language(setting: "xx") == nil, "language lookup")
    check(Language.all[0].skinNames[0] == "布偶猫" && Language.all[2].skinNames[8] == "Uni", "skin names in menu order")
}

do {
    check(menuIconNeedsHalo(spec: BuiltinSkins.spec(.black), darkBar: true), "a black cat needs a rim on a dark menu bar")
    check(!menuIconNeedsHalo(spec: BuiltinSkins.spec(.black), darkBar: false), "but not on a light one")
    check(!menuIconNeedsHalo(spec: BuiltinSkins.spec(.ragdoll), darkBar: true), "a pale cat stands out on a dark bar by itself")

    func icon(_ darkBar: Bool) -> [UInt8] {
        let g = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 32 * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        g.translateBy(x: 0, y: 32)
        g.scaleBy(x: 1, y: -1)
        drawMenuIcon(in: g, size: 32, spec: BuiltinSkins.spec(.black), darkBar: darkBar)
        return Array(UnsafeBufferPointer(start: g.data!.assumingMemoryBound(to: UInt8.self), count: 32 * 32 * 4))
    }
    let beside = (18 * 32 + 2) * 4
    check(icon(true)[beside + 3] > 60 && icon(true)[beside] > 150, "draws a light rim beside the cheek on a dark bar")
    check(icon(false)[beside + 3] == 0, "no rim on a light bar")
}


do {
    let pick = { (preferred: [String]) in Language.system(preferred: preferred).setting }
    check(pick(["zh-Hans-CN"]) == "zh-CN" && pick(["zh-Hans-SG"]) == "zh-CN", "simplified Chinese")
    check(pick(["zh-Hant-TW"]) == "zh-TW" && pick(["zh-Hant-HK"]) == "zh-TW" && pick(["zh-HK"]) == "zh-TW",
          "traditional Chinese, Hong Kong included")
    check(pick(["ja-JP"]) == "ja" && pick(["pt-BR"]) == "pt" && pick(["en-GB"]) == "en", "region variants")
    check(pick(["sv-SE", "de-DE"]) == "de", "skips unsupported languages in preference order")
    check(pick(["sv-SE"]) == "en" && pick([]) == "en", "falls back to English")
}


// Reference renders of every built-in skin. Most come from the hand-written renderer from before skins became data;
// whatever was later changed on purpose (Uni's chest, the sleeping cheek, the longhair chin, the new Ragdoll, the round
// head, the straight raised tail, the wine red mouth) was re-rendered after review.
func goldenPixels(_ url: URL) -> [UInt8]? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
    let width = image.width, height = image.height
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return Array(UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: width * height * 4))
}

// A shorthair's tail is edged in the outline colour, as its body is; the tail lies under the body, so the edge stops
// where the tail goes in. The tail hangs down past the window corner, below the rest of the cat.
do {
    var spec = BuiltinSkins.spec(.orangeTabby)
    spec.outline = Argb(255, 255, 0, 0)
    spec.tail = Argb(255, 0, 0, 255)
    spec.tailBands = []
    let pixels = render(Pose.awake, spec: spec)
    var red = 0, blue = 0
    for y in (CatGeometry.height - 40)..<CatGeometry.height {
        for x in 0..<CatGeometry.width {
            let i = (y * CatGeometry.width + x) * 4
            let (r, g, b, a) = (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]), Int(pixels[i + 3]))
            if a > 200 && r > 180 && g < 60 && b < 60 { red += 1 }
            if a > 200 && b > 180 && r < 60 && g < 60 { blue += 1 }
        }
    }
    check(blue > 100, "tail outline: the tail hangs in the bottom rows (\(blue) tail pixels)")
    check(red > 20, "tail outline: a shorthair tail is edged in the outline colour (\(red) outline pixels)")
}

do {
    let width = CatGeometry.width, height = CatGeometry.height + 24
    var worst: [(String, Int)] = []
    let fixtures = BuiltinSkins.directory!.deletingLastPathComponent().appendingPathComponent("tests/skins")
    let foldData = try? Data(contentsOf: fixtures.appendingPathComponent("scottish-fold.meltycat"))
    guard let fold = foldData.flatMap({ try? SkinSpec.parse($0) }) else { fatalError("tests/skins/scottish-fold.meltycat") }
    let skins = Skin.menuOrder.map { ($0.setting, BuiltinSkins.spec($0)) } + [("scottish-fold", fold)]
    for (setting, spec) in skins {
        for (name, pose, headroom) in goldenPoses() {
            let label = "\(setting)-\(name)"
            guard let expected = goldenPixels(goldenDirectory.appendingPathComponent("\(label).png")) else {
                check(false, "missing golden \(label)")
                continue
            }
            let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            context.translateBy(x: 0, y: headroom)
            CatRenderer.draw(in: context, pose: pose, spec: spec, headroom: headroom)
            let actual = UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: width * height * 4)
            var differing = 0
            for i in stride(from: 0, to: actual.count, by: 4) {
                let delta = (0..<4).map { abs(Int(actual[i + $0]) - Int(expected[i + $0])) }.max()!
                if delta > 24 { differing += 1 }
            }
            worst.append((label, differing))
        }
    }
    worst.sort { $0.1 > $1.1 }
    print("golden: most differing pixels:", worst.prefix(6).map { "\($0.0)=\($0.1)" }.joined(separator: ", "))
    for (label, differing) in worst {
        check(differing <= 4, "\(label) differs from the hand-written skin in \(differing) pixels")
    }
}

do {
    let minimal = ##"{"formatVersion": 1, "name": "Test", "body": "shorthair", "palette": {"coat": "#808080", "iris": "#00FF00"}}"##
    func parse(_ text: String) -> Result<SkinSpec, Error> { Result { try SkinSpec.parse(Data(text.utf8)) } }
    func error(_ text: String) -> String {
        if case .failure(let error) = parse(text) { return "\(error)" }
        return "(parsed)"
    }
    func edit(_ replacements: [(String, String)]) -> String {
        replacements.reduce(minimal) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    if case .success(let spec) = parse(minimal) {
        check(spec.faceColor.r == 128 && spec.ear.r == 128 && spec.outline == nil && spec.pupil.r == 25,
              "colours default sensibly")
        check([spec.mouth.r, spec.mouth.g, spec.mouth.b] == [112, 42, 54], "a mouth nobody chose a colour for is wine red")
    } else {
        check(false, "parses a minimal skin")
    }
    if case .success(let spec) = parse(minimal) { check(spec.huntTail == .sharp, "the hunting tail is sharp by default") }
    for (value, expected) in [(#""sharp""#, SkinSpec.HuntTail.sharp), (#""gentle""#, .gentle), (#""wiggly""#, .sharp), ("3", .sharp)] {
        let text = minimal.replacingOccurrences(of: #""body""#, with: #""huntTail": \#(value), "body""#)
        if case .success(let spec) = parse(text) {
            check(spec.huntTail == expected, "huntTail \(value) reads as \(expected)")
        } else {
            check(false, "huntTail \(value) is not an error: \(error(text))")
        }
    }
    if case .success(let spec) = parse(edit([("shorthair", "longhair"), (#""body""#, #""ears": "folded", "body""#)])) {
        check(spec.ears == .plain, "a longhair with folded ears is drawn with plain ones")
    } else {
        check(false, "a longhair with folded ears is not an error")
    }
    if case .success(let spec) = parse(edit([(#""body""#, #""ears": "folded", "body""#)])) {
        check(spec.ears == .folded, "a shorthair keeps its folded ears")
    }
    for skin in Skin.menuOrder { _ = BuiltinSkins.spec(skin) }
    check(BuiltinSkins.spec(.ragdollMix).marks.count == 11 && BuiltinSkins.spec(.ragdoll).marks.count == 12
          && BuiltinSkins.spec(.orangeTabby).tailBands.count == 5,
          "built-in skins load with their marks")
    let mouths = Skin.menuOrder.map { BuiltinSkins.spec($0).mouth }
    check(mouths.allSatisfy { [$0.r, $0.g, $0.b] == [112, 42, 54] }, "every built-in cat has the same mouth, wine red")

    check(error(edit([("\"coat\": \"#808080\", ", "")])).contains("palette.coat: required"), "coat is required")
    check(error(edit([("#808080", "grey")])).contains("palette.coat: expected a colour"), "bad colours are named")
    check(error(edit([("\"formatVersion\": 1", "\"formatVersion\": 2")])).contains("newer meltycat"), "future versions")
    check(error(edit([("shorthair", "sphynx")])).contains("body: unknown value"), "unknown body")
    check(error("[1, 2]").contains("JSON object") && error("{nope").contains("not valid JSON"), "not an object")
    check(error(edit([("\"name\": \"Test\"", "\"name\": \"  \"")])).contains("name: required"), "blank names")
    check((try? parse(minimal).get())?.missingFrontPaws.isEmpty == true, "front paws are all there by default")
    if case .success(let spec) = parse(edit([("\"body\"", "\"missingFrontPaws\": [\"right\"], \"body\"")])) {
        check(spec.missingFrontPaws == [.right], "parses a missing front paw")
    } else {
        check(false, "parses a missing front paw")
    }
    check(error(edit([("\"body\"", "\"missingFrontPaws\": [\"left\", \"middle\"], \"body\"")])).contains("missingFrontPaws[1]"),
          "names a bad paw side")
    check(error(edit([("\"body\"", "\"missingFrontPaws\": \"right\", \"body\"")])).contains("missingFrontPaws: must be an array"),
          "missing paws must be a list")
    if case .success(let spec) = parse(edit([("\"body\"", "\"sparkles\": 3, \"eyeShine\": 7, \"body\"")])) {
        check(spec.eyeShine == 1, "unknown fields are ignored and numbers clamped")
    } else {
        check(false, "unknown fields are ignored")
    }

    func withMark(_ mark: String) -> String {
        edit([("\"palette\"", "\"marks\": [\(mark)], \"palette\"")])
    }
    let blaze = ##"{"part": "head", "space": "head", "color": "#FFFFFF", "path": "M 0 -10 L 4 0 L -4 0 Z"}"##
    if case .success(let spec) = parse(withMark(blaze)) {
        check(spec.marks.first?.path == [.move(CGPoint(x: 0, y: -10)), .line(CGPoint(x: 4, y: 0)),
                                         .line(CGPoint(x: -4, y: 0)), .close], "parses a head mark")
    } else {
        check(false, "parses a head mark: \(error(withMark(blaze)))")
    }
    check(error(withMark(blaze.replacingOccurrences(of: "M 0 -10", with: "M 0 -10 A 1 1 0 0 1 2 2"))).contains("unsupported command \"A\""),
          "arcs are rejected by name")
    check(error(withMark(blaze.replacingOccurrences(of: "\"head\", \"color\"", with: "\"tail\", \"color\""))).contains("takes space"),
          "parts only take their spaces")
    check(error(withMark(blaze.replacingOccurrences(of: "\"part\": \"head\", \"space\": \"head\"",
                                                    with: "\"part\": \"tail\", \"space\": \"tail\""))).contains("only on longhair"),
          "shorthair bodies have no plume")
    check(error(withMark(blaze.replacingOccurrences(of: "}", with: ##", "braced": "M 0 -10 L 4 0 Z"}"##))).contains("same commands"),
          "morph targets must match the path")
    check(error(withMark(blaze.replacingOccurrences(of: "\"color\": \"#FFFFFF\", ", with: ""))).contains("color: required"),
          "marks need a colour")

    let relative = try? SkinSpec.parsePath("m 1 2 3 4 h 5 v -6 c 1 1 2 2 3 3 q 1 0 2 1 z", at: "p")
    check(relative == [.move(CGPoint(x: 1, y: 2)), .line(CGPoint(x: 4, y: 6)), .line(CGPoint(x: 9, y: 6)),
                       .line(CGPoint(x: 9, y: 0)), .cubic(CGPoint(x: 10, y: 1), CGPoint(x: 11, y: 2), CGPoint(x: 12, y: 3)),
                       .quad(CGPoint(x: 13, y: 3), CGPoint(x: 14, y: 4)), .close],
          "relative commands, implicit lines, H and V, got \(String(describing: relative))")
    check((try? SkinSpec.parsePath("M1e1,-2.5L.5-1-1-1", at: "p")) == [.move(CGPoint(x: 10, y: -2.5)),
                                                                     .line(CGPoint(x: 0.5, y: -1)),
                                                                     .line(CGPoint(x: -1, y: -1))],
          "compact number syntax")
}


do {
    for language in Language.all {
        let text = language.skinText
        let all = [text.changeSkin, text.dropHint, text.chooseFile, text.paste, text.copyGuide, text.guideCopied,
                   text.delete, text.imported, text.importFailed, text.custom]
        check(all.allSatisfy { !$0.isEmpty }, "\(language.setting) has every skin window string")
        check(!all.joined().lowercased().contains("coat"), "\(language.setting) calls them skins, not coats")
    }
    for language in Language.all {
        let text = language.poofText
        check(language.setting == "en" || text.title != Language(setting: "en")!.poofText.title,
              "\(language.setting) has its own poof strings")
        check(text.modes.count == PoofMode.allCases.count && !text.modes.contains(where: \.isEmpty),
              "\(language.setting) names every poof mode")
    }
    for language in Language.all {
        let text = language.updateText
        let all = [text.checkNow, text.automatically, text.available("9.9.9"), text.upToDate("9.9.9"),
                   text.newer("9.9.9", "1.1.1"), text.failed, text.download, text.later, text.ok]
        check(all.allSatisfy { !$0.isEmpty }, "\(language.setting) has every update string")
        check(text.available("9.9.9").contains("9.9.9") && text.upToDate("9.9.9").contains("9.9.9")
              && text.newer("9.9.9", "1.1.1").contains("9.9.9") && text.newer("9.9.9", "1.1.1").contains("1.1.1"),
              "\(language.setting) update strings show the versions")
        check(language.setting == "en" || text.checkNow != Language(setting: "en")!.updateText.checkNow,
              "\(language.setting) has its own update strings")
    }
    for language in Language.all {
        let text = language.musicText
        let chinese = language.setting.hasPrefix("zh")
        check(!text.nodAlong.contains("Spotify") && text.players.contains("Spotify")
              && (!chinese || (text.players.contains("QQ") && (text.players.contains("网易云") || text.players.contains("網易雲"))))
              && !text.cantHear.contains("Spotify") && text.cantHear.hasSuffix("…"),
              "\(language.setting) says music in the item, the players underneath, and opens settings from the note")
        check(language.setting == "en" || text.nodAlong != Language(setting: "en")!.musicText.nodAlong,
              "\(language.setting) has its own music strings")
        check(!text.nodAlong.contains("(") && !text.nodAlong.contains("（"), "\(language.setting) music item is no longer a test")
    }
    check(Ambience(rawValue: "none") == Ambience.none && Ambience(rawValue: "snow") == .snow, "ambience: the names the settings keep")
    check(Language(setting: "zh-CN")!.ambienceText.title == "氛围" && Language(setting: "en")!.ambienceText.title == "Ambience",
          "ambience: called what it is called")
    let zh = Language(setting: "zh-CN")!.ambienceText, en = Language(setting: "en")!.ambienceText
    check(zh.named(zh.snow, zh.always) == "下雪（一直）" && en.named(en.snow, en.always) == "Snow (Always)", "ambience: what, and when in brackets")
    for language in Language.all {
        let text = language.ambienceText
        check(!text.title.isEmpty && !text.snow.isEmpty, "\(language.setting) has every ambience string")
        check(!text.asleep.isEmpty && !text.always.isEmpty && text.asleep != text.always, "\(language.setting) says when")
        check(language.setting == "en" || text.snow != Language(setting: "en")!.ambienceText.snow,
              "\(language.setting) has its own ambience strings")
    }
    for language in Language.all {
        let text = language.skinText, en = Language(setting: "en")!.skinText
        check(!text.skinsPage.isEmpty && text.accessoryFile.contains("meltycat.app"),
              "\(language.setting) links to the Skins page and sends accessories there")
        check(language.setting == "en" || (text.skinsPage != en.skinsPage && text.accessoryFile != en.accessoryFile),
              "\(language.setting) has its own Skins page strings")
        let login = language.loginText, enLogin = Language(setting: "en")!.loginText
        check(!login.openAtLogin.isEmpty && !login.moveFirst.isEmpty, "\(language.setting) has the login item strings")
        check(language.setting == "en" || (login.openAtLogin != enLogin.openAtLogin && login.moveFirst != enLogin.moveFirst),
              "\(language.setting) has its own login item strings")
    }
    check(Language(setting: "zh-CN")!.skinsPageURL.absoluteString == "https://meltycat.app/zh/skins/"
          && Language(setting: "zh-TW")!.skinsPageURL.absoluteString == "https://meltycat.app/zh/skins/"
          && Language(setting: "ja")!.skinsPageURL.absoluteString == "https://meltycat.app/skins/",
          "the Skins page opens in Chinese for Chinese, in English otherwise")
    check(Language(setting: "zh-CN")?.skinText.title == "皮肤" && Language(setting: "en")?.skinText.title == "Skin",
          "the cats have one item of their own in the menu")
    check(Language.all.allSatisfy { $0.skinText.changeSkin.lowercased().contains($0.skinText.title.lowercased()) },
          "it is the word that Change Skin uses")
    check(Language(setting: "zh-CN")?.skinText.changeSkin == "换皮肤…", "Chinese menu item")
    check(Language(setting: "en")?.skinText.changeSkin == "Change Skin…", "English menu item")
}


do {
    // The guide's complete example must import, and its braced path must follow the formula the guide gives.
    let guide = (try? String(contentsOf: BuiltinSkins.directory!.appendingPathComponent("AI-GUIDE.md"), encoding: .utf8)) ?? ""
    let section = guide.components(separatedBy: "## Complete minimal example").last ?? ""
    let json = section.components(separatedBy: "```json").dropFirst().first?.components(separatedBy: "```").first ?? ""
    do {
        let spec = try SkinSpec.parse(Data(json.utf8))
        let bib = spec.marks[1]
        let lifted = bib.path.map { command in
            command.with(command.points.map { p in
                let clamp = { (v: CGFloat) in min(max(v, 0), 1) }
                return CGPoint(x: p.x, y: p.y - 23 * clamp((129 - p.x) / 59) * clamp((79 - p.y) / 40))
            })
        }
        let matches = zip(lifted, bib.braced ?? []).allSatisfy { a, b in
            zip(a.points, b.points).allSatisfy { abs($0.x - $1.x) < 0.06 && abs($0.y - $1.y) < 0.06 }
        }
        check(matches && bib.braced?.count == lifted.count, "the guide's braced example follows its formula")
    } catch {
        check(false, "the guide's complete example imports: \(error)")
    }
    // The eye layer example is one layer of a skin's eyeLayers.
    let eyes = guide.components(separatedBy: "## Eyes").dropFirst().first ?? ""
    let layer = eyes.components(separatedBy: "```json").dropFirst().first?.components(separatedBy: "```").first ?? ""
    let eyeSkin = ##"{"formatVersion": 1, "name": "T", "body": "shorthair", "palette": {"coat": "#202020", "iris": "#00FF00"}, "eyeLayers": ["##
        + layer + "]}"
    check((try? SkinSpec.parse(Data(eyeSkin.utf8)))?.eyeLayers.first?.over == true, "the guide's eye layer example imports")
}


do {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("meltycat-tests-\(UUID().uuidString)")
    CustomSkins.directory = folder
    defer { try? FileManager.default.removeItem(at: folder) }
    let valid = Data(##"{"formatVersion": 1, "name": "Mochi", "body": "longhair", "palette": {"coat": "#EEEEEE", "iris": "#88AAFF"}}"##.utf8)
    check((try? CustomSkins.save(Data("{}".utf8))) == nil && CustomSkins.all().isEmpty, "invalid skins are not saved")
    if let saved = try? CustomSkins.save(valid) {
        check(CustomSkins.all().map(\.spec.name) == ["Mochi"] && CustomSkins.spec(saved.id)?.isLonghair == true,
              "saved skins are listed and load")
        check(SkinChoice(setting: SkinChoice.custom(saved.id).setting) == .custom(saved.id)
              && SkinChoice(setting: "ragdoll") == .builtin(.ragdoll), "skin choices round-trip through settings")
        CustomSkins.delete(saved.id)
        check(CustomSkins.all().isEmpty, "deleted skins are gone")
    } else {
        check(false, "saves a valid skin")
    }
}

do {
    // A three-legged cat: a missing front paw stays tucked in every pose. The cat's right paw is the far one, drawn
    // on the viewer's left; its left paw is the near one.
    let black = BuiltinSkins.spec(.black)
    var noRight = black; noRight.missingFrontPaws = [.right]
    var noLeft = black; noLeft.missingFrontPaws = [.left]
    var lookDown = Pose.awake; lookDown.cursor = CGPoint(x: -60, y: 120)
    let braced = goldenPoses().first { $0.name == "braced" }!.pose
    for (name, pose) in [("awake", lookDown), ("braced", braced)] {
        var farTucked = pose; farTucked.pawTuckLeft = 1
        var nearTucked = pose; nearTucked.pawTuckRight = 1
        check(render(pose, spec: noRight) == render(farTucked, spec: black), "a missing right paw stays tucked (\(name))")
        check(render(pose, spec: noLeft) == render(nearTucked, spec: black), "a missing left paw stays tucked (\(name))")
        check(render(pose, spec: noRight) != render(pose, spec: black), "a missing paw changes the drawing (\(name))")
    }
    let farPaw = CGPoint(x: 71, y: 84)
    let headroom = CGFloat(CatGeometry.topPadding)
    check(CatRenderer.hitsPettingArea(farPaw, lookDown, spec: black, headroom: headroom), "the far paw is pettable")
    check(!CatRenderer.hitsPettingArea(farPaw, lookDown, spec: noRight, headroom: headroom), "a missing paw is not")
}

poofTests()
previewPresenceTests()
updateTests()
guestTests()
curlTests()
dozeTests()
encounterTests(URL(fileURLWithPath: CommandLine.arguments[3]))
scriptedTests()
renderCacheTests()
ambientRedrawTests()
grooveTests()
encounterFileTests(URL(fileURLWithPath: CommandLine.arguments[3]))
catLifeEncounterTests(URL(fileURLWithPath: CommandLine.arguments[3]))
usageTextTests(resources: URL(fileURLWithPath: CommandLine.arguments[2]).deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("Resources"))
musicLifeTests(URL(fileURLWithPath: CommandLine.arguments[3]))
domeTests()
accessoryTests()
eyeTests()
styleTests()
sharedStyleTests()
musicPlayersTests()
catSizeTests()
wardrobeChoicesTests()
cardboardTests(URL(fileURLWithPath: CommandLine.arguments[3]))
stageOpeningTests()
snowTests()
alwaysSnowTests()
carriedSnowTests(URL(fileURLWithPath: CommandLine.arguments[1]))
seamSnowTests(URL(fileURLWithPath: CommandLine.arguments[1]))
cheekSnowTests(URL(fileURLWithPath: CommandLine.arguments[1]))
snowPictureTests(URL(fileURLWithPath: CommandLine.arguments[1]))
farReachingSnowTests()
snowEndTests()
smallHeapSnowTests()
hoodSnowTests()
heldGuestTests(URL(fileURLWithPath: CommandLine.arguments[3]))
shakeOffTests()
snowPileTests()
snowBobbleTests()
snowContactTests()
earSnowTests()
ledgeTests()
perchSnowTests()
shownSnowTests()
coatPictureTests()
coverHookTests()
flakeTests()
brushTests()
brushReplayTests(URL(fileURLWithPath: CommandLine.arguments[3]).deletingLastPathComponent().appendingPathComponent("ambience"))
shelfFileTests(URL(fileURLWithPath: CommandLine.arguments[3]).deletingLastPathComponent().appendingPathComponent("perches"))
shelfSnowTests(URL(fileURLWithPath: CommandLine.arguments[3]).deletingLastPathComponent().appendingPathComponent("perches"))
shelfPlaceTests()
shelfLibraryTests()

print(failures == 0 ? "OK" : "\(failures) failure(s)")
exit(failures == 0 ? 0 : 1)
