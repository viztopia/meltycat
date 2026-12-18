import CoreGraphics

// Draws the cardboard visit around the cat, from encounters/cardboard/reference/art.js. The lid and back wall go behind
// the cat; the front panel, its holes, the paper cats, flecks and the fang tips go in front. Cat-local units, y down.
enum CardboardRenderer {
    private typealias S = CardboardScore
    private static func color(_ hex: String) -> CGColor {
        let v = UInt64(hex.dropFirst(), radix: 16)!
        let rgba = hex.count == 9 ? v : v << 8 | 0xFF
        return CGColor(srgbRed: CGFloat(rgba >> 24 & 0xFF) / 255, green: CGFloat(rgba >> 16 & 0xFF) / 255,
                       blue: CGFloat(rgba >> 8 & 0xFF) / 255, alpha: CGFloat(rgba & 0xFF) / 255)
    }
    private static let paper = color("#EDBC7E"), ink = color("#6D442E"), deep = color("#442D26"), shadow = color("#A25E38")
    private static let inside = color("#9F6034"), fold = color("#C67B44"), card = color("#DEA262"), cream = color("#FFE9B9")
    private static let gum = color("#DC5736")

    private static func line(_ g: CGContext, _ p: [CGFloat], _ stroke: CGColor?, _ width: CGFloat = 0.8,
                             fill: CGColor? = nil, close: Bool = false) {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: p[0], y: p[1]))
        for i in stride(from: 2, to: p.count, by: 2) { path.addLine(to: CGPoint(x: p[i], y: p[i + 1])) }
        if close { path.closeSubpath() }
        if let fill {
            g.addPath(path)
            g.setFillColor(fill)
            g.fillPath()
        }
        if let stroke, width > 0 {
            g.addPath(path)
            g.setStrokeColor(stroke)
            g.setLineWidth(width)
            g.strokePath()
        }
    }

    private static func poly(_ g: CGContext, _ p: [CGFloat], _ fill: CGColor?, _ stroke: CGColor? = ink,
                             _ width: CGFloat = 0.86) {
        line(g, p, stroke, width, fill: fill, close: true)
    }

    private static func roundRect(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat,
                                  _ fill: CGColor?, _ stroke: CGColor? = nil, _ width: CGFloat = 0.8) {
        let path = CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r,
                          transform: nil)
        if let fill {
            g.addPath(path)
            g.setFillColor(fill)
            g.fillPath()
        }
        if let stroke {
            g.addPath(path)
            g.setStrokeColor(stroke)
            g.setLineWidth(width)
            g.strokePath()
        }
    }

    private static func dot(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ fill: CGColor,
                            rotation: CGFloat = 0) {
        let rx = max(0.006, rx), ry = max(0.006, ry)
        g.saveGState()
        g.translateBy(x: x, y: y)
        g.rotate(by: rotation)
        g.setFillColor(fill)
        g.fillEllipse(in: CGRect(x: -rx, y: -ry, width: 2 * rx, height: 2 * ry))
        g.restoreGState()
    }

    private static func curve(_ g: CGContext, _ p: [CGFloat], _ stroke: CGColor, _ width: CGFloat) {
        g.beginPath()
        g.move(to: CGPoint(x: p[0], y: p[1]))
        for i in stride(from: 2, to: p.count, by: 6) {
            g.addCurve(to: CGPoint(x: p[i + 4], y: p[i + 5]), control1: CGPoint(x: p[i], y: p[i + 1]),
                       control2: CGPoint(x: p[i + 2], y: p[i + 3]))
        }
        g.setStrokeColor(stroke)
        g.setLineWidth(width)
        g.strokePath()
    }

    private static func placeBox(_ g: CGContext, _ b: S.Box) {
        g.translateBy(x: b.x, y: S.base + b.y)
        g.rotate(by: S.rad(b.a))
        g.translateBy(x: 0, y: -S.base)
    }

    // MARK: Behind the cat

    // Draws `body` at the scene's fade, as one layer so overlapping parts don't show through each other.
    private static func faded(_ g: CGContext, _ d: CardboardScene, _ body: () -> Void) {
        if d.alpha <= 0 { return }
        if d.alpha >= 1 { return body() }
        g.saveGState()
        g.setAlpha(d.alpha)
        g.beginTransparencyLayer(auxiliaryInfo: nil)
        body()
        g.endTransparencyLayer()
        g.restoreGState()
    }

    static func drawBack(in g: CGContext, _ d: CardboardScene) { faded(g, d) { back(g, d) } }
    static func drawFront(in g: CGContext, _ d: CardboardScene) { faded(g, d) { front(g, d) } }
    static func drawChip(in g: CGContext, _ d: CardboardScene) { faded(g, d) { chip(g, d) } }

    private static func back(_ g: CGContext, _ d: CardboardScene) {
        let b = d.box, p = d.plan, t = d.t
        let extra = b.extra
        let L = { (x: CGFloat) in x - extra }
        if b.x < -210 { return }
        g.setLineJoin(.round)
        g.setLineCap(.round)
        g.saveGState()
        g.setAlpha(0.18 * (1 - S.clamp(-b.y / 13)))
        dot(g, b.x - extra / 2, 72.5, 46 + extra / 2, 1.54, color("#46301E"))
        g.restoreGState()
        g.saveGState()
        placeBox(g, b)
        let open = b.flap
        let folded = S.gate(t, p.stop + 0.01, p.stop + 0.54, p.fold + 0.76, p.close - 0.20)
        let flapY = 37 - 17.5 * open * (1 - 0.995 * folded) + 2.2 * b.recoil
        let flapX = 38.8 + 5.8 * open * (1 - folded)
        let rim = S.rim
        // Back wall and an untucked lid. Warm foil tape never changes width.
        poly(g, [L(-43), rim, L(-38.8), 36.7, 38.8, 36.7, 43, rim, 43, rim + 7, L(-43), rim + 7], inside, ink, 1)
        poly(g, [L(-38.8), 36.7, L(-flapX), flapY, flapX, flapY, 38.8, 36.7], card, ink, 1.03)
        if open > 0.15 {
            g.saveGState()
            g.setAlpha(S.clamp((open - 0.15) / 0.48) * (1 - folded))
            poly(g, [-8.2, 36.43, -8.9, flapY + 0.31, 2.9, flapY + 0.31, 3.6, 36.43], color("#C17A44"), nil)
            line(g, [L(-37.8), 36.1, 38.8, 36.1], shadow, 0.75)
            line(g, [L(-flapX) + 1.4, flapY + 1, flapX - 1.8, flapY + 1], cream, 0.72)
            let lines = 29 + Int((extra / 3).rounded())
            for i in 0..<lines {
                let x = L(-flapX) + 3 + CGFloat(i) * (flapX * 2 - 6 + extra) / CGFloat(lines - 1)
                line(g, [x, flapY + 0.29, x + 0.67, flapY + 1.1], inside, 0.36)
            }
            line(g, [-32, 32.6, -25, 32.6], color("#9D593169"), 0.72)
            g.restoreGState()
        }
        // Only the far end has a wall and a lid wing: the end by the cat is open, so its head can go in.
        for side: CGFloat in [-1] {
            g.saveGState()
            if side == -1 && extra != 0 { g.translateBy(x: -extra, y: 0) }
            g.scaleBy(x: side, y: 1)
            poly(g, [38.8, 36.7, 43, rim, 43, 70, 38.8, 62], fold, ink, 0.86)
            let w = ((17 - 2.25 * b.wing * b.wing) * open + 1.42 * b.recoil) * (side == -1 ? b.leftWing : 1)
            let a = (side == -1 ? 6 : 4) * open + 4 * b.recoil + 13 * b.wing
            poly(g, [38.8, 36.7, 38.8 + w, 36.7 + a, 43 + w, rim + a - 1.4, 43, rim], paper, ink, 0.98)
            if w > 6.5 {
                line(g, [40.4, 38.9, 38.16 + w, 38.25 + a], cream, 0.69)
                line(g, [38.05 + w, 37.14 + a, 41.60 + w, rim + a - 2.09], shadow, 0.56)
            }
            g.restoreGState()
        }
        if open < 0.997 {
            let h = (1 - open) * 11.4
            let y = rim - h
            poly(g, [L(-43), rim, L(-43) + 4.1 * (1 - open), y, 43 - 4.1 * (1 - open), y, 43, rim], paper, ink, 1)
            line(g, [L(-40.5), y + 0.56 * h, 40.5, y + 0.56 * h], fold, 0.67)
            poly(g, [-8.4, rim, -8.56, y, 3.12, y, 3.49, rim], color("#E96A46"), nil)
            line(g, [-7.2, y + 0.6, -6.96, rim - 0.65], color("#FBA378"), 0.66)
        }
        g.restoreGState()
    }

    // MARK: In front of the cat

    private static func label(_ g: CGContext, extra: CGFloat) {
        // Off-centre adhesive and an unbranded address slip.
        poly(g, [-8.4, 58.7, 3.7, 58.7, 3.7, 70.9, 2.1, 70, 1.2, 70.84, -0.18, 69.7, -1.81, 70.8, -3.1, 69.8, -4.61, 70.6,
                 -6.2, 69.88, -8.4, 70.6], gum, nil)
        line(g, [-7.23, 59.7, -7.3, 68.9], color("#F78658"), 0.57)
        g.saveGState()
        g.translateBy(x: 26.1, y: 65.2)
        g.rotate(by: -0.053)
        roundRect(g, -12, -4.27, 24, 8.42, 0.69, color("#FFF0CB"), color("#B9804C"), 0.59)
        for (x, w) in [(-9.95, 1.02), (-7.99, 0.45), (-6.39, 0.82), (-4.74, 1.43), (-2.87, 0.58), (-1.42, 0.77), (0.13, 1.17)]
            as [(CGFloat, CGFloat)] {
            line(g, [x, -2.48, x, 2.04], color("#5F4B39"), w)
        }
        line(g, [3.9, -1.62, 9.59, -1.62], shadow, 0.8)
        line(g, [3.9, 0.19, 8.6, 0.19], shadow, 0.65)
        line(g, [3.9, 2.18, 7, 2.18], shadow, 0.65)
        g.restoreGState()
        g.saveGState()
        if extra != 0 { g.translateBy(x: -extra, y: 0) }
        for x: CGFloat in [-36.1, -30.7] {
            line(g, [x, 67.89, x, 62.15], ink, 1.01)
            line(g, [x - 1.79, 64.03, x, 61.98, x + 1.79, 64.03], ink, 1.13)
        }
        line(g, [-38.5, 68.97, -28.43, 68.97], ink, 0.79)
        g.restoreGState()
    }

    private static func face(_ g: CGContext, _ d: CardboardScene) {
        let b = d.box, extra = b.extra, rim = S.rim, pitch = S.pitch
        let L = { (x: CGFloat) in x - extra }
        let top = { (i: Int) in rim + (i == b.column ? b.dent : 0) }
        var p: [CGFloat] = [L(-43), rim]
        let cells = Int((extra / pitch).rounded(.up))
        if cells > 0 {
            for i in -cells..<0 {
                p += [max(L(-40.5), CGFloat(i - 1) * pitch - pitch / 2 + 0.01), top(i), CGFloat(i - 1) * pitch + pitch / 2 - 0.01, top(i)]
            }
        }
        p += [max(L(-40.5), extra != 0 ? -40.49 : -40.5), top(0), -13.51, top(0), -13.49, top(1), 13.49, top(1), 13.51,
              top(2), 40.5, top(2), 43, rim, 43, 71.17, 42.17, 72, L(-42.17), 72, L(-43), 71.17]
        poly(g, p, card, ink, 1.13)
        roundRect(g, L(-42.42), 50.46, 84.83 + extra, 8.52, 0, color("#D79253"))
        if b.dent < 0.025 { line(g, [L(-42.08), 49.05, 42.38, 49.05], cream, 0.78) }
        line(g, [L(-42.43), 59.55, 42.43, 59.55], fold, 0.86)
        line(g, [L(-41.8), 70.8, 41.88, 70.8], color("#BA754389"), 0.65)
        label(g, extra: extra)
    }

    private static func pupil(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ a: CGFloat,
                              _ side: CGFloat, _ look: CGFloat, _ lighting: CGFloat = 0) {
        g.saveGState()
        defer { g.restoreGState() }
        g.translateBy(x: x, y: y)
        g.rotate(by: a * side)
        if h < 0.24 {
            curve(g, [-w, 0, -0.67, 0.55, 0.72, 0.55, w, 0], ink, 0.94)
            return
        }
        dot(g, 0.05, 0.74, w + 0.47, h + 0.1, cream)
        dot(g, 0, 0, w + 0.25, h, ink)
        dot(g, 0, -0.045, w, h * 0.91, deep)
        if lighting > 0.001 {
            g.saveGState()
            g.setAlpha(S.clamp(lighting))
            dot(g, 0.11 * side, 0, w * 0.76, h * 0.84, color("#FFE099"))
            dot(g, 0.12 * side + 0.67 * look, 0, w * 0.47, h * 0.76, color("#3B302A"))
            if h > 1.38 { dot(g, -0.25 + 0.53 * look, -0.68, 0.45, 0.47, color("#FFF8D6")) }
            g.restoreGState()
        }
    }

    private static func tear(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ side: CGFloat, _ amount: CGFloat) {
        g.saveGState()
        g.translateBy(x: x, y: y)
        g.rotate(by: -0.18 * side)
        g.scaleBy(x: amount, y: amount)
        poly(g, [-1.7, -1.03, -2.67, -1.97, -1.52, -1.7, -0.14, -2.5, 0.73, -1.87, 2.31, -2.21, 1.82, -0.77, 2.37, -0.04, 1.69,
                 1.1, 2.26, 2.01, 0.61, 1.89, -0.3, 2.42, -1.11, 1.75, -2.3, 2.03, -2.01, 0.32], fold, nil)
        g.restoreGState()
    }

    private static func mini(_ g: CGContext, _ d: CardboardScene, _ k: CardboardScene.Bit) {
        let p = d.plan, t = d.t, b = d.box, rim = S.rim
        let i = Int(k.i), f = k.f, rise = k.rise, x = k.x, y = k.y, tilt = k.tilt, gape = k.gape
        let hit = k.hit ?? p.bites[2 - i]
        let hole = S.s(t, hit - 0.016, hit + 0.061)
        let lean = f * rise, dent = b.column == i ? b.dent : 0
        let earL = rise * (k.lag ? 0.57 + 0.4 * S.s(t, k.q + 0.75, k.q + 1.23) : 1)
        let earR = rise * (k.lag ? 1 : i == 2 ? 0.87 : 1)
        let dark = S.clamp(rise * 1.7)
        let ty = y + dent, top = -3.64 - 3.1 * f, base = 7.38 - 0.23 * f - dent
        let baseWidth = 13.45 - 2.12 * f
        let lx = -baseWidth + 0.81 * f, rx = baseWidth - 0.91 * f
        let earHeight: CGFloat = 7.8
        let eyl = top - earHeight * earL, eyr = top - earHeight * earR
        let scuffed = S.gate(t, p.fold + 0.07, p.fold + 0.26, p.close + 0.16, p.close + 0.48)
        if rise > 0.01 && ty < rim - 1.5 {
            g.saveGState()
            g.beginPath()
            g.addRect(CGRect(x: x - 14, y: rim - 33, width: 28, height: 33.4))
            g.clip()
            poly(g, [x - 6.42, ty + 2.07, x + 6.4, ty + 2.07, x + 9.06, rim + 1.72, x - 9.06, rim + 1.72], fold, ink, 0.94)
            poly(g, [x - 4.82, ty + 3.17, x + 4.82, ty + 3.1, x + 4.03, rim + 1.24, x - 4.55, rim + 1.24], cream, nil)
            for side: CGFloat in [-1, 1] {
                let e = x + side * 6.51
                poly(g, [e - 2.42, ty + 4, e + 2.8, ty + 4, e + 2.8, rim + 1.34, e - 2.31, rim + 1.34], paper, ink, 0.63)
            }
            g.restoreGState()
        }
        g.saveGState()
        g.translateBy(x: x, y: ty)
        g.rotate(by: S.rad(tilt))
        // A bite pair stays on this panel all the way from the fresh puncture to the folded cat.
        let lh = S.mix(top, top + 0.97, lean), rh = S.mix(top, top + 0.97, lean)
        let fills = [color("#F4C987"), color("#EDB46B"), color("#EDBE7B")]
        let shape = [lx, eyl, -3.83, lh, 4.2, rh, rx, eyr, baseWidth, 2 + 2.55 * f, baseWidth - 3.87 * f, base, 1.05,
                     base + 0.19 * rise, -baseWidth + 3.82 * f, base, -baseWidth, 2 + 2.75 * f]
        poly(g, shape, fills[((i % 3) + 3) % 3], f < 0.05 ? color("#A86B3D") : ink, 0.58 + 0.44 * rise)
        if f < 0.965 {
            g.saveGState()
            g.setAlpha(S.clamp(1 - f * 1.05))
            line(g, [-13.13, top + 0.29, 13.13, top + 0.29], ink, 0.68)
            line(g, [-12.94, top + 1.08, 12.89, top + 1.08], cream, 0.64)
            var q: CGFloat = -12.5
            while q < 12.7 {
                line(g, [q, top + 0.08, q + 0.64, top + 1.09], shadow, 0.46)
                q += 2.4
            }
            if i != 0 {
                for j in 0..<3 { line(g, [-12.96, top + 1.97 + CGFloat(j) * 2.63, -12.96, top + 3.08 + CGFloat(j) * 2.63], ink, 0.52) }
            }
            g.restoreGState()
        }
        if f > 0.001 {
            g.saveGState()
            g.setAlpha(S.clamp(f * 1.5))
            for side: CGFloat in [-1, 1] {
                let ex = (side == -1 ? lx : rx) * side, ey = side == -1 ? eyl : eyr
                g.saveGState()
                g.scaleBy(x: side, y: 1)
                let e = S.clamp((top - ey) / 7.8)
                if e > 0.06 {
                    poly(g, [ex - 0.82, ey + 1.93 * e, 4.94, top + 0.94, ex - 0.61, top + 3.08 * e], color("#CA7241"), nil)
                    line(g, [ex - 0.85, ey + 1.66 * e, ex - 0.71, top + 2.91 * e], cream, 0.55)
                }
                poly(g, [baseWidth - 0.52, 1.49, baseWidth - 0.43, 2 + 2.55 * f, baseWidth - 4.1 * f, base - 0.33, 1.53, base - 0.42],
                     side == -1 ? color("#DFA164") : color("#D79A5D"), nil)
                line(g, [6.99, 2.38, 10.32, 1.82], color("#7F523B"), 0.69)
                line(g, [6.93, 3.88, 9.55, 4.24], color("#7F523B"), 0.66)
                g.restoreGState()
            }
            poly(g, [-5.73, 6.8, 0, 2.47, 5.72, 6.8, 0, 7.07], cream, nil)
            if i == 1 { poly(g, [-2.89, top + 0.85, 2.8, top + 0.85, 0.49, -1.5], color("#C67B43"), nil) }
            if i == 0 { poly(g, [lx + 0.41, top + 0.71, -3.9, top + 1.36, -9.94, -2.01], color("#B26F3E"), nil) }
            if i == 2 { poly(g, [5.91, top + 1.16, 10.3, top - 1.32, 10.34, top + 2.4], color("#B07546"), nil) }
            poly(g, [-1.24, 2.01, 1.25, 2.01, 0, 3.16], ink, nil)
            if gape > 0.04 {
                dot(g, 0, 5.03, 3.97, 2.04 * gape, deep)
                for side: CGFloat in [-1, 1] {
                    poly(g, [side * 1.55, 4.36, side * 3.45, 4.46, side * 2.59, 4.73 + 3.35 * gape], color("#FFFADE"), nil)
                }
            }
            g.restoreGState()
        }
        if hole > 0 {
            for side: CGFloat in [-1, 1] {
                let px = 4.8 * side, py = 0.02 * side
                if f == 0 { tear(g, px, py, side, hole * (1 - 0.43 * scuffed)) }
                pupil(g, px, py, hole * (1.48 + 1.13 * f), hole * (2.02 + 0.73 * f) * k.eye, 0.14 * (1 - f), side, k.right, dark)
            }
        }
        if rise > 0.02 {
            for side: CGFloat in [-1, 1] {
                g.saveGState()
                g.scaleBy(x: side, y: 1)
                g.setAlpha(S.clamp(rise * 2))
                line(g, [0.04, 3.11, 1.27, 3.84, 2.02, 3.53], ink, 0.48)
                g.restoreGState()
            }
        }
        g.restoreGState()
    }

    private static func nextFold(_ g: CGContext, _ k: CardboardScene.Bit) {
        if k.baby <= 0 { return }
        let v = k.babyFold, i = Int(k.i)
        g.saveGState()
        g.translateBy(x: S.pitch * CGFloat(i - 1), y: S.rim + 3.7 - 1.2 * v)
        g.rotate(by: S.rad(v * [-7, 5, -2][i]))
        if v > 0.001 {
            g.saveGState()
            g.setAlpha(S.clamp(v * 2.47))
            let top = -1.94 - v * 0.94, end = top - v * 3.38
            poly(g, [-6.08, end, -1.98, top, 1.79, top, 6.12, end, 5.79, 2.14, 3.51, 4.19, -3.77, 4.19, -5.75, 2.43],
                 color("#FAD394"), ink, 0.81)
            for side: CGFloat in [-1, 1] { poly(g, [side * 5.37, end + 1.27, side * 3.21, top + 0.32, side * 5.12, top + 1.11], fold, nil) }
            poly(g, [-0.91, 1.51, 0.91, 1.51, 0, 2.44], ink, nil)
            g.restoreGState()
        }
        for side: CGFloat in [-1, 1] {
            pupil(g, 2.63 * side, 0, (1.05 + 0.13 * v) * k.baby, (1.24 + 0.24 * v) * k.baby * (1 - k.babyBlink), 0.1, side,
                  0.05, v * 0.19)
        }
        g.restoreGState()
    }

    private static func littlePaws(_ g: CGContext, _ d: CardboardScene, _ k: CardboardScene.Bit) {
        let late: CGFloat = k.lag ? 0.47 : 0
        let w = S.gate(d.t, k.q + 0.23, k.q + 0.42, d.plan.fold + late, d.plan.fold + 0.21 + late)
        guard w.isFinite, w != 0 else { return }
        for side: CGFloat in [-1, 1] {
            g.saveGState()
            g.translateBy(x: k.x + side * 7.44, y: S.rim + 0.66 + side * k.tilt * 0.048)
            g.scaleBy(x: 1, y: w)
            poly(g, [-2.76, -1.9, -2.61, 1.72, -1.53, 2.78, 1.42, 2.78, 2.82, 1.38, 2.65, -1.9], cream, ink, 0.79)
            line(g, [-0.69, 1.49, -0.69, 2.47], fold, 0.55)
            line(g, [0.76, 1.49, 0.76, 2.47], fold, 0.55)
            g.restoreGState()
        }
    }

    private static func flecks(_ g: CGContext, _ z: CGFloat, _ x: CGFloat, _ y: CGFloat, _ scale: CGFloat, _ seed: Int,
                               _ amount: Int = 5) {
        if !(z >= 0 && z <= 0.86) { return }
        var random = S.Random(seed: UInt32(truncatingIfNeeded: seed + 213))
        g.saveGState()
        g.translateBy(x: x, y: y)
        g.scaleBy(x: scale, y: scale)
        for i in 0..<amount {
            let side: CGFloat = i % 2 == 0 ? 1 : -1
            let vx = side * (11 + random.next() * 51), vy = -36 - random.next() * 55
            let px = side * 4.7 + vx * z, py = vy * z + 158 * z * z
            let spin = side * (1 + random.next() * 14)
            let fadeStart = 0.37 + random.next() * 0.11
            let fade = 1 - S.s(z, fadeStart, 0.75 + random.next() * 0.10)
            let w = 0.7 + random.next() * 0.82
            g.saveGState()
            g.translateBy(x: px, y: py)
            g.rotate(by: spin * z)
            g.scaleBy(x: w, y: w * (0.46 + 0.44 * sin(z * 12 + CGFloat(i))))
            g.setAlpha(fade)
            poly(g, [-1.84, -0.46, 0.4, -1.19, 1.84, -0.47, 1.63, 0.82, -0.6, 1.04], i % 3 == 1 ? cream : color("#D89549"),
                 color("#885637"), 0.52)
            g.restoreGState()
        }
        g.restoreGState()
    }

    private static func tick(_ g: CGContext, _ x: CGFloat, _ y: CGFloat, _ weight: CGFloat, _ side: CGFloat = 1) {
        if weight <= 0 { return }
        g.saveGState()
        g.translateBy(x: x, y: y)
        g.scaleBy(x: side, y: 1)
        g.scaleBy(x: weight, y: weight)
        g.setAlpha(S.clamp(weight * 1.5))
        for j in 0..<2 {
            let a = -0.92 + 0.59 * CGFloat(j)
            line(g, [3 * cos(a), 3 * sin(a), 8.2 * cos(a), 8.2 * sin(a)], ink, 1.33)
        }
        g.restoreGState()
    }

    private static func front(_ g: CGContext, _ d: CardboardScene) {
        let t = d.t, p = d.plan, b = d.box, c = d.cat
        if b.x < -210 { return }
        g.setLineJoin(.round)
        g.setLineCap(.round)
        g.saveGState()
        placeBox(g, b)
        face(g, d)
        for k in d.bits { mini(g, d, k) }
        for k in d.bits { littlePaws(g, d, k) }
        if !d.six { for k in d.bits { nextFold(g, k) } }
        if b.flap < 0.99 {
            let a = S.clamp(1 - b.flap)
            poly(g, [-8.5, S.rim - 0.1, 3.6, S.rim - 0.1, 3.61, S.rim + 11.21 * a, -8.43, S.rim + 11.21 * a], gum, nil)
            line(g, [-7.25, S.rim + 0.37, -7.26, S.rim + 10.73 * a], color("#F78D63"), 0.7)
        }
        if !d.six {
            for k in d.bits {
                let i = Int(k.i)
                flecks(g, t - p.answerTime(i), S.pitch * CGFloat(i - 1), S.rim + 3.7, 0.43, 34 + i, 4)
            }
        }
        g.restoreGState()
        // Only the ivory tips are in front of the paper. The jaw itself stays behind the lip.
        if c.lock > 0.1 && c.pose.chatter > 0.13 {
            g.saveGState()
            g.setAlpha(c.pose.chatter)
            for set in c.fangs { poly(g, set.flatMap { [$0.x, $0.y] }, color("#FFF5D9"), color("#624432"), 0.32) }
            g.restoreGState()
        }
        let bumps = d.stockBumps
            ? p.bites.enumerated().map { CardboardScene.Bump(at: $1, x: 44.18, y: S.rim + 3.97, k: $0) } : d.bumps
        for h in bumps {
            let z = t - h.at
            flecks(g, z - 0.008, h.x, h.y, 1.03, p.seed + h.k * 29, 5)
            let kick = S.peak(z, -0.016, 0.064, 0.197)
            for side: CGFloat in [-1, 1] { tick(g, h.x - 0.18 + side * 10.1, h.y - 4.46, kick * 0.74, side) }
        }
    }

    // The chip that clings to the last fang, then flies off with a little spit. Drawn between the cat and the box front.
    private static func chip(_ g: CGContext, _ d: CardboardScene) {
        if d.noChip { return }
        let p = d.plan, t = d.t, c = d.cat
        let when = p.spitAt ?? p.wake + 3.61, z = p.spitAt == nil ? t - p.wake - 3.61 : t - p.spitAt!
        let amount = S.gate(t, p.free + 0.05, p.free + 0.23, p.spitAt == nil ? p.wake + 3.96 : when + 0.35,
                            p.spitAt == nil ? p.wake + 4.31 : when + 0.70)
        if amount < 0.002 { return }
        let x: CGFloat, y: CGFloat, a: CGFloat
        if z < 0 {
            let tooth = c.head.face(-4.8, 16.95)
            x = tooth.x
            y = tooth.y
            a = S.rad(c.head.angle + 11 + 2.74 * sin(t * 13.75))
        } else {
            let last = S.sample(when, p, longhair: d.longhair)
            let mark = last.cat.head.face(-4.8, 16.95)
            x = mark.x - 73 * z
            y = mark.y - 65 * z + 192 * z * z
            a = 0.45 - 12 * z
        }
        g.saveGState()
        g.setLineJoin(.round)
        g.setLineCap(.round)
        g.translateBy(x: x, y: y)
        g.rotate(by: a)
        g.scaleBy(x: amount, y: amount)
        poly(g, [-2.1, -0.89, 0.87, -1.61, 1.9, -0.23, 0.98, 0.18, 1.98, 2.13, -1.79, 2.73, -0.81, 1.04, -2.12, 0.87], paper, ink, 0.59)
        line(g, [-0.86, -0.42, 0.56, 1.92], fold, 0.52)
        g.restoreGState()
    }
}
