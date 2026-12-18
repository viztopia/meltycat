#include "../src/cardboard.h"
#include <cassert>
#include <cmath>
#include <iostream>
#include <string>
using namespace cardboard;

void Dump(const Scene& d) {
    auto& b = d.box;
    auto& c = d.cat.pose;
    auto row = [](std::initializer_list<double> values) {
        for (double v : values)
            std::cout << v << ' ';
    };
    row({d.t,
         b.x,
         b.y,
         b.a,
         b.flap,
         b.recoil,
         b.dent,
         b.pressure,
         double(b.column),
         b.wing,
         b.extra,
         b.leftWing,
         c.cursor.x,
         c.cursor.y,
         c.alert,
         c.eyeOpen,
         c.squint,
         c.chatter,
         c.hunt,
         c.brace,
         c.tailBrace,
         c.tailMotion,
         c.swing,
         c.tailWave,
         c.tailWavePhase,
         c.tailTwitch,
         c.earTwitch,
         c.pawTuckLeft,
         c.pawTuckRight,
         d.cat.dx,
         d.cat.dy,
         d.cat.angle});
    for (auto p : d.cat.fangs)
        row({p.x, p.y});
    row({d.cat.lock});
    for (auto k : d.bits)
        row({double(k.i), k.x, k.y, k.tilt, k.f, k.rise, k.bounce, k.tip, k.eye, k.right, k.gape, k.baby, k.babyFold,
             k.babyBlink, k.hit.value_or(0)});
    for (auto q : d.bumps)
        row({q.at, q.x, q.y, double(q.k)});
    std::cout << d.six << '\n';
}
void CheckExits() {
    assert(Needed(3) == 115 && Needed(4) == 127.125 && Needed(5) == 154.125 && Needed(6) == 181.125);
    assert(Cells(181.124) == 5 && Cells(181.125) == 6);
    Visit idle;
    assert(idle.Take(2));
    idle.Move(idle.x + 2, 2.5);
    idle.Finish(2.6, false);
    idle.Advance(8.49);
    assert(idle.mode == Mode::Manual);
    idle.Advance(8.5);
    assert(idle.mode == Mode::Leaving && std::string(idle.events.back().type) == "leave");
    idle.Advance(8.85);
    auto fading = idle.Frame();
    assert(std::abs(fading.alpha - .5) < 1e-6 && fading.box.flap == 0 && fading.box.x < idle.x);
    idle.Advance(10.5);
    assert(idle.mode == Mode::Gone && idle.Frame().alpha == 0 && idle.Frame().box.x == -218);
    assert(std::string(idle.events.back().type) == "end-leave");

    Visit held;
    assert(held.Take(2));
    held.Advance(9);
    assert(held.Held() && held.mode == Mode::Manual);
    held.Advance(21.99);
    assert(held.Held());
    held.Advance(22);
    assert(!held.Held() && held.mode == Mode::Leaving);

    Visit automatic;
    assert(automatic.Frame().alpha == 1);
    automatic.Advance(11.2);
    assert(automatic.Frame().alpha < .05);
}

int main() {
    CheckExits();
    assert(!Cells(114) && Cells(115) == 3 && Cells(Needed(5)) == 5 && Cells(1000) == 6);
    std::cout.precision(12);
    int limit;
    while (std::cin >> limit) {
        Visit v(limit);
        double next = 0, t = 0;
        std::string op;
        while (std::cin >> op && op != "end") {
            double arg;
            std::cin >> arg;
            if (op == "take") {
                std::cout << "take " << v.Take(t) << '\n';
                continue;
            }
            if (op == "drop") {
                v.Finish(t, arg != 0);
                continue;
            }
            double until = arg;
            std::string stop = "-";
            if (op == "move") {
                std::cin >> until >> stop;
            }
            if (op != "at")
                until += t;
            auto seen = v.events.size();
            while (t < until - 1e-9) {
                t = round((t + 1. / 60) * 1e4) / 1e4;
                if (op == "move")
                    v.Move(v.x + arg / 60, t);
                else
                    v.Advance(t);
                if (t + 1e-9 >= next) {
                    auto d = v.Frame();
                    if (d.six)
                        assert(d.bits.size() == size_t(limit) && d.box.extra == 27 * (limit - 3));
                    Dump(d);
                    next += .1;
                }
                if (v.events.size() > seen && v.events.back().type == stop)
                    break;
            }
        }
        for (auto e : v.events)
            std::cout << "event " << e.type << " " << e.t << " " << e.k << '\n';
        const char* modes[] = {"auto", "manual", "swap", "reward", "done-auto", "done", "leaving", "gone"};
        std::cout << "end " << modes[int(v.mode)] << " " << v.capacity << " " << v.Count() << '\n';
    }
}
