#include "cat.h"
#include "vector_path.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <emmintrin.h>
#include <initializer_list>
#include <memory>

namespace cat {
namespace {

using namespace Gdiplus;

const PointF faceCenter{56.0f, 53.0f};
constexpr float fullHeadLift = 20.0f;

float UpperBodyBrace(const Pose& pose, float headroom) {
    // The resting ear silhouette already leaves a few pixels above it.
    return (pose.brace + 0.085f * pose.purr) * std::min(1.0f, (headroom + 6.0f) / fullHeadLift);
}

void Outline(GraphicsPath& path, std::initializer_list<PointF> points) {
    path.AddBeziers(points.begin(), static_cast<INT>(points.size()));
    path.CloseFigure();
}

void FillShape(Graphics& g, Color color, std::initializer_list<PointF> points) {
    GraphicsPath path;
    Outline(path, points);
    SolidBrush brush(color);
    g.FillPath(&brush, &path);
}

void Fill(Graphics& g, const GraphicsPath& path, Color color) {
    SolidBrush brush(color);
    g.FillPath(&brush, &path);
}

void DrawOutline(Graphics& g, const GraphicsPath& path, std::optional<Color> ink, float thickness) {
    if (!ink) return;
    Pen edge(*ink, thickness);
    edge.SetLineJoin(LineJoinRound);
    g.DrawPath(&edge, &path);
}

void DrawFurOutline(Graphics& g, const GraphicsPath& path, const SkinSpec& skin) {
    DrawOutline(g, path, skin.outline, skin.longhair ? 1.0f : 0.8f);
}

PointF Lerp(PointF a, PointF b, float t) {
    return {a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t};
}

template <typename Transform>
void DrawMark(Graphics& g, const Mark& mark, bool mirrored, float settle, float brace,
              const Transform& transform, float opacity = 1) {
    GraphicsPath path;
    BuildVectorPath(path, mark.path, [&](std::size_t i, std::size_t j) {
        const auto base = mark.path[i].points[j];
        auto p = base;
        if (!mark.asleep.empty()) {
            p.X += (mark.asleep[i].points[j].X - base.X) * settle;
            p.Y += (mark.asleep[i].points[j].Y - base.Y) * settle;
        }
        if (!mark.braced.empty()) {
            p.X += (mark.braced[i].points[j].X - base.X) * brace;
            p.Y += (mark.braced[i].points[j].Y - base.Y) * brace;
        }
        if (mirrored) p.X = -p.X;
        return transform(mark, mirrored, p);
    });
    const auto fade = [opacity](Color c) {
        return Color(static_cast<BYTE>(opacity * c.GetA()), c.GetR(), c.GetG(), c.GetB());
    };
    RectF bounds;
    if (mark.fadeTo && path.GetBounds(&bounds) == Ok && bounds.Height > 0.01f) {
        LinearGradientBrush brush(PointF(0, bounds.Y), PointF(0, bounds.GetBottom()),
                                  fade(mark.color), fade(*mark.fadeTo));
        brush.SetWrapMode(WrapModeTileFlipY);
        g.FillPath(&brush, &path);
    } else {
        Fill(g, path, fade(mark.color));
    }
    if (mark.stroke) {
        Pen edge(fade(*mark.stroke), mark.strokeWidth);
        edge.SetLineJoin(LineJoinRound);
        edge.SetLineCap(LineCapRound, LineCapRound, DashCapRound);
        g.DrawPath(&edge, &path);
    }
}

float EarSide(const Mark& mark, bool mirrored) {
    return mirrored || (!mark.mirror && mark.left) ? -1.0f : 1.0f;
}

template <typename Transform>
void DrawMarks(Graphics& g, const GraphicsPath& clip, const SkinSpec& skin, Part part,
               float settle, float brace, const Transform& transform, float earSide = 0) {
    GraphicsState state{};
    bool clipped = false;
    for (const auto& mark : skin.marks) {
        const bool paw = (part == Part::FarPaw || part == Part::NearPaw) && mark.part == Part::Paws;
        if (mark.part != part && !paw) continue;
        if (!clipped) {
            state = g.Save();
            g.SetClip(&clip, CombineModeIntersect);
            clipped = true;
        }
        if (mark.mirror && (earSide == 0 || EarSide(mark, true) == earSide)) {
            DrawMark(g, mark, true, settle, brace, transform);
        }
        if (earSide == 0 || EarSide(mark, false) == earSide) {
            DrawMark(g, mark, false, settle, brace, transform);
        }
    }
    if (clipped) g.Restore(state);
}

PointF BodyMarkPoint(const Mark&, bool, PointF point) {
    return point;
}

void DrawBodyMarks(Graphics& g, const GraphicsPath& clip, const SkinSpec& skin, Part part, float brace) {
    DrawMarks(g, clip, skin, part, 0, brace, BodyMarkPoint);
}

template <typename Transform>
void DrawAccessories(Graphics& g, const std::vector<Accessory>& accessories, Part part, bool front,
                     float settle, float brace, const Transform& transform) {
    for (const auto& accessory : accessories) {
        const auto& mark = accessory.mark;
        if (mark.part != part || accessory.front != front) continue;
        if (mark.mirror) DrawMark(g, mark, true, settle, brace, transform);
        DrawMark(g, mark, false, settle, brace, transform);
    }
}

void Stroke(Graphics& g, std::initializer_list<PointF> points, Color color, float thickness) {
    Pen pen(color, thickness);
    pen.SetStartCap(LineCapRound);
    pen.SetEndCap(LineCapRound);
    g.DrawBeziers(&pen, points.begin(), static_cast<INT>(points.size()));
}

using TailPoints = std::array<PointF, tailSegments + 1>;

void DrawTailAccessories(Graphics& g, const TailPoints& spine, const SkinSpec& skin) {
    constexpr float degreesPerRadian = 180.0f / 3.14159265f;
    for (const auto& accessory : skin.accessories) {
        if (accessory.mark.part != Part::Tail) continue;
        const int index = static_cast<int>(std::lround(accessory.at));
        const auto& before = spine[std::max(0, index - 1)];
        const auto& after = spine[std::min(tailSegments, index + 1)];
        const float angle = std::atan2(after.Y - before.Y, after.X - before.X);
        const auto state = g.Save();
        g.TranslateTransform(spine[index].X, spine[index].Y);
        g.RotateTransform(angle * degreesPerRadian);
        DrawMark(g, accessory.mark, false, 0, 0, BodyMarkPoint);
        g.Restore(state);
    }
}

void DrawLonghairTail(Graphics& g, const TailPoints& spine, bool inward, const SkinSpec& skin, float brace) {
    TailPoints front, back;

    for (int i = 0; i <= tailSegments; ++i) {
        const auto& previous = spine[std::max(0, i - 1)];
        const auto& next = spine[std::min(tailSegments, i + 1)];
        const float dx = next.X - previous.X;
        const float dy = next.Y - previous.Y;
        const float length = std::hypot(dx, dy);
        const PointF normal{-dy / length, dx / length};
        const float t = i / static_cast<float>(tailSegments);
        // A broad middle and a swept, tapered tip trace one continuous brush of fur.
        const float radius = (1.0f - t) * 6.5f + 12.8f * std::sin(3.14159265f * t);
        const float outerLock = std::max(0.0f, 1.0f - std::abs(i - 16.0f) / (i < 16 ? 5.0f : 1.0f));
        const float innerLock = std::max(0.0f, 1.0f - std::abs(i - 19.0f) / (i < 19 ? 5.0f : 1.0f));
        const float outer = radius * (1.0f + 0.14f * t) + 1.8f * outerLock;
        const float inner = radius * (1.0f - 0.18f * t) + 1.5f * innerLock;
        front[i] = {spine[i].X + outer * normal.X, spine[i].Y + outer * normal.Y};
        back[tailSegments - i] = {spine[i].X - inner * normal.X, spine[i].Y - inner * normal.Y};
    }

    const auto tuft = [&](const Mark&, bool, PointF point) {
        const float distance = std::clamp(point.X, 0.0f, static_cast<float>(tailSegments));
        const int i = std::min(static_cast<int>(distance), tailSegments - 1);
        const float fraction = distance - i;
        const auto center = Lerp(spine[i], spine[i + 1], fraction);
        const auto edge = point.Y >= 0 ? Lerp(front[i], front[i + 1], fraction)
                                      : Lerp(back[tailSegments - i], back[tailSegments - i - 1], fraction);
        return Lerp(center, edge, std::abs(point.Y));
    };
    // Follow the spine through the bend so the outer arc stays soft even at full curl.
    GraphicsPath plume(FillModeWinding);
    plume.AddCurve(front.data(), tailSegments + 1, 0.42f);
    plume.AddCurve(back.data(), tailSegments + 1, 0.42f);
    plume.CloseFigure();
    const auto state = g.Save();
    // The plume is wider than the other tails, so reserve room for its edge when folded inward.
    if (inward) {
        RectF bounds;
        plume.GetBounds(&bounds);
        g.TranslateTransform(-std::max(0.0f, bounds.GetRight() - (foldedRight - 1.5f)), 0.0f);
    }
    Fill(g, plume, skin.tail);
    DrawMarks(g, plume, skin, Part::Tail, 0, brace, tuft);
    DrawFurOutline(g, plume, skin);
    DrawTailAccessories(g, spine, skin);
    g.Restore(state);
}

} // namespace

TailPoints TailSpine(const Pose& pose, bool longhair, bool gentle) {
    const float step = (longhair ? 68.0f : 59.0f) / tailSegments;
    const float restingAngle = pose.tailDirection < 0 ? 0.86f : 0.22f;
    constexpr float raisedAngle = 1.77f;
    TailPoints points;
    points[0] = longhair ? PointF{152, 100} : PointF{154, 122};
    for (int i = 1; i <= tailSegments; ++i) {
        const float u = (i - 0.5f) / tailSegments;
        const float blend = std::min(1.0f, 5.5f * u);
        float normalAngle = restingAngle * pose.tailMotion + pose.swing * (0.32f + 0.77f * u)
                            + 7.3f * pose.curl * u * std::sqrt(u);
        normalAngle += pose.tailWave * 0.75f * std::pow(u, 0.7f) * std::sin(pose.tailWavePhase - 6.5f * u);
        const float tip = std::max(0.0f, (u - 0.65f) / 0.35f);
        const float root = std::max(0.0f, 1 - 5 * u);
        const float straightAngle = raisedAngle - (longhair ? 0.22f * (1 - blend) : 0.55f * root * root);
        const float raised = gentle ? 0.72f + 1.16f * u : straightAngle;
        float angle = blend * normalAngle * (1.0f - pose.brace) + raised * pose.brace;
        if (longhair) {
            const float turn = u * u * (3.0f - 2.0f * u);
            const float asleep = 0.07f + 0.49f * turn;
            const float awake = 0.62f + 2.34f * turn;
            const float rest = asleep + (awake - asleep) * pose.tailMotion;
            float curl = rest + pose.swing * (0.28f + 0.36f * u) + 1.3f * pose.curl * u;
            curl += pose.tailWave * 0.75f * std::pow(u, 0.7f) * std::sin(pose.tailWavePhase - 6.5f * u);
            angle = blend * curl * (1.0f - pose.brace) + (straightAngle + 0.53f * turn) * pose.brace;
        }
        angle += pose.tailTwitch * tip * tip;
        points[i] = {points[i - 1].X + pose.tailDirection * step * std::sin(angle),
                     points[i - 1].Y + step * std::cos(angle)};
    }

    return points;
}

namespace {

void DrawTail(Graphics& g, const TailPoints& points, bool inward, const SkinSpec& skin, float brace) {
    if (skin.longhair) {
        DrawLonghairTail(g, points, inward, skin, brace);
        return;
    }

    constexpr float tension = 0.38f;
    if (skin.outline) {
        Pen edge(*skin.outline, 9.2f + 2 * 0.8f);
        edge.SetStartCap(LineCapRound);
        edge.SetEndCap(LineCapRound);
        g.DrawCurve(&edge, points.data(), tailSegments + 1, tension);
    }

    Pen tail(skin.tail, 9.2f);
    tail.SetStartCap(LineCapRound);
    tail.SetEndCap(LineCapRound);
    g.DrawCurve(&tail, points.data(), tailSegments + 1, tension);
    for (const auto& band : skin.tailBands) {
        Pen stripe(band.color, 9.2f);
        if (band.to == tailSegments) stripe.SetEndCap(LineCapRound);
        g.DrawCurve(&stripe, points.data(), tailSegments + 1, band.from, band.to - band.from, tension);
    }
    DrawTailAccessories(g, points, skin);
}

struct Gaze {
    Gaze(PointF cursor, PointF center, float alert) {
        const float dx = cursor.X - center.X;
        const float dy = cursor.Y - center.Y;
        const float length = std::sqrt(dx * dx + dy * dy + 80.0f * 80.0f);
        x = (dx / length) * alert;
        y = (dy / length) * alert;
        const float yaw = x * 0.31f;
        const float pitch = y * 0.25f;
        cy = std::cos(yaw);
        sy = std::sin(yaw);
        cp = std::cos(pitch);
        sp = std::sin(pitch);
    }

    // Project features from the front of a shallow head volume onto the drawing plane.
    PointF Project(float localX, float localY, float depth) const {
        return Project(localX, localY, depth, depth);
    }

    PointF Project(float localX, float localY, float depth, float pitchDepth) const {
        const float turnedDepth = pitchDepth * cy - localX * sy;
        return {localX * cy + depth * sy, localY * cp + turnedDepth * sp};
    }

    float x, y;
    float cy, sy, cp, sp;
};

float DomeDepth(const Dome& dome, PointF point, float base) {
    const float u = (point.X - dome.center.X) / dome.radius.X;
    const float v = (point.Y - dome.center.Y) / dome.radius.Y;
    return base + dome.height * std::sqrt(std::max(1.0f - u * u - v * v, 0.0f));
}

PointF ProjectHeadMark(const Gaze& gaze, const Mark& mark, PointF point) {
    static const Dome headDome{{0, 0}, {32, 30}, 16, std::nullopt};
    const auto base = [&](PointF position) {
        return mark.onHead ? DomeDepth(headDome, position, 0) : mark.depth;
    };
    if (!mark.dome) return gaze.Project(point.X, point.Y, base(point));

    // The dome's curvature affects yaw while all its points share the crown's pitch depth.
    const auto& dome = *mark.dome;
    const PointF crown{dome.center.X, dome.center.Y - dome.radius.Y};
    const float surface = DomeDepth(dome, point, dome.base ? *dome.base : base(point));
    const float pitchDepth = dome.base ? *dome.base : base(crown);
    return gaze.Project(point.X, point.Y, surface, pitchDepth);
}

struct HeadPosition {
    Gaze gaze;
    PointF center;
    float angle;
    float settle;
};

HeadPosition PositionHead(const Pose& pose, float lift, bool longhair) {
    const PointF center{faceCenter.X + lift * 0.12f, faceCenter.Y - lift};
    const Gaze gaze(pose.headCursor.value_or(pose.cursor), center, pose.alert * (1 - 0.65f * pose.nuzzle));
    const float droop = 1.0f - pose.alert;
    const float settle = droop * droop;
    const float sleepDrop = 5.8f + (longhair ? 3.0f : 0.0f);
    return {gaze, {center.X + gaze.x * 1.6f + settle * 5.5f + pose.grooveTilt * 1.2f + pose.headNudge.x - 1.4f * pose.nuzzle,
                   center.Y + gaze.y * 1.25f + droop * sleepDrop + pose.grooveNod * 2.4f + pose.headNudge.y - 0.8f * pose.nuzzle},
            -4.0f * gaze.x - 17.0f * droop + 5.0f * pose.grooveTilt + pose.headNudge.angle - 4.8f * pose.nuzzle, settle};
}

// Draw one design on both sides. Move the pupil in screen direction after mirroring.
void DrawEyeLayers(Graphics& g, const SkinSpec& skin, const Pose& pose, bool closed, float opacity,
                   float side, float rx, float ry, PointF aim, float curve = 0) {
    for (const auto& layer : skin.eyeLayers) {
        if (layer.closed != closed) continue;
        DrawMark(g, layer.mark, false, 1 - pose.alert, pose.hunt, [&](const Mark&, bool, PointF p) {
            const float u = side * p.X / 9.7f;
            if (closed) return PointF(u * rx, p.Y + 0.75f * curve * std::max(0.0f, 1 - u * u));
            return PointF(u * rx + (layer.followPupil ? aim.X : 0),
                          p.Y * ry / 9.1f + (layer.followPupil ? aim.Y : 0));
        }, opacity);
    }
}

void DrawOpenEye(Graphics& g, const SkinSpec& skin, const Pose& pose, float opacity,
                 float rx, float ry, PointF pupil) {
    const auto fade = [opacity](Color color) {
        return Color(static_cast<BYTE>(color.GetA() * opacity), color.GetR(), color.GetG(), color.GetB());
    };
    SolidBrush iris(fade(skin.iris));
    g.FillEllipse(&iris, -rx, -ry, 2 * rx, 2 * ry);

    const float huntPupil = std::min(rx, ry) - std::hypot(pupil.X, pupil.Y) - 1.65f;
    const float slitX = rx * 0.24f;
    const float slitY = ry * 0.72f;
    const float pupilRadiusX = slitX + (huntPupil - slitX) * pose.hunt;
    const float pupilRadiusY = slitY + (huntPupil - slitY) * pose.hunt;
    SolidBrush dark(fade(skin.pupil));
    g.FillEllipse(&dark, pupil.X - pupilRadiusX, pupil.Y - pupilRadiusY,
                  2.0f * pupilRadiusX, 2.0f * pupilRadiusY);
    const float shine = std::max(skin.eyeShine, (pose.hunt - 0.20f) / 0.80f);
    if (shine > 0) {
        const float size = 2.7f * shine;
        SolidBrush reflection(Color(static_cast<BYTE>(237 * shine * opacity), 255, 255, 247));
        g.FillEllipse(&reflection, pupil.X - 0.47f * pupilRadiusX,
                      pupil.Y - 0.56f * pupilRadiusY, size, size);
    }
}

void DrawEye(Graphics& g, float side, const Gaze& gaze, const Gaze& pupilAim, const Pose& pose,
             const SkinSpec& skin) {
    const PointF center = gaze.Project(side * 13.6f, -1.0f, 15.0f);
    const float radiusX = 9.7f * (1.0f - side * gaze.x * 0.17f);
    const float radiusY = 9.1f * (1.0f - std::abs(gaze.y) * 0.14f);
    const auto state = g.Save();
    g.TranslateTransform(center.X, center.Y);
    g.RotateTransform(side * 3.4f + gaze.x * 2.0f);

    const auto replacesEye = [&](bool closed) {
        return std::any_of(skin.eyeLayers.begin(), skin.eyeLayers.end(), [&](const EyeLayer& layer) {
            return layer.closed == closed && !layer.over;
        });
    };
    float openOpacity = pose.eyeOpen < 0.18f ? 0.0f : 1.0f;
    if (pose.blendDozeEyes) openOpacity = std::clamp((pose.eyeOpen - 0.08f) / 0.24f, 0.0f, 1.0f);
    if (openOpacity < 1.0f) {
        const float lidAlert = skin.longhair && pose.squint > 0 ? 0.0f : pose.alert;
        const auto tint = [lidAlert](BYTE resting, BYTE awake) {
            return static_cast<BYTE>(resting + (awake - resting) * lidAlert);
        };
        const Color lid(static_cast<BYTE>(255 * (1.0f - openOpacity)), tint(skin.eyelid.GetR(), skin.iris.GetR()),
                        tint(skin.eyelid.GetG(), skin.iris.GetG()),
                        tint(skin.eyelid.GetB(), skin.iris.GetB()));
        const float lidWidth = radiusX * (0.77f + 0.23f * pose.alert);
        const float lidCurve = 2.1f - 3.5f * pose.squint;
        if (!replacesEye(true)) {
            Stroke(g, {{-lidWidth, 0}, {-lidWidth * 0.48f, lidCurve}, {lidWidth * 0.43f, lidCurve}, {lidWidth, 0}},
                   lid, 1.35f + 0.4f * pose.squint);
        }
        DrawEyeLayers(g, skin, pose, true, 1 - openOpacity, side, lidWidth, 0, {}, lidCurve);
    }
    if (openOpacity > 0.0f) {
        g.ScaleTransform(1.0f, pose.eyeOpen);
        const auto ahead = [&](float eye, float head) {
            return pose.peekTarget ? eye : std::clamp(eye + 0.8f * (eye - head), -1.35f, 1.35f);
        };
        const PointF pupil(ahead(pupilAim.x, gaze.x) * (2.1f - pose.hunt),
                           ahead(pupilAim.y, gaze.y) * (1.65f - 0.72f * pose.hunt));
        if (!replacesEye(false)) DrawOpenEye(g, skin, pose, openOpacity, radiusX, radiusY, pupil);
        DrawEyeLayers(g, skin, pose, false, openOpacity, side, radiusX, radiusY, pupil);
    }
    g.Restore(state);
}

void DrawWhiskers(Graphics& g, float side, const Gaze& gaze, float cheekPress, Color whisker) {
    for (int row = 0; row < 3; ++row) {
        const float y = 9.0f + row * 3.2f - cheekPress * (1.2f + 1.9f * row);
        const float lift = 2.2f - row * (2.25f - 0.32f * cheekPress);
        Stroke(g, {gaze.Project(side * 18.7f, y, 13.0f),
                   gaze.Project(side * 22.2f, y - lift * 0.6f, 11.0f),
                   gaze.Project(side * 25.4f, y - lift, 9.0f),
                   gaze.Project(side * (29.1f - row * 0.4f + 1.2f * cheekPress), y - lift, 7.0f)},
               whisker, 0.85f);
    }
}

PointF EarPoint(float side, float x, float y, const Pose& pose) {
    const float flick = std::max(0.0f, side * pose.earTwitch);
    const float tip = std::clamp((-y - 22.0f) / 17.0f, 0.0f, 1.0f);
    return {x + side * (5.3f * flick + 5 * pose.yawn) * tip, y + (3.3f * flick + 3.6f * pose.yawn) * tip};
}

void LonghairEarOutline(GraphicsPath& ear, float side, const Pose& pose, Ears ears) {
    const auto p = [side, &pose](float x, float y) { return EarPoint(side, x * side, y, pose); };
    if (ears == Ears::Tufted) {
        Outline(ear, {p(10, -20), p(14, -27), p(23, -35), p(26, -39),
                      p(27, -41), p(28, -43), p(28, -45),
                      p(29, -44), p(29, -42), p(29, -41),
                      p(31, -43), p(32, -46), p(32, -47),
                      p(33, -42), p(31, -39), p(31, -36),
                      p(32, -29), p(32, -21), p(29, -13),
                      p(23, -14), p(16, -18), p(10, -20)});
        return;
    }
    Outline(ear, {p(10, -20), p(14, -27), p(24, -39), p(28, -39),
                  p(32, -38), p(32, -24), p(29, -13),
                  p(23, -14), p(16, -18), p(10, -20)});
}

PointF LonghairCheek(float x, float y, float settle) {
    const float contact = std::max(y, 0.0f) * settle;
    const PointF sheared{x - contact * 0.08f, y - contact * 0.19f};
    if (settle <= 0 || x >= -8.0f) return sheared;

    const float droop = std::sqrt(settle);
    const float tilt = -17.0f * droop * (3.14159265f / 180.0f);
    const float cosine = std::cos(tilt), sine = std::sin(tilt);
    PointF upright{cosine * sheared.X - sine * sheared.Y, sine * sheared.X + cosine * sheared.Y};
    // The ledge meets the lower left cheek at the screen height of (-28, 14).
    const float below = upright.Y - (-28.0f * sine + 14.0f * cosine);
    if (below <= 0) return sheared;
    const float t = std::clamp((-x - 8.0f) / 14.0f, 0.0f, 1.0f);
    const float press = 0.85f * below * droop * t * t * (3.0f - 2.0f * t);
    upright.X -= 0.6f * press;
    upright.Y -= press;
    return {cosine * upright.X + sine * upright.Y, -sine * upright.X + cosine * upright.Y};
}

void LonghairFaceOutline(GraphicsPath& face, float settle, bool round) {
    const auto c = [settle](float x, float y) {
        return LonghairCheek(x, y, settle);
    };
    if (round) {
        // Full, rounded cheeks with just two short locks at the sides.
        Outline(face, {c(0, -28), c(18, -28), c(31, -18), c(35, -5),
                       c(36, -2), c(37, 1), c(39, 3),
                       c(37, 3), c(36, 3), c(35, 2),
                       c(37, 7), c(38, 11), c(38, 14),
                       c(36, 13), c(35, 13), c(33, 12),
                       c(30, 23), c(15, 28), c(0, 28),
                       c(-15, 28), c(-30, 23), c(-33, 12),
                       c(-35, 13), c(-36, 13), c(-38, 14),
                       c(-38, 11), c(-37, 7), c(-35, 2),
                       c(-36, 3), c(-37, 3), c(-39, 3),
                       c(-37, 1), c(-36, -2), c(-35, -5),
                       c(-31, -18), c(-18, -28), c(0, -28)});
        return;
    }
    Outline(face, {c(-33, -9), c(-29, -21), c(-15, -28), c(-2, -28),
                   c(14, -29), c(27, -22), c(32, -14),
                   c(35, -10), c(36, -7), c(39, -5),
                   c(38, -5), c(36, -5), c(35, -5),
                   c(38, -2), c(39, 4), c(42, 9),
                   c(40, 10), c(37, 9), c(35, 8),
                   c(38, 15), c(35, 21), c(32, 24),
                   c(32, 21), c(31, 19), c(30, 18),
                   c(27, 22.5f), c(22, 26), c(14, 27.3f),
                   c(9, 28.1f), c(4.5f, 28.4f), c(0, 28.4f),
                   c(-8, 28.4f), c(-21, 26), c(-28, 19),
                   c(-29, 20), c(-30, 21), c(-30, 23),
                   c(-35, 21), c(-38, 16), c(-37, 10),
                   c(-38, 11), c(-40, 12), c(-42, 12),
                   c(-42, 6), c(-39, 0), c(-36, -4),
                   c(-37, -4), c(-38, -4), c(-39, -4),
                   c(-37, -5), c(-34, -7), c(-33, -9)});
}

void DrawYawn(Graphics& g, const Gaze& gaze, float open) {
    const float wide = 3.4f + 4.4f * open, top = 13.6f - 1.4f * open, drop = 11.8f * open;
    const auto p = [&](float x, float y) { return gaze.Project(x, y, 16); };
    GraphicsPath mouth;
    Outline(mouth, {p(-wide, top + 0.6f), p(-wide * 0.5f, top - 0.9f), p(wide * 0.5f, top - 0.9f), p(wide, top + 0.6f),
                    p(wide * 1.12f, top + drop * 0.55f), p(wide * 0.62f, top + drop), p(0, top + drop),
                    p(-wide * 0.62f, top + drop), p(-wide * 1.12f, top + drop * 0.55f), p(-wide, top + 0.6f)});
    const float u = std::min(1.0f, open * 5);
    const BYTE alpha = static_cast<BYTE>(255 * (u * u * (3 - 2 * u)));
    Fill(g, mouth, MouthRed(alpha));
    const auto state = g.Save();
    g.SetClip(&mouth, CombineModeIntersect);
    FillShape(g, Color(alpha, 240, 138, 146),
              {p(-wide * 0.62f, top + drop * 1.2f), p(-wide * 0.7f, top + drop * 0.5f), p(-wide * 0.2f, top + drop * 0.46f),
               p(0, top + drop * 0.56f), p(wide * 0.2f, top + drop * 0.46f), p(wide * 0.7f, top + drop * 0.5f),
               p(wide * 0.62f, top + drop * 1.2f)});
    SolidBrush ivory(Color(alpha, 255, 246, 221));
    for (float side : {-1.0f, 1.0f}) {
        const PointF fang[]{p(side * wide * 0.44f, top - 1), p(side * wide * 0.86f, top - 0.4f),
                            p(side * wide * 0.66f, top + 3.6f * open)};
        g.FillPolygon(&ivory, fang, 3);
    }
    g.Restore(state);
}

void DrawChatterMouth(Graphics& g, const Gaze& gaze, const Pose& pose, const SkinSpec& skin) {
    if (pose.yawn > 0) return DrawYawn(g, gaze, pose.yawn);
    if (pose.chatter <= 0) return;

    const float jawPulse = pose.chatterAge < 0 ? 0.0f : 0.5f + 0.5f * std::sin(51.0f * pose.chatterAge);
    const float jaw = pose.chatter * (3.3f + 1.6f * jawPulse);
    const BYTE opacity = static_cast<BYTE>(255 * pose.chatter);
    const Color mouth(static_cast<BYTE>(skin.mouth.GetA() * pose.chatter),
                      skin.mouth.GetR(), skin.mouth.GetG(), skin.mouth.GetB());
    const auto point = [&gaze](float x, float y) { return gaze.Project(x, y, 16.0f); };
    FillShape(g, mouth,
              {point(-8, 15), point(-5, 14.2f), point(5, 14.2f), point(8, 15),
               point(7, 15 + jaw), point(3, 15.5f + jaw), point(0, 15.5f + jaw),
               point(-3, 15.5f + jaw), point(-7, 15 + jaw), point(-8, 15)});

    SolidBrush enamel(Color(opacity, 255, 246, 221));
    for (const float side : {-1.0f, 1.0f}) {
        const PointF fang[] = {point(2.9f * side, 14.8f), point(6.2f * side, 14.6f),
                               point(4.8f * side, 14.8f + 3.7f * pose.chatter)};
        g.FillPolygon(&enamel, fang, 3);
    }
}

void DrawChatterMarks(Graphics& g, const Pose& pose) {
    float left = 45.0f;
    for (std::size_t i = 0; i < pose.chatterCode.size(); ++i) {
        const bool dash = pose.chatterCode[i] == '-';
        const float markWidth = dash ? 12.9f : 4.3f;
        const float center = left + markWidth * 0.5f;
        left += markWidth + 3.4f;
        const float phase = (pose.chatterAge - static_cast<float>(i) * chatterMarkStagger) / chatterMarkLifetime;
        if (phase <= 0 || phase >= 1) continue;

        const float opacity = pose.chatter * std::sin(3.14159265f * phase);
        const float x = center + 4.8f * phase;
        const float y = -3.0f - 7.0f * phase;
        const Color edge(static_cast<BYTE>(160 * opacity), 63, 49, 57);
        const Color ink(static_cast<BYTE>(245 * opacity), 255, 226, 177);
        if (dash) {
            Stroke(g, {{x - 4.85f, y}, {x - 1.6f, y}, {x + 1.6f, y}, {x + 4.85f, y}}, edge, 3.2f);
            Stroke(g, {{x - 4.85f, y}, {x - 1.6f, y}, {x + 1.6f, y}, {x + 4.85f, y}}, ink, 1.75f);
        } else {
            SolidBrush rim(edge);
            SolidBrush fill(ink);
            g.FillEllipse(&rim, x - 2.15f, y - 2.15f, 4.3f, 4.3f);
            g.FillEllipse(&fill, x - 1.42f, y - 1.42f, 2.84f, 2.84f);
        }
    }
}

void ShorthairHeadOutline(GraphicsPath& silhouette, const Pose& pose, float settle, Ears ears) {
    const float squash = 1.8f * settle;
    const float cheekEdge = -31.0f - 1.5f * squash;
    // The two lowest curves flatten and widen the cheek as the head settles onto the ledge.
    const auto ear = [&pose](float side, float x, float y) {
        return EarPoint(side, x, y, pose);
    };
    if (ears == Ears::Folded) {
        const PointF crown[]{{cheekEdge, 4}, {-32, -5}, {-28, -12}, {-24, -17},
                             ear(-1, -27, -23), ear(-1, -25, -27), ear(-1, -20, -27),
                             ear(-1, -16, -27), ear(-1, -13, -24), {-9, -23},
                             {-3, -24}, {6, -24}, {12, -22},
                             ear(1, 16, -24), ear(1, 22, -28), ear(1, 27, -28),
                             ear(1, 32, -28), ear(1, 34, -24), {30, -15},
                             {35, -10}, {38, -3}, {38, 5}};
        silhouette.AddBeziers(crown, static_cast<INT>(std::size(crown)));
    } else {
        const PointF crown[]{{cheekEdge, 4}, {-32, -5}, {-28, -12}, {-24, -17},
                             ear(-1, -25, -24), ear(-1, -24, -34), ear(-1, -22, -39),
                             ear(-1, -21, -42), ear(-1, -18, -41), ear(-1, -16, -38),
                             ear(-1, -12, -33), ear(-1, -8.5f, -28), {-5.5f, -24.2f},
                             {0, -25.8f}, {6.5f, -25.8f}, {12, -24.2f},
                             ear(1, 16, -29), ear(1, 23, -35), ear(1, 28, -37),
                             ear(1, 31, -38.4f), ear(1, 33, -36.4f), ear(1, 33, -33),
                             ear(1, 33, -26), {32, -20}, {30, -15}, {35, -10}, {38, -3}, {38, 5}};
        silhouette.AddBeziers(crown, static_cast<INT>(std::size(crown)));
    }
    const PointF jaw[]{{38, 5}, {38.5f, 14}, {33, 21.5f}, {25, 24},
                       {10, 28 - 0.5f * settle}, {-9 - 5 * squash, 27 - 8.3f * settle},
                       {-20 - 3 * squash, 22 - 6 * settle}, {-27 - 4 * squash, 19 - 5.5f * settle},
                       {-31 - 6 * squash, 13 - 4 * settle}, {cheekEdge, 4}};
    silhouette.AddBeziers(jaw, static_cast<INT>(std::size(jaw)));
    silhouette.CloseFigure();
}

enum class HeadPass { All, BehindAccessories, FrontAccessories };

void DrawHead(Graphics& g, const Pose& pose, const SkinSpec& skin, float lift,
              const std::vector<Accessory>& accessories, HeadPass pass = HeadPass::All) {
    const auto head = PositionHead(pose, lift, skin.longhair);
    const auto& gaze = head.gaze;
    const float settle = head.settle;
    const auto state = g.Save();
    g.TranslateTransform(head.center.X, head.center.Y);
    g.RotateTransform(head.angle);
    const bool longhair = skin.longhair;
    const auto transform = [&](const Mark& mark, bool mirrored, PointF point) {
        switch (mark.space) {
        case Space::Skull: return LonghairCheek(point.X, point.Y, settle);
        case Space::Ear: return EarPoint(EarSide(mark, mirrored), point.X, point.Y, pose);
        default: return ProjectHeadMark(gaze, mark, point);
        }
    };
    if (pass == HeadPass::FrontAccessories) {
        DrawAccessories(g, accessories, Part::Head, true, settle, 0, transform);
        g.Restore(state);
        return;
    }
    DrawAccessories(g, accessories, Part::Head, false, settle, 0, transform);
    GraphicsPath face;
    if (longhair) {
        for (float side : {-1.0f, 1.0f}) {
            GraphicsPath ear;
            LonghairEarOutline(ear, side, pose, skin.ears);
            Fill(g, ear, skin.ear);
            DrawFurOutline(g, ear, skin);
            DrawMarks(g, ear, skin, Part::Ear, settle, 0, transform, side);
        }
        LonghairFaceOutline(face, settle, skin.roundFace);
        Fill(g, face, skin.face);
    } else {
        ShorthairHeadOutline(face, pose, settle, skin.ears);
        Fill(g, face, skin.coat);
    }
    DrawMarks(g, face, skin, Part::Head, settle, 0, transform);
    if (longhair) DrawOutline(g, face, skin.faceOutline, skin.faceOutlineWidth);
    else DrawFurOutline(g, face, skin);

    if (!longhair && skin.ears == Ears::Folded) {
        const auto creaseState = g.Save();
        g.SetClip(&face, CombineModeIntersect);
        for (float side : {-1.0f, 1.0f}) {
            const float offset = side < 0 ? -3.0f : 0.0f;
            const auto p = [&](float x, float y) { return EarPoint(side, side * (x + offset), y, pose); };
            Stroke(g, {p(15, -23), p(18, -19), p(24, -17), p(28, -23)}, skin.crease, 1.2f);
        }
        g.Restore(creaseState);
    }
    DrawChatterMouth(g, gaze, pose, skin);
    const auto pupilAim = pose.peekTarget ? Gaze(*pose.peekTarget, head.center, 1.0f)
        : Gaze(pose.cursor, {faceCenter.X + lift * 0.12f, faceCenter.Y - lift}, pose.alert * (1 - 0.65f * pose.nuzzle));
    for (const float side : {-1.0f, 1.0f}) {
        DrawEye(g, side, gaze, pupilAim, pose, skin);
        if (longhair) {
            for (float row : {0.0f, 1.0f}) {
                const auto w = [side, &gaze](float x, float y) { return gaze.Project(side * x, y, 10); };
                Stroke(g, {w(15 + row, 9 + 3 * row), w(20, 8 + 3 * row), w(26, 7 + 4 * row),
                           w(32 - row, 8 + 5 * row)}, skin.whisker, 0.65f);
            }
        } else {
            DrawWhiskers(g, side, gaze, side < 0 ? settle : 0.0f, skin.whisker);
        }
    }
    DrawChatterMarks(g, pose);
    if (pass == HeadPass::All) DrawAccessories(g, accessories, Part::Head, true, settle, 0, transform);
    g.Restore(state);
}

PointF LonghairRuffPoint(float x, float y, float brace) {
    const float lift = std::clamp((100.0f - y) / 54.0f, 0.0f, 1.0f);
    return {x, y - 22.0f * brace * lift};
}

void LonghairRuffOutline(GraphicsPath& bib, float brace) {
    // The collar is rooted at the moving shoulder and falls between the two planted paws.
    const auto p = [brace](float x, float y) { return LonghairRuffPoint(x, y, brace); };
    Outline(bib, {p(28, 62), p(31, 49), p(61, 35), p(80, 42),
                  p(94, 44), p(98, 55), p(106, 62),
                  p(104, 62), p(102, 62), p(101, 62),
                  p(106, 68), p(108, 74), p(107, 80),
                  p(106, 78), p(104, 76), p(102, 76),
                  p(101, 84), p(94, 90), p(87, 92),
                  p(88, 90), p(88, 88), p(87, 87),
                  p(86, 91), p(82, 94), p(78, 96),
                  p(77, 92), p(74, 88), p(71, 86),
                  p(65, 85), p(60, 84), p(56, 81),
                  p(57, 81), p(58, 80), p(58, 80),
                  p(42, 83), p(30, 74), p(28, 62)});
}

void DrawLonghairRuff(Graphics& g, float brace, const SkinSpec& skin) {
    GraphicsPath bib;
    LonghairRuffOutline(bib, brace);
    Fill(g, bib, skin.ruff);
    DrawOutline(g, bib, skin.ruffEdge, 0.9f);
    DrawBodyMarks(g, bib, skin, Part::Ruff, brace);
}

void BodyOutline(GraphicsPath& silhouette, float brace, const SkinSpec& skin) {
    const float backY = skin.longhair ? 39 - 5 * brace : 46 - 6 * brace;
    if (skin.longhair) {
        Outline(silhouette, {{56, 60 - 19 * brace}, {66, 36 - 20 * brace}, {103, 33 - 9 * brace}, {125, backY},
                             {143, backY + (6 + 4 * brace) * 18 / 22}, {155, 54}, {161, 68},
                             {160, 68}, {159, 68}, {158, 68},
                             {164, 77}, {167, 88}, {165, 100},
                             {164, 98}, {163, 97}, {162, 96},
                             {162, 106}, {158, 113}, {151, 117},
                             {151, 115}, {150, 114}, {149, 113},
                             {145, 114}, {139, 110}, {136, 104},
                             {131, 92}, {127, 83}, {113, 84 + 3 * brace},
                             {95, 86 + 2 * brace}, {72, 91}, {58, 78 - 5 * brace},
                             {54, 74 - 11 * brace}, {53, 65 - 15 * brace}, {56, 60 - 19 * brace}});
        return;
    }
    const PointF shoulder[]{{62, 52 - 22 * brace}, {80, 42 - 22 * brace}, {106, 43 - 12 * brace}, {127, backY}};
    silhouette.AddBeziers(shoulder, static_cast<INT>(std::size(shoulder)));
    const PointF back[]{{127, backY}, {166.5f, backY + (3 + 6 * brace) * 39.5f / 21}, {171, 107},
                        {161.5f + 1.5f * brace, 127 - 3.5f * brace},
                        {158.65f + 1.95f * brace, 133 - 4.55f * brace}, {149, 133 - 3.5f * brace}, {143, 127 - 2 * brace},
                        {138, 122 - 0.75f * brace}, {139, 111}, {137, 101},
                        {135, 91}, {129, 84}, {117, 81 + 4 * brace}};
    silhouette.AddBeziers(back, static_cast<INT>(std::size(back)));
    const PointF belly[]{{117, 81 + 4 * brace}, {105, 78 + 8 * brace}, {93, 80 + 5 * brace}, {82, 79 + 3 * brace},
                         {71, 78 + brace}, {59, 79 - 5 * brace}, {53, 76 - 12 * brace}};
    silhouette.AddBeziers(belly, static_cast<INT>(std::size(belly)));
    const PointF neck[]{{53, 76 - 12 * brace}, {47, 73 - 19 * brace}, {49, 66 - 20 * brace}, {53, 60 - 22 * brace},
                        {55, 56 - 22 * brace}, {58, 54 - 22 * brace}, {62, 52 - 22 * brace}};
    silhouette.AddBeziers(neck, static_cast<INT>(std::size(neck)));
    silhouette.CloseFigure();
}

void DrawBody(Graphics& g, const GraphicsPath& silhouette, const GraphicsPath& farPaw,
              const SkinSpec& skin, float brace) {
    Fill(g, silhouette, skin.coat);
    DrawBodyMarks(g, silhouette, skin, Part::Body, brace);
    if (skin.outline) {
        const auto state = g.Save();
        if (farPaw.GetPointCount() > 0) g.SetClip(&farPaw, CombineModeExclude);
        DrawFurOutline(g, silhouette, skin);
        g.Restore(state);
    }
}

struct PawPress {
    PawPress(PointF contact, float direction, float press)
        : contact(contact), direction(direction), width(1.0f + 0.14f * press), depth(1.0f - 0.28f * press),
          spread(direction * 4.8f * press), sine(std::sin(-direction * 0.44f * press)),
          cosine(std::cos(0.44f * press)) {}

    PointF operator()(float x, float y) const {
        x = (x - contact.X) * width;
        y = (y - contact.Y) * depth;
        return {contact.X + x * cosine - y * sine + spread, contact.Y + x * sine + y * cosine};
    }

    PointF contact;
    float direction;
    float width;
    float depth;
    float spread;
    float sine;
    float cosine;
};

struct FrontPawTucks {
    float farTuck;
    float nearTuck;
};

FrontPawTucks PawTucks(const Pose& pose, const SkinSpec& skin) {
    // Skin sides are the cat's own. Its right front paw is the far paw.
    return {skin.missingRightFrontPaw ? 1.0f : pose.pawTuckLeft,
            skin.missingLeftFrontPaw ? 1.0f : pose.pawTuckRight};
}

// Shrinks a paw toward the belly line, narrowing it as it retracts.
void TuckMatrix(Matrix& matrix, float centerX, float tuck) {
    matrix.Translate(centerX, 74.0f);
    matrix.Scale(1.0f - 0.35f * tuck, 1.0f - 0.95f * tuck);
    matrix.Translate(-centerX, -74.0f);
}

void DrawToeCreases(Graphics& g, const PawPress& foot, Color crease) {
    const auto toe = [&foot](float x, float y) { return foot(foot.contact.X + foot.direction * x, foot.contact.Y + y); };
    Stroke(g, {toe(-4.3f, -8), toe(-4.3f, -5.8f), toe(-3.5f, -3.5f), toe(-2.4f, -2.1f)}, crease, 0.9f);
    Stroke(g, {toe(1.6f, -8.5f), toe(1.6f, -6.1f), toe(2.3f, -3.9f), toe(3.6f, -2.4f)}, crease, 0.9f);
}

void PaintPaw(Graphics& g, const GraphicsPath& paw, const SkinSpec& skin, const PawPress& foot, Part part,
              float lift) {
    Fill(g, paw, skin.coat);
    DrawMarks(g, paw, skin, part, 0, lift, [&](const Mark& mark, bool, PointF point) {
        return mark.space == Space::Foot ? foot(foot.contact.X + foot.direction * point.X, foot.contact.Y + point.Y)
                                         : point;
    });
}

void FarFrontPawOutline(GraphicsPath& paw, float lift, const PawPress& foot) {
    Outline(paw, {{58, 65 - 17 * lift}, {65, 59 - 18 * lift}, {77, 62 - 14 * lift}, {80, 70 - 13 * lift},
                  {82, 74 - 7 * lift}, {83, 77 - 3 * lift}, foot(82, 79),
                  foot(81, 85), foot(76, 90), foot(70, 90),
                  foot(63, 90), foot(59, 85), foot(59, 79),
                  {59, 75 - 5 * lift}, {55, 70 - 11 * lift}, {58, 65 - 17 * lift}});
}

void DrawFarFrontPaw(Graphics& g, GraphicsPath& paw, const SkinSpec& skin, float lift,
                     const PawPress& foot, float tuck) {
    if (tuck >= 0.999f) return;
    FarFrontPawOutline(paw, lift, foot);
    const auto paint = [&] {
        PaintPaw(g, paw, skin, foot, Part::FarPaw, lift);
        DrawFurOutline(g, paw, skin);
        DrawToeCreases(g, foot, skin.crease);
    };
    if (tuck <= 0) {
        paint();
        return;
    }
    // The paw retracts into the belly; the body hides whatever has already gone inside.
    const auto state = g.Save();
    Matrix fold;
    TuckMatrix(fold, 70.0f, tuck);
    g.MultiplyTransform(&fold);
    paint();
    g.Restore(state);
    paw.Transform(&fold);
}

void NearFrontPawOutline(GraphicsPath& paw, float lift, const PawPress& foot) {
    Outline(paw, {{99, 65 - 19 * lift}, {108, 61 - 17 * lift}, {119 - 4 * lift, 65 - 12 * lift},
                  {121 - 4 * lift, 75 - 9 * lift}, {122 - 3 * lift, 82 - 5 * lift}, foot(115, 92), foot(108, 93),
                  foot(101, 95), foot(95, 90), foot(95, 84),
                  {93 + 2 * lift, 80 - 4 * lift}, {91 + 4 * lift, 73 - 10 * lift}, {94 + 2 * lift, 69 - 15 * lift},
                  {95 + 2 * lift, 67 - 17 * lift}, {97, 66 - 18 * lift}, {99, 65 - 19 * lift}});
}

void DrawNearFrontPaw(Graphics& g, const GraphicsPath& body, const SkinSpec& skin,
                      float lift, float press, float tuck) {
    if (tuck >= 0.999f) return;
    GraphicsPath paw;
    const PawPress foot({107, 93}, 1.0f, press);
    NearFrontPawOutline(paw, lift, foot);
    const auto paint = [&](const GraphicsPath& bodyHere) {
        PaintPaw(g, paw, skin, foot, Part::NearPaw, lift);
        if (skin.outline) {
            const auto edge = g.Save();
            g.SetClip(&bodyHere, CombineModeExclude);
            DrawFurOutline(g, paw, skin);
            g.Restore(edge);
        }
        DrawToeCreases(g, foot, skin.crease);
    };
    if (tuck <= 0) {
        paint(body);
        return;
    }
    // The paw retracts into the belly; the body hides whatever has already gone inside.
    const auto state = g.Save();
    g.SetClip(&body, CombineModeExclude);
    Matrix fold;
    TuckMatrix(fold, 107.0f, tuck);
    g.MultiplyTransform(&fold);
    fold.Invert();
    std::unique_ptr<GraphicsPath> bodyInPawSpace(body.Clone());
    bodyInPawSpace->Transform(&fold);
    paint(*bodyInPawSpace);
    g.Restore(state);
}

bool HighBackAccessory(const SkinSpec& skin) {
    for (const auto& item : skin.accessories) {
        if (item.mark.part != Part::Body) continue;
        for (const auto& command : item.mark.path)
            for (const auto& point : command.points)
                if (point.X >= 90 && point.X <= 145 && point.Y < 38) return true;
    }
    return false;
}

void DrawDreams(Graphics& g, const Pose& pose, const SkinSpec& skin) {
    const bool compact = pose.dreamCount > 0 && HighBackAccessory(skin);
    for (int i = 0; i < pose.dreamCount; ++i) {
        const float phase = (pose.dreamAge - i * dreamStagger) / dreamLifetime;
        if (phase <= 0 || phase >= 1) continue;

        const float opacity = std::sin(3.14159265f * phase);
        const float rise = phase * (1.5f - 0.5f * phase);
        const float x = compact ? 131 + 9 * i + 5 * rise : 98 + 14 * i + 10 * rise;
        const float y = 31 - (compact ? 8 : 6) * i - 15 * rise;
        const float size = 6.7f + 1.6f * i + 1.7f * phase;
        const auto p = [&](float u, float v) { return PointF{x + size * u, y + size * v}; };
        const PointF letter[]{p(0, 0), p(0.27f, -0.07f), p(0.65f, -0.10f), p(0.94f, -0.09f),
                              p(0.74f, 0.24f), p(0.28f, 0.60f), p(0.04f, 0.94f),
                              p(0.34f, 0.88f), p(0.73f, 0.84f), p(1, 0.85f)};
        const auto stroke = [&](Color color, float thickness) {
            Pen pen(color, thickness);
            pen.SetLineJoin(LineJoinRound);
            pen.SetStartCap(LineCapRound);
            pen.SetEndCap(LineCapRound);
            g.DrawBeziers(&pen, letter, static_cast<INT>(std::size(letter)));
        };
        stroke(Color(static_cast<BYTE>(215 * opacity), 255, 252, 246), 0.26f * size + 1.5f);
        stroke(Color(static_cast<BYTE>(255 * opacity), 113, 108, 151), 0.26f * size);
    }
}

void DrawPetSymbols(Graphics& g, const Pose& pose, const SkinSpec& skin) {
    const float start = pose.petSymbolCount > 0 && HighBackAccessory(skin) ? 135.0f : 102.0f;
    for (int i = 0; i < pose.petSymbolCount; ++i) {
        const float phase = (pose.petSymbolAge - i * petSymbolStagger) / petSymbolLifetime;
        if (phase <= 0 || phase >= 1) continue;

        const float opacity = std::min(1.0f, phase * 7.0f) * std::min(1.0f, (1.0f - phase) * 2.6f);
        const float drift = std::sin(2 * 3.14159265f * phase);
        const float sway = i == 0 ? -drift : drift;
        const float x = start + 15 * i + 8 * phase + 1.7f * sway;
        const float y = 32 - 6 * i - 18 * phase - 0.8f * drift;
        const float pop = std::min(1.0f, phase * 5) - 1;
        const float size = (i == 0 ? 6.0f : 4.6f) * (1 + pop * pop * (1.55f * pop + 1));
        const float tilt = pose.petIsNote ? 0 : (i == 0 ? -0.16f : 0.21f) + 0.12f * sway;
        const float jelly = 0.14f * std::exp(-7 * phase) * std::sin(16 * phase);
        const auto p = [&](float dx, float dy) {
            return PointF{x + size * (1 + jelly) * (dx - tilt * dy), y + size * (1 - jelly) * (dy + tilt * dx)};
        };
        GraphicsPath symbol;
        if (pose.petIsNote) {
            // One continuous eighth-note silhouette stays legible at desktop scale.
            Outline(symbol, {p(0, -1.25f), p(0.18f, -1.05f), p(0.99f, -0.95f), p(0.81f, -0.18f),
                             p(0.72f, -0.43f), p(0.47f, -0.5f), p(0.25f, -0.54f),
                             p(0.25f, -0.2f), p(0.25f, 0.26f), p(0.25f, 0.56f),
                             p(0.25f, 1.08f), p(-0.71f, 1.32f), p(-0.84f, 0.85f),
                             p(-1.0f, 0.42f), p(-0.4f, 0.09f), p(0, 0.25f),
                             p(0, 0), p(0, -0.87f), p(0, -1.25f)});
        } else {
            Outline(symbol, {p(0, -0.31f), p(-0.50f, -1.19f), p(-1.22f, -0.64f), p(-0.92f, 0.01f),
                             p(-0.72f, 0.45f), p(-0.23f, 0.85f), p(0, 0.96f),
                             p(0.23f, 0.85f), p(0.72f, 0.45f), p(0.92f, 0.01f),
                             p(1.22f, -0.64f), p(0.50f, -1.19f), p(0, -0.31f)});
        }
        const BYTE fillAlpha = static_cast<BYTE>(246 * opacity);
        const BYTE edgeAlpha = static_cast<BYTE>(220 * opacity);
        SolidBrush fill(pose.petIsNote ? Color(fillAlpha, 43, 43, 46) : Color(fillAlpha, 255, 151, 184));
        Pen edge(pose.petIsNote ? Color(edgeAlpha, 115, 115, 119) : Color(edgeAlpha, 185, 82, 119), 0.85f);
        edge.SetLineJoin(LineJoinRound);
        g.FillPath(&fill, &symbol);
        g.DrawPath(&edge, &symbol);
        if (!pose.petIsNote)
            Stroke(g, {p(-0.69f, -0.20f), p(-0.68f, -0.36f), p(-0.57f, -0.46f), p(-0.44f, -0.46f)},
                   Color(static_cast<BYTE>(222 * opacity), 255, 249, 227), 0.18f * size);
    }
}

} // namespace

bool HitsPettingArea(PointF cursor, const Pose& pose, const SkinSpec& skin, float headroom) {
    if (cursor.X < 0 || cursor.X > foldedRight + 4 || cursor.Y < -headroom || cursor.Y > 134) return false;

    const float brace = UpperBodyBrace(pose, headroom);
    const auto head = PositionHead(pose, brace * fullHeadLift, skin.longhair);
    const float angle = head.angle * (3.14159265f / 180.0f);
    const float cosine = std::cos(angle), sine = std::sin(angle);
    const float dx = cursor.X - head.center.X, dy = cursor.Y - head.center.Y;
    const PointF local{cosine * dx + sine * dy, -sine * dx + cosine * dy};
    GraphicsPath shape;
    if (std::abs(local.X) <= 44 && local.Y >= -48 && local.Y <= 29) {
        if (skin.longhair) {
            LonghairFaceOutline(shape, head.settle, skin.roundFace);
            if (shape.IsVisible(local)) return true;
            for (float side : {-1.0f, 1.0f}) {
                shape.Reset();
                LonghairEarOutline(shape, side, pose, skin.ears);
                if (shape.IsVisible(local)) return true;
            }
        } else {
            ShorthairHeadOutline(shape, pose, head.settle, skin.ears);
            if (shape.IsVisible(local)) return true;
        }
    }
    if (cursor.X < 28 || cursor.Y < 10) return false;

    shape.Reset();
    BodyOutline(shape, brace, skin);
    if (shape.IsVisible(cursor)) return true;
    if (cursor.Y > 98) return false;

    const auto [farTuck, nearTuck] = PawTucks(pose, skin);
    shape.Reset();
    if (farTuck < 0.5f) {
        FarFrontPawOutline(shape, brace, PawPress({70, 90}, -1.0f, pose.brace));
        if (shape.IsVisible(cursor)) return true;
        shape.Reset();
    }
    if (nearTuck < 0.5f) {
        NearFrontPawOutline(shape, brace, PawPress({107, 93}, 1.0f, pose.brace));
        if (shape.IsVisible(cursor)) return true;
    }
    if (!skin.longhair) return false;

    shape.Reset();
    LonghairRuffOutline(shape, brace);
    return shape.IsVisible(cursor);
}

namespace {

void SetQuality(Graphics& g) {
    g.SetSmoothingMode(SmoothingModeAntiAlias);
    g.SetPixelOffsetMode(PixelOffsetModeHalf);
}

void PaintTail(Graphics& g, const Pose& pose, const SkinSpec& skin, float upperBodyBrace) {
    auto tail = pose;
    tail.brace = pose.tailBrace.value_or(pose.brace);
    const auto spine = TailSpine(tail, skin.longhair, skin.huntTail == HuntTail::Gentle);
    DrawTail(g, spine, pose.tailDirection < 0, skin, upperBodyBrace);
}

void PaintBody(Graphics& g, const Pose& pose, const SkinSpec& skin, float upperBodyBrace) {
    GraphicsPath body, farPaw;
    BodyOutline(body, upperBodyBrace, skin);
    const PawPress farFoot({70, 90}, -1.0f, pose.brace);
    const auto [farTuck, nearTuck] = PawTucks(pose, skin);
    DrawFarFrontPaw(g, farPaw, skin, upperBodyBrace, farFoot, farTuck);
    DrawAccessories(g, skin.accessories, Part::Body, false, 0, upperBodyBrace, BodyMarkPoint);
    DrawBody(g, body, farPaw, skin, upperBodyBrace);
    DrawAccessories(g, skin.accessories, Part::Body, true, 0, upperBodyBrace, BodyMarkPoint);
    DrawNearFrontPaw(g, body, skin, upperBodyBrace, pose.brace, nearTuck);
    if (skin.longhair) DrawLonghairRuff(g, upperBodyBrace, skin);
}

Pose HeadKey(Pose pose) {
    pose.swing = pose.curl = pose.tailDirection = pose.tailMotion = pose.tailTwitch = 0;
    pose.tailWave = pose.pawTuckLeft = pose.pawTuckRight = 0;
    pose.dreamCount = pose.petSymbolCount = 0;
    return pose;
}

} // namespace

HeadTransform StockHead(const Pose& pose, bool longhair) {
    const auto head = PositionHead(pose, 0, longhair);
    return {head.center, head.angle};
}

void Draw(Graphics& g, const Pose& pose, const SkinSpec& skin, float headroom,
          const PaintLayer& overBody, const PaintLayer& overHead) {
    SetQuality(g);
    const float brace = UpperBodyBrace(pose, headroom);
    PaintTail(g, pose, skin, brace);
    PaintBody(g, pose, skin, brace);
    if (overBody) overBody(g);
    DrawHead(g, pose, skin, brace * fullHeadLift, skin.accessories);
    if (overHead) overHead(g);
    DrawDreams(g, pose, skin);
    DrawPetSymbols(g, pose, skin);
}

// Source-over for premultiplied BGRA. Skip transparent blocks and copy opaque
// ones. Round each destination channel times (255 - alpha) to the nearest byte.
void RasterCache::Layer::Composite(BYTE* destination) const {
    const auto zero = _mm_setzero_si128();
    const auto half = _mm_set1_epi16(128);
    const auto full = _mm_set1_epi16(255);
    const auto blend = [&](const __m128i src, const __m128i dst) {
        auto alpha = _mm_shufflelo_epi16(src, _MM_SHUFFLE(3, 3, 3, 3));
        alpha = _mm_shufflehi_epi16(alpha, _MM_SHUFFLE(3, 3, 3, 3));
        auto product = _mm_mullo_epi16(dst, _mm_sub_epi16(full, alpha));
        product = _mm_add_epi16(product, half);
        return _mm_add_epi16(src, _mm_srli_epi16(_mm_add_epi16(product, _mm_srli_epi16(product, 8)), 8));
    };
    std::size_t i = 0;
    for (; i + 4 <= pixels.size(); i += 4) {
        auto src = _mm_loadu_si128(reinterpret_cast<const __m128i*>(pixels.data() + i));
        if (_mm_movemask_epi8(_mm_cmpeq_epi32(src, zero)) == 0xffff) continue;
        auto* out = reinterpret_cast<__m128i*>(destination + i * 4);
        if (_mm_movemask_epi8(_mm_cmpeq_epi32(_mm_srli_epi32(src, 24), _mm_set1_epi32(255))) != 0xffff) {
            const auto dst = _mm_loadu_si128(out);
            src = _mm_packus_epi16(blend(_mm_unpacklo_epi8(src, zero), _mm_unpacklo_epi8(dst, zero)),
                                   blend(_mm_unpackhi_epi8(src, zero), _mm_unpackhi_epi8(dst, zero)));
        }
        _mm_storeu_si128(out, src);
    }
    for (; i < pixels.size(); ++i) {
        const auto* src = reinterpret_cast<const BYTE*>(&pixels[i]);
        auto* dst = destination + i * 4;
        for (int c = 0; c < 4; ++c) {
            dst[c] = static_cast<BYTE>(src[c] + (dst[c] * (255 - src[3]) + 127) / 255);
        }
    }
}

void RasterCache::Render(BYTE* pixels, const Pose& pose, const std::shared_ptr<const SkinSpec>& skin,
                         int columns, int rows, int top, float scale) {
    if (!pixels || !skin || columns <= 0 || rows <= 0 || scale <= 0) return;
    const auto count = static_cast<std::size_t>(columns) * rows;
    std::memset(pixels, 0, count * 4);
    const auto paint = [&](BYTE* data, const auto& draw) {
        Bitmap bitmap(columns, rows, columns * 4, PixelFormat32bppPARGB, data);
        Graphics target(&bitmap);
        target.TranslateTransform(0, static_cast<float>(top));
        target.ScaleTransform(scale, scale);
        SetQuality(target);
        draw(target);
    };
    if (skin_ != skin || columns_ != columns || rows_ != rows || top_ != top || scale_ != scale) {
        body_ = {};
        head_ = {};
        previous_.reset();
        skin_ = skin;
        columns_ = columns;
        rows_ = rows;
        top_ = top;
        scale_ = scale;
        hasFront_ = std::any_of(skin->accessories.begin(), skin->accessories.end(), [](const auto& item) {
            return item.front && item.mark.part == Part::Head;
        });
    }
    // Two full-size layers, limited to 8 MiB in total. Wait for a repeated pose
    // before caching so a moving part is painted directly onto the destination.
    const bool reuse = previous_ && count <= 1024 * 1024;
    const bool sameBody = reuse && previous_->purr == pose.purr && previous_->brace == pose.brace &&
                          previous_->pawTuckLeft == pose.pawTuckLeft && previous_->pawTuckRight == pose.pawTuckRight;
    const bool sameHead = reuse && pose.chatter == 0 && HeadKey(pose).SameDrawing(HeadKey(*previous_));
    // During a blink the eyes change but the projected hair and crown do not.
    // Reuse the head buffer for just the front accessories in that case.
    const bool sameFront = reuse && !sameHead && hasFront_ &&
        previous_->purr == pose.purr && previous_->nuzzle == pose.nuzzle && previous_->yawn == pose.yawn &&
        previous_->headCursor.value_or(previous_->cursor).Equals(pose.headCursor.value_or(pose.cursor)) &&
        previous_->brace == pose.brace && previous_->alert == pose.alert &&
        previous_->cursor.X == pose.cursor.X && previous_->cursor.Y == pose.cursor.Y &&
        previous_->earTwitch == pose.earTwitch && previous_->grooveTilt == pose.grooveTilt &&
        previous_->grooveNod == pose.grooveNod &&
        previous_->headNudge.x == pose.headNudge.x && previous_->headNudge.y == pose.headNudge.y &&
        previous_->headNudge.angle == pose.headNudge.angle;
    previous_ = pose;
    previous_->chatterCode = {}; // Never keep a borrowed view across frames.
    if (!sameBody) body_.pixels.clear();
    if ((!sameHead && !sameFront) || frontOnly_ != sameFront) head_.pixels.clear();
    frontOnly_ = sameFront;
    const float brace = UpperBodyBrace(pose, top / scale);
    const auto body = [&](Graphics& g) { PaintBody(g, pose, *skin, brace); };
    const auto head = [&](Graphics& g, HeadPass pass) {
        DrawHead(g, pose, *skin, brace * fullHeadLift, skin->accessories, pass);
    };
    const auto composite = [&](Layer& layer, const auto& draw) {
        if (layer.pixels.empty()) {
            try {
                layer.pixels.resize(count);
            } catch (const std::bad_alloc&) {
                paint(pixels, draw);
                return;
            }
            paint(reinterpret_cast<BYTE*>(layer.pixels.data()), draw);
        }
        layer.Composite(pixels);
    };
    // Finish a Graphics session before reading or writing its backing memory.
    // With no hits, render the entire frame in one pass.
    if (!sameBody && !sameHead && !sameFront) {
        paint(pixels, [&](Graphics& g) {
            PaintTail(g, pose, *skin, brace);
            body(g);
            head(g, HeadPass::All);
            DrawDreams(g, pose, *skin);
            DrawPetSymbols(g, pose, *skin);
        });
        return;
    }
    paint(pixels, [&](Graphics& g) {
        PaintTail(g, pose, *skin, brace);
        if (!sameBody) body(g);
    });
    if (sameBody) composite(body_, body);
    if (!sameHead) {
        paint(pixels, [&](Graphics& g) { head(g, sameFront ? HeadPass::BehindAccessories : HeadPass::All); });
    }
    if (sameHead || sameFront) {
        composite(head_, [&](Graphics& g) { head(g, sameFront ? HeadPass::FrontAccessories : HeadPass::All); });
    }
    if (pose.dreamCount || pose.petSymbolCount) {
        paint(pixels, [&](Graphics& g) {
            DrawDreams(g, pose, *skin);
            DrawPetSymbols(g, pose, *skin);
        });
    }
}

bool Pose::SameDrawing(const Pose& other) const {
    if (purr != other.purr || nuzzle != other.nuzzle || yawn != other.yawn) return false;
    if (alert != 0 && !headCursor.value_or(cursor).Equals(other.headCursor.value_or(other.cursor))) return false;
    if (headNudge.x != other.headNudge.x || headNudge.y != other.headNudge.y ||
        headNudge.angle != other.headNudge.angle || tailBrace != other.tailBrace) return false;
    if (swing != other.swing || curl != other.curl || eyeOpen != other.eyeOpen ||
        tailDirection != other.tailDirection || alert != other.alert || tailMotion != other.tailMotion ||
        hunt != other.hunt || brace != other.brace || tailTwitch != other.tailTwitch ||
        chatter != other.chatter || earTwitch != other.earTwitch || squint != other.squint ||
        pawTuckLeft != other.pawTuckLeft || pawTuckRight != other.pawTuckRight ||
        tailWave != other.tailWave || blendDozeEyes != other.blendDozeEyes ||
        grooveNod != other.grooveNod || grooveTilt != other.grooveTilt) return false;
    if (alert != 0 && (cursor.X != other.cursor.X || cursor.Y != other.cursor.Y)) return false;
    if (tailWave != 0 && tailWavePhase != other.tailWavePhase) return false;
    if (chatter != 0 && (chatterAge != other.chatterAge || chatterCode != other.chatterCode)) return false;
    if (dreamCount != other.dreamCount || (dreamCount != 0 && dreamAge != other.dreamAge)) return false;
    if (petSymbolCount != other.petSymbolCount ||
        (petSymbolCount != 0 && (petSymbolAge != other.petSymbolAge || petIsNote != other.petIsNote))) return false;
    return peekTarget.has_value() == other.peekTarget.has_value() &&
           (!peekTarget || (peekTarget->X == other.peekTarget->X && peekTarget->Y == other.peekTarget->Y));
}

void DrawDreamOverlay(Graphics& g, const Pose& pose, const SkinSpec& skin) {
    g.SetSmoothingMode(SmoothingModeAntiAlias);
    g.SetPixelOffsetMode(PixelOffsetModeHalf);
    DrawDreams(g, pose, skin);
}

void DrawTrayIcon(Graphics& g, const SkinSpec& skin) {
    g.SetSmoothingMode(SmoothingModeAntiAlias);
    const bool longhair = skin.longhair;
    const float scale = longhair ? 0.33f : 0.36f;
    g.ScaleTransform(scale, scale);
    g.TranslateTransform(longhair ? -11.0f : -15.5f, -2.0f);
    DrawHead(g, {faceCenter, 0, 0, 1, 1, 1, 1, 0, 0}, skin, 0, {});
}

} // namespace cat
