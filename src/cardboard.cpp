#include "cardboard.h"

#include <algorithm>
#include <cmath>
#include <cstdint>

namespace cardboard {
namespace {
constexpr double rim = 48, contact = 44, pitch = 27, home = -53, out = 10000;
double clamp(double x, double a = 0, double b = 1) {
    return std::clamp(x, a, b);
}
double mix(double a, double b, double w) {
    return a + (b - a) * w;
}
double u(double t, double a, double b) {
    return clamp((t - a) / (b - a));
}
double s(double t, double a, double b) {
    double x = u(t, a, b);
    return x * x * (3 - 2 * x);
}
double gate(double t, double a, double b, double c, double d) {
    return s(t, a, b) * (1 - s(t, c, d));
}
double peak(double t, double a, double b, double c) {
    return gate(t, a, b, b, c);
}
double damp(double t, double k, double f) {
    return t < 0 ? 0 : sin(t * f) * exp(-t * k);
}
double lead(double t, double a, double b) {
    return 1 - pow(1 - u(t, a, b), 3);
}
double rad(double a) {
    return a * 3.141592653589793 / 180;
}
double smooth(double t, std::initializer_list<Point> list) {
    auto prev = *list.begin();
    for (auto it = list.begin() + 1; it != list.end(); ++it) {
        if (t <= it->x)
            return mix(prev.y, it->y, s(t, prev.x, it->x));
        prev = *it;
    }
    return prev.y;
}

struct Aim {
    double z, x, y;
};
struct Plan {
    std::array<double, 3> bites{};
    double free, stop, hint, wake, again, fold, close, exit, duration, spitAt;
    std::array<double, 6> folds{}, looks{}, answers{};
    int lagger = 1;
    bool automatic = false;
    std::optional<Aim> manual;
};

// Seed 17 selects order 2,0,1. JS evaluates every array element on every pass.
Plan Stock() {
    auto next = [seed = uint32_t{17}]() mutable {
        auto a = seed += 0x6D2B79F5u;
        a = (a ^ (a >> 15)) * (a | 1u);
        a ^= a + ((a ^ (a >> 7)) * (a | 61u));
        return (a ^ (a >> 14)) / 4294967296.0;
    };
    Plan p{};
    p.bites[0] = 3.48 + next() * .16;
    p.bites[1] = p.bites[0] + .85 + .26 * next();
    p.bites[2] = p.bites[1] + 1.35 + .55 * next();
    p.free = p.bites[2] + .66;
    p.stop = p.free + .78;
    p.hint = p.stop + .68;
    p.wake = p.hint + .79;
    for (int i = 0; i < 3; ++i) {
        const int n = (i + 1) % 3;
        p.folds[i + 3] = p.wake + std::array<double, 3>{0, .44, .94 + .26 * next()}[n];
        p.looks[i + 3] = p.wake + 2.43 + n * .117;
        p.answers[i + 3] = p.wake + 4.01 + std::array<double, 3>{.03, .09, .56 + next() * .32}[n];
    }
    p.again = p.answers[4] + .69;
    p.fold = p.again + 2.14;
    p.close = p.fold + 1.26;
    p.exit = p.close + 1.22;
    p.duration = ceil((p.exit + 2.51) * 30) / 30;
    p.spitAt = p.wake + 3.61;
    return p;
}
const Plan stock = Stock();
const Plan automatic = [] {
    Plan p = stock;
    p.automatic = true;
    p.hint = p.wake = p.again = out;
    p.fold = p.spitAt = p.stop + .77;
    p.close = p.stop + 1.91;
    p.exit = p.stop + 2.62;
    p.duration = ceil((p.exit + 2.43) * 30) / 30;
    p.folds.fill(out);
    p.looks.fill(out);
    p.answers.fill(out);
    return p;
}();
constexpr double reach = 11.8;
const double releaseAt = stock.free + .026;
const double rewardTime = stock.duration - releaseAt;
double Slot(int k) {
    return pitch * (1 - k);
}
double Goal(int k) {
    return contact - Slot(k);
}

Head StockHead(const Pose& c, bool longhair) {
    double lift = c.brace * 20, cx = 56 + lift * .12, cy = 53 - lift;
    double dx = c.cursor.x - cx, dy = c.cursor.y - cy;
    double scale = c.alert / sqrt(dx * dx + dy * dy + 6400);
    double x = dx * scale, y = dy * scale, droop = 1 - c.alert;
    return {{cx + x * 1.6 + droop * droop * 5.5, cy + y * 1.25 + droop * (longhair ? 8.8 : 5.8)},
            -4 * x - 17 * droop,
            x * .31,
            y * .25};
}
Box BoxAt(double t, const Plan& p) {
    double x = mix(-238, home, lead(t, 0.15, 1.13)) + 4 * damp(t - 1, 5.8, 14);
    x += -5 * peak(t, 1.66, 1.95, 2.21) + 19 * s(t, 1.99, 2.33) + (contact - pitch - home - 19) * s(t, 2.40, 2.94) +
         2.2 * damp(t - 2.94, 7, 17);
    double y = -3.8 * peak(t, 0.69, 0.91, 1.08) - 2.2 * peak(t, 1.08, 1.18, 1.31) - 3.1 * peak(t, 2, 2.16, 2.32) -
               6.6 * peak(t, 2.39, 2.63, 2.92);
    double a = -4.8 * gate(t, 0.43, 0.72, 0.9, 1.08) + 1.2 * damp(t - 1.08, 5, 17) + 2.2 * peak(t, 1.99, 2.13, 2.32) -
               4.3 * peak(t, 2.38, 2.65, 2.91);
    const double flap = gate(t, 1.1, 1.57, p.close - 0.28, p.close + 0.04);
    double recoil = damp(t - 1.54, 4.8, 13);
    double dent = 0, pressure = 0;
    int column = 0;
    const double wing = -0.82 * peak(t, 1.76, 1.94, 2.075) + 0.59 * peak(t, 1.99, 2.12, 2.31) -
                        1.16 * peak(t, 2.14, 2.36, 2.49) + 0.69 * peak(t, 2.4, 2.64, 2.9) +
                        0.47 * damp(t - 2.94, 6, 18);
    for (int j = 0; j < 3; ++j) {
        const double z = t - p.bites[j];
        x += j < 2 ? 9 * s(z, 0.04, 0.26) + 18 * s(z, 0.17, 0.55) + 2.6 * damp(z - 0.55, 8, 19)
                   : 8 * s(z, 0.04, 0.25) + 3.5 * peak(z, 0.25, 0.41, 0.58);
        if (z > -0.4 && z < 0.66) {
            column = 2 - j;
            const bool last = j == 2;
            dent =
                1.5 * peak(z, -0.065, 0.045, 0.16) + 0.6 * gate(z, 0.01, 0.09, last ? 0.53 : 0.16, last ? 0.63 : 0.26);
            pressure = gate(z, -0.07, 0.02, last ? 0.55 : 0.185, last ? 0.62 : 0.29);
        }
        recoil += 0.55 * damp(z - 0.04, 6, 22);
    }
    const double jolt = t - p.free;
    x += (home - (contact + pitch + 8)) * s(jolt, 0, 0.73) - 4.7 * damp(jolt - 0.73, 5.4, 16);
    y += -6 * peak(jolt, 0.075, 0.29, 0.53) - 1.3 * peak(jolt, 0.53, 0.59, 0.7);
    a += -7.2 * peak(jolt, 0.02, 0.21, 0.51) + 2.4 * damp(jolt - 0.51, 7.5, 19);
    recoil += 0.7 * damp(jolt - 0.53, 5, 18);
    for (int i = 3; i < 6; ++i)
        recoil += .3 * damp(t - p.answers[i], 8, 24);
    recoil += -0.65 * damp(t - p.close, 7, 19);
    x += 4 * peak(t, p.exit - 0.33, p.exit - 0.02, p.exit + 0.26) - 189 * pow(u(t, p.exit, p.exit + 1.05), 1.6);
    y += -3 * peak(t, p.exit + 0.09, p.exit + 0.31, p.exit + 0.5);
    a += -3.9 * peak(t, p.exit + 0.09, p.exit + 0.31, p.exit + 0.5);
    return {x, y, a, flap, recoil, dent, pressure, column, wing};
}

Cat CatAt(double t, const Plan& p, const Box& b, bool longhair) {
    const double free = p.free, stop = p.stop, wake = p.wake, hint = p.hint, fold = p.fold, close = p.close;
    const double again = p.again, exit = p.exit;

    const double rev = gate(t, 0.72, 1.49, exit + 0.8, exit + 2.32);
    Pose c{};
    c.alert = rev;
    const double inspect = gate(t, 1.17, 1.71, 1.98, 2.32);
    const double advance = gate(t, 2.22, 2.98, free + 0.1, stop + 0.14);
    const double peek = gate(t, stop + 0.1, stop + 0.65, wake - 0.17, wake + 0.21);
    const double surprise = gate(t, wake + 0.02, wake + 0.29, wake + 1.12, wake + 1.98);
    const double shock = gate(t, again + 0.17, again + 0.39, again + 1.32, fold + 0.19);
    const double check = gate(t, fold + 0.12, fold + 0.43, close + 0.11, close + 0.46);
    const double secondLook = gate(t, close + 0.25, close + 0.44, exit + 0.04, exit + 0.32);
    const double read = gate(t, wake + 2, wake + 2.31, wake + 3.21, wake + 3.65);
    const double lookAtUs = gate(t, again + 0.72, again + 1.01, fold + 0.05, fold + 0.25);
    double hunt = inspect * 0.32 + surprise * 0.8 + 0.35 * read + shock * 0.99 + 0.28 * check + 0.61 * secondLook +
                  0.4 * peak(t, hint + 0.065, hint + 0.22, hint + 0.49);
    hunt += gate(t, 1.94, 2.31, 2.87, 3.18) * 0.49 + gate(t, free - 0.04, free + 0.1, stop - 0.45, stop + 0.03) * 0.88;
    double body =
        0.68 * advance + 0.12 * inspect + 0.12 * peek + 0.51 * surprise + 0.13 * read + 0.61 * shock + 0.2 * secondLook;
    double stretch = -2.8 * inspect - 5.7 * advance - 4 * peek - 1.4 * surprise - 1.1 * read - 2 * check;
    double down = -6.2 * advance + 1.3 * inspect + 3.8 * peek - 1.9 * surprise + 2.4 * check - 0.87 * shock;
    double tilt = 2.9 * inspect - 4.1 * peek - 5.4 * surprise - 14.4 * read + 2.3 * check + 6 * secondLook;
    double eye = smooth(t, {{0, 0},
                            {0.7, 0},
                            {0.97, 0.27},
                            {1.12, 0.25},
                            {1.4, 0.86},
                            {1.67, 1},
                            {exit + 0.9, 1},
                            {exit + 1.69, 0.57},
                            {exit + 2.25, 0}});
    double squint = 0, tw = 0, blink = 0, lock = 0;
    double tx = 0, ty = 0, angle = 0;
    for (auto [at, sign] : std::initializer_list<Point>{{0.47, -1.0},
                                                        {0.74, -1},
                                                        {1.57, 1},
                                                        {free + 0.34, -1},
                                                        {hint + 0.14, 1},
                                                        {wake + 1.44, -1},
                                                        {again + 0.18, 1},
                                                        {fold + 0.82, -1},
                                                        {exit + 0.26, -1}}) {
        tw += sign * peak(t, at, at + 0.064, at + 0.153);
    }
    for (double q : {1.88, p.bites[1] + 0.58, stop - 0.06, wake + 1.85, wake + 3.55, fold + 0.49, exit + 0.36}) {
        blink += gate(t, q - 0.059, q + 0.004, q + 0.048, q + 0.159);
    }
    double targetX = mix(b.x + 26, 46, advance);
    double targetY = 56 - 30 * gate(t, wake, wake + 1.42, fold, fold + 0.15);
    targetX =
        mix(targetX, b.x + pitch * (0.25 + 0.6 * cos(2.8 * (t - wake))), gate(t, stop, stop + 0.28, exit - 0.42, exit));
    targetX = mix(targetX, 56, lookAtUs);
    targetY = mix(targetY, 40, lookAtUs);
    c.cursor = {mix(targetX, 8, advance), mix(targetY, 91, advance)};
    double chompPulse = 0, ear = 0;
    for (int j = 0; j < 3; ++j) {
        const double z = p.manual ? (j == 0 ? p.manual->z : -15) : t - p.bites[j];
        const bool last = j == 2 && !p.manual;
        const double approach = gate(z, -0.365, -0.16, last ? 0.535 : 0.213, last ? 0.694 : 0.397);
        const double pinch = gate(z, -0.048, 0.017, last ? 0.508 : 0.16, last ? 0.624 : 0.285);
        const double grin = gate(z, -0.273, -0.127, last ? 0.515 : 0.206, last ? 0.61 : 0.287);
        const double tipX = p.manual ? p.manual->x : b.x + pitch * double(1 - j),
                     tipY = p.manual ? p.manual->y : rim + 3.64 + b.dent;
        if (approach > 0) {
            lock = approach;
            tx = tipX;
            ty = tipY - 9.5 * (1 - s(z, -0.158, 0)) - 6.75 * s(z, last ? 0.549 : 0.2, last ? 0.646 : 0.306);
            angle = std::array<double, 3>{0.25, -0.45, 0.55}[j] * pinch +
                    (1 - pinch) * std::array<double, 3>{4.2, -2.6, 2.8}[j];
            body += 0.13 * peak(z, -0.34, -0.156, 0.004) - 0.078 * pinch;
        }
        chompPulse += grin;
        const double squeeze = gate(z, -0.078, 0.015, last ? 0.42 : 0.135, last ? 0.61 : 0.264);
        eye *= 1 - squeeze;
        squint += squeeze;
        ear += (j == 1 ? 1 : -1) * peak(z, -0.01, 0.06, 0.17);
        hunt += 0.31 * peak(z, -0.39, -0.249, -0.081);
    }
    if (t >= free - 0.15 && t <= free + 0.65) {
        const double kick = peak(t, free - 0.02, free + 0.16, free + 0.62);
        tilt += 6.2 * kick;
        stretch += 6 * kick;
        down -= 6 * kick;
        eye *= 1 - gate(t, free - 0.079, free + 0.026, free + 0.068, free + 0.17);
    }
    // A chip clings to the last fang.
    const double sp = t - p.spitAt;
    const double spit = gate(sp, -0.15, -0.036, 0.026, 0.117);
    const double flick = peak(sp, -0.08, 0.038, 0.278);
    chompPulse += spit;
    tilt += 4.7 * flick;
    stretch += -2.42 * flick + 3.9 * shock;
    down += 2.05 * flick - 3.7 * peak(sp, -0.23, -0.084, 0.013);
    body += 0.15 * peak(sp, -0.23, -0.084, 0.169);
    eye *= 1 - clamp(blink);
    c.earTwitch = clamp(tw + ear, -1, 1);
    c.eyeOpen = clamp(eye);
    c.squint = clamp(squint);
    c.chatter = clamp(chompPulse);

    c.hunt = clamp(hunt);
    c.brace = clamp(body);
    const double tailBrace = clamp(0.14 * advance + 0.17 * surprise + 0.37 * shock +
                                   0.21 * gate(t, free, free + 0.16, stop - 0.12, stop + 0.31) + 0.05 * inspect);
    c.tailMotion = rev * 0.8;
    c.swing =
        0.12 * sin(t * 2.68 + 0.09) + 0.095 * sin(t * 0.88 - 0.5) + 0.55 * peak(t, again, again + 0.31, again + 0.74);
    c.tailWave = 0.16 * gate(t, 2.3, 2.69, free + 0.26, stop + 0.3) +
                 0.19 * gate(t, wake + 0.29, wake + 1.2, again + 0.19, fold + 0.17);
    c.tailWavePhase = 4.65 * t;
    c.tailTwitch = 0.24 * sin(8 * t) * rev;
    for (double at : {p.bites[0], p.bites[1], p.bites[2], hint + .18, again, close})
        c.tailTwitch += .83 * damp(t - at, 4.91, 16.7);
    c.pawTuckLeft = 0.55 * (1 - rev);
    c.pawTuckRight = 0.08 * (1 - rev);

    c.tailBrace = tailBrace;
    auto h = StockHead(c, longhair);
    auto raw = h;
    h.angle = mix(raw.angle + tilt, angle, lock);
    auto q = h.Face(0, 18.5);
    h.center.x += mix(stretch, tx - q.x, lock);
    h.center.y += mix(down + .38 * sin(t * 2.31), ty - q.y, lock);
    Cat cat{c, h, h.center.x - raw.center.x, h.center.y - raw.center.y, h.angle - raw.angle, {}, lock};
    int index = 0;
    for (double side : {-1., 1.}) {
        cat.fangs[index++] = h.Face(2.9 * side, 14.8);
        cat.fangs[index++] = h.Face(6.2 * side, 14.6);
        cat.fangs[index++] = h.Face(4.8 * side, 14.8 + 3.7 * c.chatter);
    }
    return cat;
}
Bit LittleAt(double t, const Plan& p, int i) {
    const bool lag = p.lagger == i;
    const double q = p.folds[i + 3], z = t - p.answers[i + 3];
    const double late = lag ? 0.51 : 0;
    const double f = gate(t, q, q + 0.22, p.fold + 0.16 + late, p.fold + 0.46 + late);
    const double rise =
        gate(t, q + 0.07, q + 0.41, p.fold + 0.035 + (lag ? 0.53 : 0), p.fold + 0.33 + (lag ? 0.53 : 0));
    const double bounce = damp(t - q - 0.41, 5.5, 16);
    const double cock = gate(t, p.looks[i + 3], p.looks[i + 3] + 0.3, p.wake + 3.34 + double(i) * 0.07,
                             p.wake + 3.74 + double(i) * 0.074);
    const double tip = gate(z, -0.237, 0.015, 0.103, 0.34);
    const double up = peak(z, -0.51, -0.24, -0.07);
    const double tilt = (-13.1 * cock + 4 * bounce + (lag ? 3.6 : -1.4) * rise) * (1 - tip);
    const double y = rim + 3.64 - 12.5 * f - 4.65 * rise - 3.6 * bounce + 9.29 * tip - 3.5 * up;
    const double x = double(i - 1) * pitch + (lag ? 1 : -0.5) * rise * (1 - tip);
    double eye = 1;
    const double hintBlink = i == 2 ? gate(t, p.hint, p.hint + 0.059, p.hint + 0.107, p.hint + 0.204) : 0;
    const double wink =
        i == 2 && !p.automatic ? gate(t, p.close + 0.34, p.close + 0.405, p.close + 0.506, p.close + 0.649) : 0;
    eye *= (1 - hintBlink) * (1 - wink);
    for (double at :
         {q + 0.15, p.wake + 2.03 + double(2 - i) * 0.117, p.answers[i + 3] + 0.01, p.again + 0.2 + double(i) * 0.07}) {
        eye *= 1 - gate(t, at - 0.067, at, at + 0.07, at + 0.163);
    }
    const double right = gate(t, q + 0.19, q + 0.54, p.answers[i + 3] - 0.66, p.answers[i + 3] - 0.298) +
                         0.38 * gate(z, 0.19, 0.34, 0.69, 0.79);
    const double stagger = double(2 - i) * 0.109;
    return {i,
            x,
            y,
            tilt,
            f,
            rise,
            bounce,
            tip,
            eye,
            right,
            gate(z, -0.22, -0.09, 0.11, 0.19),
            gate(t, p.answers[i + 3], p.answers[i + 3] + 0.04, p.fold + 0.04, p.fold + 0.24),
            gate(t, p.again + 0.05 + stagger, p.again + 0.29 + stagger, p.fold - 0.24 + i * 0.09,
                 p.fold - 0.04 + double(i) * 0.09),
            gate(t, p.again + stagger, p.again + 0.091 + stagger, p.again + 0.195 + stagger, p.again + 0.29 + stagger),
            std::nullopt,
            q,
            lag};
}

Scene Sample(double t, const Plan& plan, bool longhair) {
    Scene d{};
    d.t = t;
    d.alpha = 1 - s(t, plan.exit + .1, plan.exit + .7);
    d.plan = {plan.free, plan.stop, plan.fold, plan.close, plan.spitAt, plan.bites};
    if (t >= plan.spitAt && t < plan.spitAt + .71)
        d.chipOrigin = CatAt(plan.spitAt, plan, BoxAt(plan.spitAt, plan), longhair).head.Face(-4.8, 16.95);
    d.box = BoxAt(t, plan);
    d.cat = CatAt(t, plan, d.box, longhair);
    for (int i = 0; i < 3; ++i)
        d.bits.push_back(LittleAt(t, plan, i));
    return d;
}
} // namespace

Point Head::Face(double x, double y) const {
    double px = x * cos(yaw) + 16 * sin(yaw);
    double py = y * cos(pitch) + (16 * cos(yaw) - x * sin(yaw)) * sin(pitch);
    double a = rad(angle);
    return {center.x + px * cos(a) - py * sin(a), center.y + px * sin(a) + py * cos(a)};
}

double Ease(double t, double a, double b) {
    return s(t, a, b);
}
double Home(int n) {
    return home + 14.9 * (n - 3);
}
double Needed(int n) {
    const double extra = pitch * (n - 3);
    const double held = 60 + extra - Home(n);
    const double finished = 43 + 17.0 / 8 + extra - home;
    return std::max(held, finished) + 2;
}
int Cells(double room) {
    for (int n = 6; n >= 3; --n)
        if (room >= Needed(n))
            return n;
    return 0;
}

int Visit::Count() const {
    if (mode == Mode::Auto || mode == Mode::DoneAuto)
        return static_cast<int>(
            std::count_if(stock.bites.begin(), stock.bites.end(), [this](double t) { return now >= t + .006; }));
    return static_cast<int>(std::count_if(marks.begin(), marks.end(), [](auto& m) { return m.has_value(); }));
}

bool Visit::Available() const {
    return (mode == Mode::Manual && !completed) || (mode == Mode::Auto && now >= 1.13 && now < stock.bites[2] + .006);
}

bool Visit::Take(double t, bool longhair, const Scene* visible) {
    Advance(t);
    if (held)
        return false;
    if (mode == Mode::Auto) {
        double seen = visible && abs(visible->t - now) < .12 ? visible->t : now;
        if (seen < 1.13 || seen >= stock.bites[2] + .006)
            return false;
        for (int k = 0; k < 3; ++k)
            if (seen >= stock.bites[k] + .006)
                marks[k] = Mark{stock.bites[k], contact, false};
        entry = visible && seen == visible->t ? *visible : Sample(seen, automatic, longhair);
        entryTime = now;
        mode = Mode::Manual;
        x = entry->box.x;
        minX = std::min(home, x);
        Emit("takeover");
    } else if (!Available())
        return false;
    held = true;
    lastInput = lastMotion = now;
    return true;
}

void Visit::Finish(double t, bool cancel) {
    if (cancel && bite && !bite->hit)
        bite->linked = false;
    Advance(t);
    held = false;
    prime.reset();
    if (completed)
        *completed = std::max(*completed, now + .12);
}

void Visit::Advance(double t) {
    if (!std::isfinite(t))
        return;
    now = std::max(t, now);
    if (mode == Mode::Auto && now >= automatic.duration) {
        mode = Mode::DoneAuto;
        Emit("end-auto");
    } else if (mode == Mode::Manual) {
        if (bite) {
            auto& b = *bite;
            double age = now - b.at;
            if (age >= .214 && !b.hit)
                b.linked = false;
            if (b.linked && !b.hit && age + 1e-7 >= .071) {
                double pos = x + Slot(b.k);
                if (!marks[b.k] && abs(pos - contact) <= reach) {
                    marks[b.k] = Mark{now, pos, true};
                    b.hit = true;
                    Emit("punch", b.k);
                    if (Count() == capacity)
                        completed = now + .31;
                } else
                    b.linked = false;
            }
            if (age >= .316)
                bite.reset();
        }
        if (completed && !held && now >= *completed) {
            mode = capacity >= limit ? Mode::Reward : Mode::Swap;
            start = now;
            Emit(mode == Mode::Reward ? "reward" : "next");
            prime.reset();
            bite.reset();
        }
        // A pending punch and a full box waiting for release own their transition.
        if (mode == Mode::Manual && !completed && !bite && now - lastMotion >= (held ? 20 : 6)) {
            held = false;
            prime.reset();
            mode = Mode::Leaving;
            start = now;
            Emit("leave");
        }
    } else if (mode == Mode::Leaving && now - start >= .6) {
        mode = Mode::Gone;
        Emit("end-leave");
    } else if (mode == Mode::Swap && now - start >= 1.22) {
        ++capacity;
        marks = {};
        entry.reset();
        completed.reset();
        x = minX = Home(capacity);
        lastInput = lastMotion = start = now;
        mode = Mode::Manual;
        Emit("box", capacity);
    } else if (mode == Mode::Reward && now - start >= rewardTime) {
        mode = Mode::Done;
        Emit("end-reward");
    }
}

void Visit::Move(double target, double t) {
    if (!held || mode != Mode::Manual || completed || !std::isfinite(target) || !std::isfinite(t) || t < now - 1e-6)
        return;
    double from = x;
    x = clamp(target, minX, Goal(capacity - 1) + 8);
    double delta = abs(x - from), dir = x > from ? 1. : -1., speed = delta / clamp(t - lastInput, .012, .16);
    lastInput = t;
    if (bite && (abs(x + Slot(bite->k) - contact) > reach || (dir * bite->dir < 0 && delta > 2.65 && !bite->hit)))
        bite->linked = false;
    Advance(t);
    if (mode != Mode::Manual || delta < .001 || completed)
        return;
    lastMotion = now;
    prime.reset();
    if (delta > 17.8 || speed > 158)
        return;
    // A valid step is shorter than a cell, so it can cross at most one goal.
    for (int k = 0; k < capacity; ++k) {
        if ((from - Goal(k)) * dir < 0 && (x - Goal(k)) * dir >= 0) {
            if (marks[k])
                revAt = now;
            else if (!bite && now - lastStart >= .304) {
                bite = Bite{k, now, dir, true, false};
                lastStart = now;
                Emit("catch", k);
            }
            return;
        }
    }
    if (!bite)
        for (int k = 0; k < capacity; ++k) {
            double distance = (Goal(k) - x) * dir;
            if (!marks[k] && distance > 0 && distance < 13.8)
                prime = Preview{k, distance};
        }
}

Scene Visit::Frame(bool longhair) const {
    if (mode == Mode::Auto || mode == Mode::DoneAuto)
        return Sample(std::min(now, automatic.duration), automatic, longhair);
    double age = now - start;
    if (mode == Mode::Reward || mode == Mode::Done) {
        double elapsed = std::min(age, rewardTime), t = releaseAt + elapsed;
        auto d = Sample(t, stock, longhair);
        double settle = s(elapsed, 0, .8);
        d.box.x += (x - BoxAt(releaseAt, stock).x) * (1 - settle);
        d.box.extra = pitch * (capacity - 3);
        d.box.leftWing = mix(1, .125, s(elapsed, .16, .85));
        d.six = true;
        d.bits.clear();
        Plan p = stock;
        p.lagger = -3;
        p.answers.fill(out);
        for (int i = 3 - capacity; i <= 2; ++i) {
            p.folds[i + 3] = p.wake + std::array<double, 6>{0, .29, .61, .94, 1.29, 1.69}[2 - i];
            p.looks[i + 3] = p.wake + 2.46 + (2 - i) * .113;
            auto bit = LittleAt(t, p, i);
            bit.eye *= 1 - .9 * gate(t - stock.again - .69 - (i + 3) * .081, -.043, .012, .052, .151);
            bit.hit = i < 0 ? -10 : stock.bites[2 - i];
            bit.baby = bit.babyFold = bit.babyBlink = 0;
            d.bits.push_back(bit);
        }
        return d;
    }
    double settle = entry ? 1 - s(now, entryTime, entryTime + .19) : 0;
    if (settle >= .99999)
        return *entry;
    Scene d{};
    d.noChip = true;
    d.t = now;
    Box& b = d.box;
    b.x = x;
    b.flap = 1;
    if (entry) {
        b.y = entry->box.y * settle;
        b.a = entry->box.a * settle;
        b.wing = entry->box.wing * settle;
        b.flap = mix(1, entry->box.flap, settle);
        b.recoil = entry->box.recoil * settle;
    }
    bool incoming = mode == Mode::Swap && age >= .55;
    int n = capacity + int(incoming);
    b.extra = pitch * (n - 3);
    const bool leaving = mode == Mode::Leaving || mode == Mode::Gone;
    if (leaving) {
        age = std::min(age, .6);
        d.alpha = 1 - s(age, .15, .55);
    }
    if (mode == Mode::Swap || leaving) {
        double q = incoming ? age - .55 : age;
        b.x = incoming ? mix(-218, Home(n), lead(q, 0, .65)) : mix(x, -218, s(q, .02, .54));
        b.flap = incoming ? s(q, .29, .64) : 1 - s(q, .06, .32);
        double bump = incoming ? peak(q, .33, .47, .67) : peak(q, .10, .24, .47);
        b.y = -5.7 * bump;
        b.a = (incoming ? 2.2 : -3.9) * bump;
        b.recoil = leaving ? 0 : .26 * damp(q - .49, 8, 16);
    }
    double idle = now - lastMotion, motion = held ? 1 : 1 - s(idle, .6, 1.85);
    bool linked = bite && bite->linked, preview = !bite && prime && held && idle < .34;
    int active = linked ? bite->k : preview ? prime->k : -1;
    double z = linked    ? mix(-.067, .327, clamp((now - bite->at) / .333))
               : preview ? mix(-.311, -.076, 1 - clamp(prime->distance / 13.8))
                         : -16;
    if (linked)
        b.dent = 1.5 * peak(z, -.065, .045, .16) + .6 * gate(z, .01, .09, .16, .26);
    b.recoil += .42 * damp(z - .04, 6, 22);
    b.column = active >= 0 ? 2 - active : 0;
    double phase =
        mix(1.59, 3.028, clamp(motion * .52 + .44 * s(b.x, -40, 8) + (active >= 0 ? .18 : 0))) + .047 * sin(now * 2.05);
    double theta = rad(b.a), y = rim + 3.64 + b.dent - 72, offset = active >= 0 ? Slot(active) : contact - b.x;
    Plan p = automatic;
    p.bites.fill(out);
    p.free = p.stop = p.fold = p.close = p.exit = p.spitAt = out;
    p.manual = Aim{z, clamp(b.x + offset * cos(theta) - y * sin(theta), contact - reach - 2, contact + reach + 2),
                   72 + b.y + offset * sin(theta) + y * cos(theta)};
    d.cat = CatAt(phase, p, b, longhair);
    auto& c = d.cat.pose;
    double eyebrow = peak(now - revAt, 0, .06, .24);
    c.eyeOpen *= 1 - .73 * eyebrow;
    c.earTwitch = clamp(c.earTwitch - .38 * eyebrow, -1, 1);
    c.swing += .062 * sin(now * 2.97);
    c.tailWave += .07 * motion;
    if (settle > .001) {
        auto& q = entry->cat.pose;
        for (auto field :
             {&Pose::alert, &Pose::eyeOpen, &Pose::brace, &Pose::swing, &Pose::tailMotion, &Pose::tailWave, &Pose::hunt,
              &Pose::earTwitch, &Pose::squint, &Pose::tailBrace, &Pose::pawTuckLeft, &Pose::pawTuckRight})
            c.*field = mix(c.*field, q.*field, settle);
        c.cursor = {mix(c.cursor.x, q.cursor.x, settle), mix(c.cursor.y, q.cursor.y, settle)};
        if (z < -1)
            for (auto field : {&Cat::dx, &Cat::dy, &Cat::angle})
                d.cat.*field = mix(d.cat.*field, entry->cat.*field, settle);
    }
    for (int k = n - 1; k >= 0; --k) {
        Bit bit{};
        bit.i = 2 - k;
        bit.x = Slot(k);
        bit.y = rim + 3.64;
        bit.eye = 1;
        bit.q = out;
        bit.hit = !incoming && marks[k] ? marks[k]->t : out * 10;
        d.bits.push_back(bit);
    }
    for (int k = 0; k < n; ++k) {
        auto& m = marks[k];
        if (!incoming && m && m->manual && now - m->t < .88)
            d.bumps.push_back({m->t, m->x + .18, rim + 3.97, k});
    }
    return d;
}
} // namespace cardboard
