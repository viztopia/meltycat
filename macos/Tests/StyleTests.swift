import CoreGraphics
import Foundation

// Fades, outlines and the mouth mark: what a drawn shape can carry beyond its one colour.
func styleTests() {
    func skin(accessory: String = "", marks: String = "") -> SkinSpec? {
        let json = ##"{"formatVersion": 1, "name": "T", "body": "shorthair", "palette": {"coat": "#202020", "iris": "#00FF00"}, "accessories": ["##
            + accessory + ##"], "marks": ["## + marks + "]}"
        return try? SkinSpec.parse(Data(json.utf8))
    }
    func panel(_ extra: String) -> String {
        ##"{"part": "body", "space": "body", "color": "#FF0000", "path": "M 130 58 L 150 58 L 150 82 L 130 82 Z""## + extra + "}"
    }
    func pixel(_ pixels: [UInt8], _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
        let i = (y * CatGeometry.width + x) * 4
        return (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
    }

    let flat = skin(accessory: panel(""))
    check(flat?.accessories.first?.mark.fadeTo == nil && flat?.accessories.first?.mark.stroke == nil,
          "style: a shape is one flat colour unless it says otherwise")
    let outlined = skin(accessory: panel(##", "stroke": "#0000FF""##))
    check(outlined?.accessories.first?.mark.stroke != nil && outlined?.accessories.first?.mark.strokeWidth == 1,
          "style: an outline is 1 wide unless it says otherwise")
    check(skin(accessory: panel(##", "stroke": "#0000FF", "strokeWidth": 40"##))?.accessories.first?.mark.strokeWidth == 6,
          "style: an outline is at most 6 wide")
    check(skin(accessory: panel(##", "stroke": "#0000FF", "strokeWidth": 0"##))?.accessories.first?.mark.strokeWidth == 0.1,
          "style: an outline is at least 0.1 wide")
    check(skin(accessory: panel(##", "fadeTo": "blue""##)) == nil, "style: fadeTo must be a colour")
    let markStyled = skin(marks: ##"{"part": "body", "space": "body", "color": "#FF0000", "fadeTo": "#0000FF", "stroke": "#FFFFFF", "path": "M 130 58 L 150 58 L 150 82 Z"}"##)
    check(markStyled?.marks.first?.fadeTo != nil && markStyled?.marks.first?.stroke != nil, "style: marks fade and take outlines too")

    // A fade runs from the shape's colour at its top to fadeTo at its bottom.
    let solid = render(.awake, spec: flat!)
    let faded = render(.awake, spec: skin(accessory: panel(##", "fadeTo": "#0000FF""##))!)
    let top = pixel(faded, 140, 60), bottom = pixel(faded, 140, 80)
    check(pixel(solid, 140, 60) == (255, 0, 0) && pixel(solid, 140, 80) == (255, 0, 0), "style: the flat panel is red top to bottom")
    check(top.r > 200 && top.b < 60, "style: a fade starts at the shape's colour (\(top))")
    check(bottom.b > 200 && bottom.r < 60, "style: a fade ends at fadeTo (\(bottom))")

    // An outline is drawn over the edge, half inside and half outside the shape.
    let lined = render(.awake, spec: outlined!)
    func blue(_ pixels: [UInt8]) -> Int {
        var count = 0
        for y in 50...90 {
            for x in 120...160 {
                let p = pixel(pixels, x, y)
                if p.b > 120 && p.r < 140 && p.g < 60 { count += 1 }
            }
        }
        return count
    }
    check(blue(solid) == 0 && blue(lined) > 40, "style: an outline is drawn round the shape (\(blue(lined)))")
    check(pixel(lined, 140, 70) == (255, 0, 0), "style: an outline leaves the inside alone")
}
