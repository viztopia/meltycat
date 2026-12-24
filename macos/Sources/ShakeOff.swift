import CoreGraphics

private func ease(_ v: CGFloat) -> CGFloat {
    let u = min(max(v, 0), 1)
    return u * u * (3 - 2 * u)
}

private func swell(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
    ease((t - a) / (b - a)) - ease((t - c) / (d - c))
}

// The cat's own shake-off, laid over whatever pose it is in: the action library's cat-actions/shake-off.json. Lying
// down, it lifts its head for the shake with its eyes shut and settles back.
enum ShakeOff {
    static let seconds: CGFloat = 2
    private static let rate: CGFloat = 9.4

    static func pose(_ own: Pose, age: CGFloat, lying: Bool) -> Pose {
        guard age >= 0, age < seconds else { return own }
        var p = own
        p.dreamCount = 0
        p.alert = max(own.alert, 0.7 * swell(age, 0, 0.3, 1.25, 1.85))
        if lying {
            p.eyeOpen = 0
        } else {
            p.eyeOpen *= 1 - swell(age, 0, 0.06, 1.1, 1.25)
            if age > 1.42 && age < 1.58 { p.eyeOpen *= 1 - sin(.pi * (age - 1.42) / 0.16) }
        }
        let shake = age - 0.05, flap = age - 0.1
        p.grooveTilt += 3.5 * swell(shake, 0, 0.16, 0.76, 1.1) * sin(2 * .pi * rate * shake)
        p.earTwitch += 0.8 * swell(flap, 0, 0.1, 0.8, 1) * sin(2 * .pi * rate * flap - .pi / 2)
        if age > 1.62 && age < 1.98 { p.earTwitch -= sin(.pi * (age - 1.62) / 0.36) }
        return p
    }
}
