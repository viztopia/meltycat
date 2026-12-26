#include "cardboard_renderer.h"

#include <algorithm>
#include <cmath>

namespace cardboard {
namespace {
using Path = std::vector<double>;
using Paint = unsigned;
constexpr Paint paper = 0xEDBC7EFF, ink = 0x6D442EFF, deep = 0x442D26FF, shadow = 0xA25E38FF, inside = 0x9F6034FF,
                fold = 0xC67B44FF, card = 0xDEA262FF, cream = 0xFFE9B9FF, gum = 0xDC5736FF;
double clamp(double x) {
    return std::clamp(x, 0., 1.);
}
double mix(double a, double b, double t) {
    return a + (b - a) * t;
}
double gate(double t, double a, double b, double c, double d) {
    return Ease(t, a, b) * (1 - Ease(t, c, d));
}
double peak(double t, double a, double b, double c) {
    return gate(t, a, b, b, c);
}
double rad(double a) {
    return a * 3.141592653589793 / 180;
}
struct Canvas {
    Gdiplus::Graphics& g;
    double alpha = 1;
    std::vector<std::pair<Gdiplus::GraphicsState, double>> states;
    explicit Canvas(Gdiplus::Graphics& graphics) : g(graphics) {
        save();
        g.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
    }
    ~Canvas() { restore(); }
    void save() { states.emplace_back(g.Save(), alpha); }
    void restore() {
        g.Restore(states.back().first);
        alpha = states.back().second;
        states.pop_back();
    }
    void translate(double x, double y) { g.TranslateTransform(float(x), float(y)); }
    void scale(double x, double y) { g.ScaleTransform(float(x), float(y)); }
    void rotate(double a) { g.RotateTransform(float(a / rad(1))); }
    Gdiplus::Color color(Paint p) const { return Gdiplus::Color((UINT((p & 255) * alpha + .5) << 24) | (p >> 8)); }
    void draw(Gdiplus::GraphicsPath& path, Paint fill, Paint stroke, double width) {
        if (fill) {
            Gdiplus::SolidBrush brush(color(fill));
            g.FillPath(&brush, &path);
        }
        if (stroke) {
            Gdiplus::Pen pen(color(stroke), float(width));
            pen.SetLineJoin(Gdiplus::LineJoinRound);
            pen.SetLineCap(Gdiplus::LineCapRound, Gdiplus::LineCapRound, Gdiplus::DashCapRound);
            g.DrawPath(&pen, &path);
        }
    }
};
void line(Canvas& g, const Path& p, Paint stroke, double width = .8, Paint fill = 0, bool close = false) {
    Gdiplus::GraphicsPath path;
    for (size_t i = 2; i < p.size(); i += 2)
        path.AddLine(float(p[i - 2]), float(p[i - 1]), float(p[i]), float(p[i + 1]));
    if (close)
        path.CloseFigure();
    g.draw(path, fill, stroke, width);
}
void poly(Canvas& g, const Path& p, Paint fill, Paint stroke = ink, double width = .86) {
    line(g, p, stroke, width, fill, true);
}
void curve(Canvas& g, const Path& p, Paint stroke, double width) {
    Gdiplus::GraphicsPath path;
    path.AddBezier(float(p[0]), float(p[1]), float(p[2]), float(p[3]), float(p[4]), float(p[5]), float(p[6]),
                   float(p[7]));
    g.draw(path, 0, stroke, width);
}
void roundRect(Canvas& g, double x, double y, double w, double h, double r, Paint fill, Paint stroke = 0,
               double width = .8) {
    Gdiplus::GraphicsPath path;
    if (!r)
        path.AddRectangle(Gdiplus::RectF(float(x), float(y), float(w), float(h)));
    else {
        float d = float(2 * r);
        for (int i = 0; i < 4; ++i)
            path.AddArc(float(i == 0 || i == 3 ? x : x + w - d), float(i < 2 ? y : y + h - d), d, d, 180.f + 90.f * i,
                        90.f);
        path.CloseFigure();
    }
    g.draw(path, fill, stroke, width);
}
void dot(Canvas& g, double x, double y, double rx, double ry, Paint fill) {
    Gdiplus::GraphicsPath path;
    path.AddEllipse(float(x - rx), float(y - ry), float(2 * rx), float(2 * ry));
    g.draw(path, fill, 0, 0);
}
void placeBox(Canvas& g, const Box& b) {
    g.translate(b.x, 72. + b.y);
    g.rotate(rad(b.a));
    g.translate(0, -72.);
}

// MARK: Behind the cat

void drawBack(Canvas& g, const Scene& d) {
    auto& b = d.box;
    auto& p = d.plan;
    double t = d.t;
    double extra = b.extra;
    auto L = [extra](double x) { return x - extra; };
    if (b.x < -210) {
        return;
    }
    g.save();
    g.alpha = (0.18 * (1 - clamp(-b.y / 13)));
    dot(g, b.x - extra / 2, 72.5, 46 + extra / 2, 1.54, 0x46301EFF);
    g.restore();
    g.save();
    placeBox(g, b);
    double open = b.flap;
    double folded = gate(t, p.stop + 0.01, p.stop + 0.54, p.fold + 0.76, p.close - 0.20);
    double flapY = 37 - 17.5 * open * (1 - 0.995 * folded) + 2.2 * b.recoil;
    double flapX = 38.8 + 5.8 * open * (1 - folded);
    double rim = 48.;
    // Back wall and an untucked lid. Warm foil tape never changes width.
    poly(g, {L(-43), rim, L(-38.8), 36.7, 38.8, 36.7, 43, rim, 43, rim + 7, L(-43), rim + 7}, inside, ink, 1);
    poly(g, {L(-38.8), 36.7, L(-flapX), flapY, flapX, flapY, 38.8, 36.7}, card, ink, 1.03);
    if (open > 0.15) {
        g.save();
        g.alpha = (clamp((open - 0.15) / 0.48) * (1 - folded));
        poly(g, {-8.2, 36.43, -8.9, flapY + 0.31, 2.9, flapY + 0.31, 3.6, 36.43}, 0xC17A44FF, 0);
        line(g, {L(-37.8), 36.1, 38.8, 36.1}, shadow, 0.75);
        line(g, {L(-flapX) + 1.4, flapY + 1, flapX - 1.8, flapY + 1}, cream, 0.72);
        int lines = 29 + int(round(extra / 3));
        for (int i = 0; i < lines; ++i) {
            double x = L(-flapX) + 3 + double(i) * (flapX * 2 - 6 + extra) / double(lines - 1);
            line(g, {x, flapY + 0.29, x + 0.67, flapY + 1.1}, inside, 0.36);
        }
        line(g, {-32, 32.6, -25, 32.6}, 0x9D593169, 0.72);
        g.restore();
    }
    // Leave the near end open for the cat's head.
    {
        g.save();
        g.translate(-extra, 0);
        g.scale(-1, 1);
        poly(g, {38.8, 36.7, 43, rim, 43, 70, 38.8, 62}, fold, ink, 0.86);
        double w = ((17 - 2.25 * b.wing * b.wing) * open + 1.42 * b.recoil) * b.leftWing;
        double a = 6 * open + 4 * b.recoil + 13 * b.wing;
        poly(g, {38.8, 36.7, 38.8 + w, 36.7 + a, 43 + w, rim + a - 1.4, 43, rim}, paper, ink, 0.98);
        if (w > 6.5) {
            line(g, {40.4, 38.9, 38.16 + w, 38.25 + a}, cream, 0.69);
            line(g, {38.05 + w, 37.14 + a, 41.60 + w, rim + a - 2.09}, shadow, 0.56);
        }
        g.restore();
    }
    if (open < 0.997) {
        double h = (1 - open) * 11.4;
        double y = rim - h;
        poly(g, {L(-43), rim, L(-43) + 4.1 * (1 - open), y, 43 - 4.1 * (1 - open), y, 43, rim}, paper, ink, 1);
        line(g, {L(-40.5), y + 0.56 * h, 40.5, y + 0.56 * h}, fold, 0.67);
        poly(g, {-8.4, rim, -8.56, y, 3.12, y, 3.49, rim}, 0xE96A46FF, 0);
        line(g, {-7.2, y + 0.6, -6.96, rim - 0.65}, 0xFBA378FF, 0.66);
    }
    g.restore();
}

// MARK: In front of the cat

void label(Canvas& g, double extra) {
    // Off-centre adhesive and an unbranded address slip.
    poly(g, {-8.4, 58.7,  3.7,  58.7, 3.7,  70.9,  2.1,  70,   1.2,   70.84, -0.18,
             69.7, -1.81, 70.8, -3.1, 69.8, -4.61, 70.6, -6.2, 69.88, -8.4,  70.6},
         gum, 0);
    line(g, {-7.23, 59.7, -7.3, 68.9}, 0xF78658FF, 0.57);
    g.save();
    g.translate(26.1, 65.2);
    g.rotate(-0.053);
    roundRect(g, -12, -4.27, 24, 8.42, 0.69, 0xFFF0CBFF, 0xB9804CFF, 0.59);
    for (auto [x, w] : std::initializer_list<Point>{
             {-9.95, 1.02}, {-7.99, 0.45}, {-6.39, 0.82}, {-4.74, 1.43}, {-2.87, 0.58}, {-1.42, 0.77}, {0.13, 1.17}}) {
        line(g, {x, -2.48, x, 2.04}, 0x5F4B39FF, w);
    }
    line(g, {3.9, -1.62, 9.59, -1.62}, shadow, 0.8);
    line(g, {3.9, 0.19, 8.6, 0.19}, shadow, 0.65);
    line(g, {3.9, 2.18, 7, 2.18}, shadow, 0.65);
    g.restore();
    g.save();
    if (extra != 0) {
        g.translate(-extra, 0);
    }
    for (double x : {-36.1, -30.7}) {
        line(g, {x, 67.89, x, 62.15}, ink, 1.01);
        line(g, {x - 1.79, 64.03, x, 61.98, x + 1.79, 64.03}, ink, 1.13);
    }
    line(g, {-38.5, 68.97, -28.43, 68.97}, ink, 0.79);
    g.restore();
}

void face(Canvas& g, const Scene& d) {
    auto& b = d.box;
    double extra = b.extra, rim = 48, pitch = 27;
    auto L = [extra](double x) { return x - extra; };
    auto top = [&](int i) { return rim + (i == b.column ? b.dent : 0); };
    Path p = {L(-43), rim};
    int cells = int(ceil(extra / pitch));
    if (cells > 0) {
        for (int i = -cells; i < 0; ++i) {
            p.insert(p.end(), {std::max(L(-40.5), double(i - 1) * pitch - pitch / 2 + 0.01), top(i),
                               double(i - 1) * pitch + pitch / 2 - 0.01, top(i)});
        }
    }
    p.insert(p.end(), {std::max(L(-40.5), extra != 0 ? -40.49 : -40.5),
                       top(0),
                       -13.51,
                       top(0),
                       -13.49,
                       top(1),
                       13.49,
                       top(1),
                       13.51,
                       top(2),
                       40.5,
                       top(2),
                       43,
                       rim,
                       43,
                       71.17,
                       42.17,
                       72,
                       L(-42.17),
                       72,
                       L(-43),
                       71.17});
    poly(g, p, card, ink, 1.13);
    roundRect(g, L(-42.42), 50.46, 84.83 + extra, 8.52, 0, 0xD79253FF);
    if (b.dent < 0.025) {
        line(g, {L(-42.08), 49.05, 42.38, 49.05}, cream, 0.78);
    }
    line(g, {L(-42.43), 59.55, 42.43, 59.55}, fold, 0.86);
    line(g, {L(-41.8), 70.8, 41.88, 70.8}, 0xBA754389, 0.65);
    label(g, extra);
}

void pupil(Canvas& g, double x, double y, double w, double h, double a, double side, double look, double lighting = 0) {
    g.save();

    g.translate(x, y);
    g.rotate(a * side);
    if (h < 0.24) {
        curve(g, {-w, 0, -0.67, 0.55, 0.72, 0.55, w, 0}, ink, 0.94);
        g.restore();
        return;
    }
    dot(g, 0.05, 0.74, w + 0.47, h + 0.1, cream);
    dot(g, 0, 0, w + 0.25, h, ink);
    dot(g, 0, -0.045, w, h * 0.91, deep);
    if (lighting > 0.001) {
        g.save();
        g.alpha = (clamp(lighting));
        dot(g, 0.11 * side, 0, w * 0.76, h * 0.84, 0xFFE099FF);
        dot(g, 0.12 * side + 0.67 * look, 0, w * 0.47, h * 0.76, 0x3B302AFF);
        if (h > 1.38) {
            dot(g, -0.25 + 0.53 * look, -0.68, 0.45, 0.47, 0xFFF8D6FF);
        }
        g.restore();
    }
    g.restore();
}

void tear(Canvas& g, double x, double y, double side, double amount) {
    g.save();
    g.translate(x, y);
    g.rotate(-0.18 * side);
    g.scale(amount, amount);
    poly(g, {-1.7,  -1.03, -2.67, -1.97, -1.52, -1.7, -0.14, -2.5, 0.73, -1.87, 2.31, -2.21, 1.82, -0.77, 2.37,
             -0.04, 1.69,  1.1,   2.26,  2.01,  0.61, 1.89,  -0.3, 2.42, -1.11, 1.75, -2.3,  2.03, -2.01, 0.32},
         fold, 0);
    g.restore();
}

void mini(Canvas& g, const Scene& d, const Bit& k) {
    auto& p = d.plan;
    auto& b = d.box;
    double t = d.t, rim = 48;
    int i = k.i;
    double f = k.f, rise = k.rise, x = k.x, y = k.y, tilt = k.tilt, gape = k.gape;
    double hit = k.hit ? *k.hit : p.bites[2 - i];
    double hole = Ease(t, hit - 0.016, hit + 0.061);
    double lean = f * rise, dent = b.column == i ? b.dent : 0;
    double earL = rise * (k.lag ? 0.57 + 0.4 * Ease(t, k.q + 0.75, k.q + 1.23) : 1);
    double earR = rise * (k.lag ? 1 : i == 2 ? 0.87 : 1);
    double dark = clamp(rise * 1.7);
    double ty = y + dent, top = -3.64 - 3.1 * f, base = 7.38 - 0.23 * f - dent;
    double baseWidth = 13.45 - 2.12 * f;
    double lx = -baseWidth + 0.81 * f, rx = baseWidth - 0.91 * f;
    double earHeight = 7.8;
    double eyl = top - earHeight * earL, eyr = top - earHeight * earR;
    double scuffed = gate(t, p.fold + 0.07, p.fold + 0.26, p.close + 0.16, p.close + 0.48);
    if (rise > 0.01 && ty < rim - 1.5) {
        g.save();
        g.g.SetClip(Gdiplus::RectF(float(x - 14), float(rim - 33), 28, 33.4f), Gdiplus::CombineModeIntersect);
        poly(g, {x - 6.42, ty + 2.07, x + 6.4, ty + 2.07, x + 9.06, rim + 1.72, x - 9.06, rim + 1.72}, fold, ink, 0.94);
        poly(g, {x - 4.82, ty + 3.17, x + 4.82, ty + 3.1, x + 4.03, rim + 1.24, x - 4.55, rim + 1.24}, cream, 0);
        for (double side : {-1, 1}) {
            double e = x + side * 6.51;
            poly(g, {e - 2.42, ty + 4, e + 2.8, ty + 4, e + 2.8, rim + 1.34, e - 2.31, rim + 1.34}, paper, ink, 0.63);
        }
        g.restore();
    }
    g.save();
    g.translate(x, ty);
    g.rotate(rad(tilt));
    // A bite pair stays on this panel all the way from the fresh puncture to the folded cat.
    double lh = mix(top, top + 0.97, lean), rh = mix(top, top + 0.97, lean);
    Paint fills[] = {0xF4C987FF, 0xEDB46BFF, 0xEDBE7BFF};
    Path shape = {lx,
                  eyl,
                  -3.83,
                  lh,
                  4.2,
                  rh,
                  rx,
                  eyr,
                  baseWidth,
                  2 + 2.55 * f,
                  baseWidth - 3.87 * f,
                  base,
                  1.05,
                  base + 0.19 * rise,
                  -baseWidth + 3.82 * f,
                  base,
                  -baseWidth,
                  2 + 2.75 * f};
    poly(g, shape, fills[((i % 3) + 3) % 3], f < 0.05 ? 0xA86B3DFF : ink, 0.58 + 0.44 * rise);
    if (f < 0.965) {
        g.save();
        g.alpha = (clamp(1 - f * 1.05));
        line(g, {-13.13, top + 0.29, 13.13, top + 0.29}, ink, 0.68);
        line(g, {-12.94, top + 1.08, 12.89, top + 1.08}, cream, 0.64);
        double q = -12.5;
        while (q < 12.7) {
            line(g, {q, top + 0.08, q + 0.64, top + 1.09}, shadow, 0.46);
            q += 2.4;
        }
        if (i != 0) {
            for (int j = 0; j < 3; ++j) {
                line(g, {-12.96, top + 1.97 + double(j) * 2.63, -12.96, top + 3.08 + double(j) * 2.63}, ink, 0.52);
            }
        }
        g.restore();
    }
    if (f > 0.001) {
        g.save();
        g.alpha = (clamp(f * 1.5));
        for (double side : {-1, 1}) {
            double ex = (side == -1 ? lx : rx) * side, ey = side == -1 ? eyl : eyr;
            g.save();
            g.scale(side, 1);
            double e = clamp((top - ey) / 7.8);
            if (e > 0.06) {
                poly(g, {ex - 0.82, ey + 1.93 * e, 4.94, top + 0.94, ex - 0.61, top + 3.08 * e}, 0xCA7241FF, 0);
                line(g, {ex - 0.85, ey + 1.66 * e, ex - 0.71, top + 2.91 * e}, cream, 0.55);
            }
            poly(g,
                 {baseWidth - 0.52, 1.49, baseWidth - 0.43, 2 + 2.55 * f, baseWidth - 4.1 * f, base - 0.33, 1.53,
                  base - 0.42},
                 side == -1 ? 0xDFA164FF : 0xD79A5DFF, 0);
            line(g, {6.99, 2.38, 10.32, 1.82}, 0x7F523BFF, 0.69);
            line(g, {6.93, 3.88, 9.55, 4.24}, 0x7F523BFF, 0.66);
            g.restore();
        }
        poly(g, {-5.73, 6.8, 0, 2.47, 5.72, 6.8, 0, 7.07}, cream, 0);
        if (i == 1) {
            poly(g, {-2.89, top + 0.85, 2.8, top + 0.85, 0.49, -1.5}, 0xC67B43FF, 0);
        }
        if (i == 0) {
            poly(g, {lx + 0.41, top + 0.71, -3.9, top + 1.36, -9.94, -2.01}, 0xB26F3EFF, 0);
        }
        if (i == 2) {
            poly(g, {5.91, top + 1.16, 10.3, top - 1.32, 10.34, top + 2.4}, 0xB07546FF, 0);
        }
        poly(g, {-1.24, 2.01, 1.25, 2.01, 0, 3.16}, ink, 0);
        if (gape > 0.04) {
            dot(g, 0, 5.03, 3.97, 2.04 * gape, deep);
            for (double side : {-1, 1}) {
                poly(g, {side * 1.55, 4.36, side * 3.45, 4.46, side * 2.59, 4.73 + 3.35 * gape}, 0xFFFADEFF, 0);
            }
        }
        g.restore();
    }
    if (hole > 0) {
        for (double side : {-1, 1}) {
            double px = 4.8 * side, py = 0.02 * side;
            if (f == 0) {
                tear(g, px, py, side, hole * (1 - 0.43 * scuffed));
            }
            pupil(g, px, py, hole * (1.48 + 1.13 * f), hole * (2.02 + 0.73 * f) * k.eye, 0.14 * (1 - f), side, k.right,
                  dark);
        }
    }
    if (rise > 0.02) {
        for (double side : {-1, 1}) {
            g.save();
            g.scale(side, 1);
            g.alpha = (clamp(rise * 2));
            line(g, {0.04, 3.11, 1.27, 3.84, 2.02, 3.53}, ink, 0.48);
            g.restore();
        }
    }
    g.restore();
}

void nextFold(Canvas& g, const Bit& k) {
    if (k.baby <= 0) {
        return;
    }
    double v = k.babyFold;
    int i = k.i;
    g.save();
    g.translate(27. * double(i - 1), 48. + 3.7 - 1.2 * v);
    g.rotate(rad(v * std::array<int, 3>{-7, 5, -2}[i]));
    if (v > 0.001) {
        g.save();
        g.alpha = (clamp(v * 2.47));
        double top = -1.94 - v * 0.94, end = top - v * 3.38;
        poly(g, {-6.08, end, -1.98, top, 1.79, top, 6.12, end, 5.79, 2.14, 3.51, 4.19, -3.77, 4.19, -5.75, 2.43},
             0xFAD394FF, ink, 0.81);
        for (double side : {-1, 1}) {
            poly(g, {side * 5.37, end + 1.27, side * 3.21, top + 0.32, side * 5.12, top + 1.11}, fold, 0);
        }
        poly(g, {-0.91, 1.51, 0.91, 1.51, 0, 2.44}, ink, 0);
        g.restore();
    }
    for (double side : {-1, 1}) {
        pupil(g, 2.63 * side, 0, (1.05 + 0.13 * v) * k.baby, (1.24 + 0.24 * v) * k.baby * (1 - k.babyBlink), 0.1, side,
              0.05, v * 0.19);
    }
    g.restore();
}

void littlePaws(Canvas& g, const Scene& d, const Bit& k) {
    double late = k.lag ? 0.47 : 0;
    double w = gate(d.t, k.q + 0.23, k.q + 0.42, d.plan.fold + late, d.plan.fold + 0.21 + late);
    if (!std::isfinite(w) || w == 0) {
        return;
    }
    for (double side : {-1, 1}) {
        g.save();
        g.translate(k.x + side * 7.44, 48. + 0.66 + side * k.tilt * 0.048);
        g.scale(1, w);
        poly(g, {-2.76, -1.9, -2.61, 1.72, -1.53, 2.78, 1.42, 2.78, 2.82, 1.38, 2.65, -1.9}, cream, ink, 0.79);
        line(g, {-0.69, 1.49, -0.69, 2.47}, fold, 0.55);
        line(g, {0.76, 1.49, 0.76, 2.47}, fold, 0.55);
        g.restore();
    }
}

void flecks(Canvas& g, double z, double x, double y, double scale, int seed, int amount = 5) {
    if (!(z >= 0 && z <= 0.86)) {
        return;
    }
    auto random = [v = unsigned(seed + 213)]() mutable {
        auto a = v += 0x6D2B79F5u;
        a = (a ^ (a >> 15)) * (a | 1u);
        a ^= a + ((a ^ (a >> 7)) * (a | 61u));
        return (a ^ (a >> 14)) / 4294967296.;
    };
    g.save();
    g.translate(x, y);
    g.scale(scale, scale);
    for (int i = 0; i < amount; ++i) {
        double side = i % 2 == 0 ? 1 : -1;
        double vx = side * (11 + random() * 51), vy = -36 - random() * 55;
        double px = side * 4.7 + vx * z, py = vy * z + 158 * z * z;
        double spin = side * (1 + random() * 14);
        double fadeStart = 0.37 + random() * 0.11;
        double fade = 1 - Ease(z, fadeStart, 0.75 + random() * 0.10);
        double w = 0.7 + random() * 0.82;
        g.save();
        g.translate(px, py);
        g.rotate(spin * z);
        g.scale(w, w * (0.46 + 0.44 * sin(z * 12 + double(i))));
        g.alpha = (fade);
        poly(g, {-1.84, -0.46, 0.4, -1.19, 1.84, -0.47, 1.63, 0.82, -0.6, 1.04}, i % 3 == 1 ? cream : 0xD89549FF,
             0x885637FF, 0.52);
        g.restore();
    }
    g.restore();
}

void tick(Canvas& g, double x, double y, double weight, double side = 1) {
    if (weight <= 0) {
        return;
    }
    g.save();
    g.translate(x, y);
    g.scale(side, 1);
    g.scale(weight, weight);
    g.alpha = (clamp(weight * 1.5));
    for (int j = 0; j < 2; ++j) {
        double a = -0.92 + 0.59 * double(j);
        line(g, {3 * cos(a), 3 * sin(a), 8.2 * cos(a), 8.2 * sin(a)}, ink, 1.33);
    }
    g.restore();
}

void drawFront(Canvas& g, const Scene& d) {
    auto& p = d.plan;
    auto& b = d.box;
    auto& c = d.cat;
    double t = d.t;
    if (b.x < -210) {
        return;
    }
    g.save();
    placeBox(g, b);
    face(g, d);
    for (auto& k : d.bits) {
        mini(g, d, k);
    }
    for (auto& k : d.bits) {
        littlePaws(g, d, k);
    }
    if (!d.six) {
        for (auto& k : d.bits) {
            nextFold(g, k);
        }
    }
    if (b.flap < 0.99) {
        double a = clamp(1 - b.flap);
        poly(g, {-8.5, 48. - 0.1, 3.6, 48. - 0.1, 3.61, 48. + 11.21 * a, -8.43, 48. + 11.21 * a}, gum, 0);
        line(g, {-7.25, 48. + 0.37, -7.26, 48. + 10.73 * a}, 0xF78D63FF, 0.7);
    }
    g.restore();
    // Only the ivory tips are in front of the paper. The jaw itself stays behind the lip.
    if (c.lock > 0.1 && c.pose.chatter > 0.13) {
        g.save();
        g.alpha = (c.pose.chatter);
        for (int i : {0, 3}) {
            auto& a = c.fangs;
            poly(g, {a[i].x, a[i].y, a[i + 1].x, a[i + 1].y, a[i + 2].x, a[i + 2].y}, 0xFFF5D9FF, 0x624432FF, .32);
        }
        g.restore();
    }
    auto bumps = d.bumps;
    if (!d.noChip)
        for (int i = 0; i < 3; ++i)
            bumps.push_back({p.bites[i], 44.18, 51.97, i});
    for (auto h : bumps) {
        double z = t - h.at;
        flecks(g, z - 0.008, h.x, h.y, 1.03, 17 + h.k * 29, 5);
        double kick = peak(z, -0.016, 0.064, 0.197);
        for (double side : {-1, 1}) {
            tick(g, h.x - 0.18 + side * 10.1, h.y - 4.46, kick * 0.74, side);
        }
    }
}

// The chip that clings to the last fang, then flies off with a little spit. Drawn between the cat and the box front.
void drawChip(Canvas& g, const Scene& d) {
    if (d.noChip) {
        return;
    }
    auto& p = d.plan;
    auto& c = d.cat;
    double t = d.t;
    double when = p.spitAt, z = t - when, amount = gate(t, p.free + .05, p.free + .23, when + .35, when + .70);
    if (amount < 0.002) {
        return;
    }
    double x, y, a;
    if (z < 0) {
        auto tooth = c.head.Face(-4.8, 16.95);
        x = tooth.x;
        y = tooth.y;
        a = rad(c.head.angle + 11 + 2.74 * sin(t * 13.75));
    } else {
        auto mark = d.chipOrigin;
        x = mark.x - 73 * z;
        y = mark.y - 65 * z + 192 * z * z;
        a = 0.45 - 12 * z;
    }
    g.save();
    g.translate(x, y);
    g.rotate(a);
    g.scale(amount, amount);
    poly(g, {-2.1, -0.89, 0.87, -1.61, 1.9, -0.23, 0.98, 0.18, 1.98, 2.13, -1.79, 2.73, -0.81, 1.04, -2.12, 0.87},
         paper, ink, 0.59);
    line(g, {-0.86, -0.42, 0.56, 1.92}, fold, 0.52);
    g.restore();
}

// Fade each complete layer, never individual fills and outlines. Use the destination
// transform for the temporary bitmap so the result stays aligned at fractional DPI.
void DrawLayer(Gdiplus::Graphics& target, const Scene& scene, void (*paint)(Canvas&, const Scene&)) {
    if (scene.alpha <= 0) return;
    if (scene.alpha >= 1) {
        Canvas canvas(target);
        paint(canvas, scene);
        return;
    }
    Gdiplus::Matrix transform;
    target.GetTransform(&transform);
    Gdiplus::RectF bounds;
    target.GetVisibleClipBounds(&bounds);
    Gdiplus::PointF corners[] = {{bounds.X, bounds.Y}, {bounds.GetRight(), bounds.GetBottom()}};
    transform.TransformPoints(corners, 2);
    const int x = int(std::floor(corners[0].X)), y = int(std::floor(corners[0].Y));
    const int width = int(std::ceil(corners[1].X)) - x, height = int(std::ceil(corners[1].Y)) - y;
    if (width <= 0 || height <= 0) return;
    Gdiplus::Bitmap bitmap(width, height, PixelFormat32bppPARGB);
    {
        Gdiplus::Graphics layer(&bitmap);
        layer.Clear(Gdiplus::Color(0, 0, 0, 0));
        transform.Translate(float(-x), float(-y), Gdiplus::MatrixOrderAppend);
        layer.SetTransform(&transform);
        Canvas canvas(layer);
        paint(canvas, scene);
    }
    Gdiplus::ColorMatrix fade{};
    for (int i = 0; i < 5; ++i) fade.m[i][i] = 1;
    fade.m[3][3] = float(scene.alpha);
    Gdiplus::ImageAttributes attributes;
    attributes.SetColorMatrix(&fade);
    const auto saved = target.Save();
    target.ResetTransform();
    target.DrawImage(&bitmap, Gdiplus::Rect(x, y, width, height), 0, 0, width, height, Gdiplus::UnitPixel, &attributes);
    target.Restore(saved);
}
} // namespace

void DrawBack(Gdiplus::Graphics& graphics, const Scene& scene) {
    DrawLayer(graphics, scene, drawBack);
}
void DrawFront(Gdiplus::Graphics& graphics, const Scene& scene) {
    if (!scene.noChip && scene.t >= scene.plan.free && scene.t < scene.plan.spitAt + .70)
        DrawLayer(graphics, scene, drawChip);
    DrawLayer(graphics, scene, drawFront);
}
void Blend(cat::Pose& p, const Scene& scene, double weight) {
    if (weight <= 0) return;
    const auto& c = scene.cat;
    const auto& to = c.pose;
    const auto m = [weight](float from, double target) { return float(mix(from, target, weight)); };
    p.tailBrace = m(p.brace, to.tailBrace);
    p.headNudge = {m(p.headNudge.x, c.dx), m(p.headNudge.y, c.dy), m(p.headNudge.angle, c.angle)};
    if (p.headCursor) {
        p.headCursor->X = m(p.headCursor->X, to.cursor.x);
        p.headCursor->Y = m(p.headCursor->Y, to.cursor.y);
    }
    p.yawn = m(p.yawn, 0);
    p.purr = m(p.purr, 0);
    p.nuzzle = m(p.nuzzle, 0);
    p.cursor = {m(p.cursor.X, to.cursor.x), m(p.cursor.Y, to.cursor.y)};
    p.swing = m(p.swing, to.swing);
    p.curl = m(p.curl, 0);
    p.eyeOpen = m(p.eyeOpen, to.eyeOpen);
    p.alert = m(p.alert, to.alert);
    p.tailMotion = m(p.tailMotion, to.tailMotion);
    p.hunt = m(p.hunt, to.hunt);
    p.brace = m(p.brace, to.brace);
    p.tailTwitch = m(p.tailTwitch, to.tailTwitch);
    p.chatter = m(p.chatter, to.chatter);
    p.earTwitch = m(p.earTwitch, to.earTwitch);
    p.squint = m(p.squint, to.squint);
    p.pawTuckLeft = m(p.pawTuckLeft, to.pawTuckLeft);
    p.pawTuckRight = m(p.pawTuckRight, to.pawTuckRight);
    p.tailWave = m(p.tailWave, to.tailWave);
    p.grooveNod = m(p.grooveNod, 0);
    p.grooveTilt = m(p.grooveTilt, 0);
    if (weight >= .5) {
        p.dreamCount = p.petSymbolCount = 0;
        p.tailWavePhase = float(to.tailWavePhase);
        p.chatterAge = 0;
        p.chatterCode = {};
        p.blendDozeEyes = false;
        p.peekTarget.reset();
    }
}
} // namespace cardboard
