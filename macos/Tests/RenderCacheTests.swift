import CoreGraphics
import Foundation

// The cat drawn through its cached body and head must look as drawn directly, at the screen's pixel scale and at
// any sub-pixel offset, and must reuse the cached parts while only the tail, Zs or hearts change. A part is kept as a
// picture only once it shows the same thing two frames running; while it changes every frame it is drawn directly.
func renderCacheTests() {
    let pixelScale: CGFloat = 2
    let offset = CGPoint(x: 37.3, y: 21.7)
    let catOrigin = CGPoint(x: 37.3, y: 21.7 + CGFloat(CatGeometry.topPadding) * 2)
    let width = Int((CGFloat(CatGeometry.width) * pixelScale + 80).rounded())
    let height = Int((CGFloat(CatGeometry.height + CatGeometry.topPadding) * pixelScale + 80).rounded())
    let headroom = CGFloat(CatGeometry.topPadding)

    func frame(_ draw: (CGContext) -> Void) -> [UInt8] {
        let g = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        g.translateBy(x: 0, y: CGFloat(height))
        g.scaleBy(x: 1, y: -1)
        g.translateBy(x: offset.x, y: offset.y + headroom * pixelScale)
        g.scaleBy(x: pixelScale, y: pixelScale)
        draw(g)
        return Array(UnsafeBufferPointer(start: g.data!.assumingMemoryBound(to: UInt8.self), count: width * height * 4))
    }

    var d = Driver(seed: 47)
    var poses: [Pose] = d.still(2)
    poses += d.jiggle(3)
    poses += d.still(8)
    poses += d.stroke(4)
    poses += d.still(3)
    poses += d.shake(2)
    poses += d.still(40)
    let sampled = poses.enumerated().filter { $0.offset % 23 == 0 }.map(\.element)

    for skin in [Skin.black, .liHua, .ragdoll] {
        let spec = BuiltinSkins.spec(skin)
        let cache = CatRenderer.Layers(pixelScale: pixelScale, offset: catOrigin)
        var worst = 0, differing = 0
        for pose in sampled {
            let direct = frame { CatRenderer.draw(in: $0, pose: pose, spec: spec, headroom: headroom) }
            let cached = frame { CatRenderer.draw(in: $0, pose: pose, spec: spec, headroom: headroom, layers: cache) }
            for i in direct.indices {
                let diff = abs(Int(direct[i]) - Int(cached[i]))
                worst = max(worst, diff)
                if diff > 2 { differing += 1 }
            }
        }
        check(worst <= 6 && differing < 4 * sampled.count,
              "cache: \(skin) looks as drawn directly (worst \(worst), \(differing) channels over 2 in \(sampled.count) frames)")
    }

    let spec = BuiltinSkins.spec(.liHua)
    let cache = CatRenderer.Layers(pixelScale: pixelScale, offset: catOrigin)
    var dozing = Driver(seed: 53)
    var still = dozing.still(12).last!
    let redraws = { (cache.renders.body + cache.direct.body, cache.renders.head + cache.direct.head) }
    _ = frame { CatRenderer.draw(in: $0, pose: still, spec: spec, headroom: headroom, layers: cache) }
    check(cache.renders == (0, 0) && cache.direct == (1, 1), "cache: a first frame is drawn directly, kept by nothing")
    _ = frame { CatRenderer.draw(in: $0, pose: still, spec: spec, headroom: headroom, layers: cache) }
    check(cache.renders == (1, 1) && cache.direct == (1, 1), "cache: the same frame again is kept")
    let renders = cache.renders, drawn = redraws()
    for phase in 0..<10 {
        still.tailWave = 0.5
        still.tailWavePhase = CGFloat(phase) * 0.3
        still.dreamCount = phase % 3
        still.dreamAge = CGFloat(phase) * 0.1
        _ = frame { CatRenderer.draw(in: $0, pose: still, spec: spec, headroom: headroom, layers: cache) }
    }
    check(cache.renders == renders && redraws() == drawn, "cache: a swaying tail and floating Zs redraw neither body nor head")
    still.eyeOpen = 0.6
    _ = frame { CatRenderer.draw(in: $0, pose: still, spec: spec, headroom: headroom, layers: cache) }
    check(redraws().1 == drawn.1 + 1 && redraws().0 == drawn.0, "cache: opening the eyes redraws the head alone")
    check(cache.renders == renders, "cache: a head seen once is drawn directly, not kept")
    still.brace = 0.5
    _ = frame { CatRenderer.draw(in: $0, pose: still, spec: spec, headroom: headroom, layers: cache) }
    check(redraws().0 == drawn.0 + 1, "cache: bracing redraws the body")

    // Following the pointer changes the head every frame and rising changes both: nothing is kept that is used once.
    var pointer = Driver(seed: 59)
    var follow = pointer.still(2).last!
    let moving = CatRenderer.Layers(pixelScale: pixelScale, offset: catOrigin)
    for step in 0..<10 {
        follow.cursor = CGPoint(x: 20 + CGFloat(step) * 9, y: 40 + CGFloat(step) * 3)
        follow.brace = CGFloat(step) / 9
        _ = frame { CatRenderer.draw(in: $0, pose: follow, spec: spec, headroom: headroom, layers: moving) }
    }
    check(moving.renders == (0, 0) && moving.direct == (10, 10), "cache: a cat that changes every frame is drawn directly (\(moving.renders), \(moving.direct))")

    // Nodding to music moves and turns the head as a whole, so the cached head is moved, not redrawn.
    var awake = Driver(seed: 61)
    var grooving = awake.still(2).last!
    let groovy = CatRenderer.Layers(pixelScale: pixelScale, offset: catOrigin)
    // Nodding from the first frame: drawn directly, the head still nods.
    var first = grooving
    first.grooveNod = 0.8; first.grooveTilt = -0.6
    let nodDirect = frame { CatRenderer.draw(in: $0, pose: first, spec: spec, headroom: headroom) }
    let nodFirst = frame { CatRenderer.draw(in: $0, pose: first, spec: spec, headroom: headroom, layers: groovy) }
    check(groovy.direct.head == 1 && zip(nodDirect, nodFirst).allSatisfy { abs(Int($0) - Int($1)) <= 6 },
          "cache: a nodding head drawn directly nods as it does without the cache")
    _ = frame { CatRenderer.draw(in: $0, pose: grooving, spec: spec, headroom: headroom, layers: groovy) }
    let before = groovy.renders
    var worst = 0, over = 0, channels = 0
    for step in 0..<12 {
        grooving.grooveNod = sin(CGFloat(step) * 0.7)
        grooving.grooveTilt = cos(CGFloat(step) * 0.5)
        let direct = frame { CatRenderer.draw(in: $0, pose: grooving, spec: spec, headroom: headroom) }
        let cached = frame { CatRenderer.draw(in: $0, pose: grooving, spec: spec, headroom: headroom, layers: groovy) }
        for i in direct.indices {
            let diff = abs(Int(direct[i]) - Int(cached[i]))
            worst = max(worst, diff)
            if diff > 32 { over += 1 }
        }
        channels += direct.count
    }
    check(groovy.renders == before, "cache: nodding and swaying to music redraw neither body nor head")
    check(groovy.movedArea > 0 && groovy.movedArea * 3 < groovy.layerArea,
          "cache: a moving head turns only the head's own pixels (\(groovy.movedArea) of \(groovy.layerArea))")
    print("cache: grooving head moved vs drawn directly: worst \(worst), \(over) channels over 32")
    check(over * 1000 < channels, "cache: a moved head looks as drawn directly (\(over) of \(channels) channels over 32)")
}

