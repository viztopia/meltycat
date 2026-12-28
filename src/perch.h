#pragma once

#include <algorithm>
#include <cmath>
#include "cat.h"
#include "tray_menu.h"
#include "vector_path.h"

namespace perch {

struct Bounds {
    float left, right, top, bottom;

    Bounds(RECT room, float s)
        : left(room.left + 216 * s), right(room.right - (cat::width - cat::cornerX) * s),
          top(room.top + 116 * s), bottom(room.bottom - (cat::height - cat::cornerY) * s) {}

    bool Fits() const { return left <= right && top <= bottom; }
    POINT Corner(PerchSpot spot) const {
        return {std::lround(left + spot.x * (right - left)), std::lround(top + spot.y * (bottom - top))};
    }
    PerchSpot Spot(POINT corner, PerchSpot previous) const {
        if (left < right) previous.x = std::clamp((corner.x - left) / (right - left), 0.f, 1.f);
        if (top < bottom) previous.y = std::clamp((corner.y - top) / (bottom - top), 0.f, 1.f);
        return previous;
    }
};

inline void Draw(Gdiplus::Graphics& g, const cat::PerchSpec& spec, bool input = false) {
    using namespace Gdiplus;
    const auto state = g.Save();
    g.SetClip(Rect(-64, -44, 226, 176), CombineModeIntersect);
    g.SetSmoothingMode(SmoothingModeAntiAlias);
    // Layered windows pass zero-alpha pixels through. Extend the hit area with
    // the smallest nonzero alpha so the thin cords are easy to grab.
    SolidBrush hit(Color(1, 0, 0, 0));
    if (input) g.FillRectangle(&hit, -56, 70, 210, 38);
    for (const auto& shape : spec.shapes) {
        GraphicsPath path(FillModeAlternate);
        cat::BuildVectorPath(path, shape.path, [&](size_t i, size_t j) { return shape.path[i].points[j]; });
        if (input) {
            const auto clip = g.Save();
            g.SetClip(Rect(-64, -44, 226, 114), CombineModeIntersect);
            Pen spare(&hit, 8.f);
            spare.SetLineJoin(LineJoinRound);
            spare.SetLineCap(LineCapRound, LineCapRound, DashCapRound);
            g.DrawPath(&spare, &path);
            g.Restore(clip);
        }
        SolidBrush fill(shape.color);
        g.FillPath(&fill, &path);
        if (shape.stroke) {
            Pen pen(*shape.stroke, shape.strokeWidth);
            pen.SetLineJoin(LineJoinRound);
            pen.SetLineCap(LineCapRound, LineCapRound, DashCapRound);
            g.DrawPath(&pen, &path);
        }
    }
    g.Restore(state);
}

} // namespace perch
