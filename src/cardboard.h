#pragma once

#include <array>
#include <optional>
#include <vector>

namespace cardboard {
struct Point {
    double x, y;
};
struct Head {
    Point center;
    double angle, yaw, pitch;
    Point Face(double x, double y) const;
};
struct Pose {
    Point cursor;
    double alert, eyeOpen, squint, chatter, hunt, brace, tailBrace, tailMotion, swing, tailWave, tailWavePhase,
        tailTwitch, earTwitch, pawTuckLeft, pawTuckRight;
};
struct Cat {
    Pose pose;
    Head head;
    double dx, dy, angle;
    std::array<Point, 6> fangs;
    double lock;
};
struct Box {
    double x, y, a, flap, recoil, dent, pressure;
    int column;
    double wing, extra = 0, leftWing = 1;
};
struct Bit {
    int i;
    double x, y, tilt, f, rise, bounce, tip, eye, right, gape, baby, babyFold, babyBlink;
    std::optional<double> hit;
    double q;
    bool lag;
};
struct Bump {
    double at, x, y;
    int k;
};
struct Cues {
    double free = 10000, stop = 10000, fold = 10000, close = 10000, spitAt = 10000;
    std::array<double, 3> bites{};
};
struct Scene {
    double alpha = 1;
    Cues plan;
    Point chipOrigin{};
    double t;
    Box box;
    Cat cat;
    std::vector<Bit> bits;
    std::vector<Bump> bumps;
    bool six = false, noChip = false;
};
double Home(int n);
double Needed(int n);
int Cells(double room);
double Ease(double t, double a, double b);

enum class Mode { Auto, Manual, Swap, Reward, DoneAuto, Done, Leaving, Gone };
struct Event {
    const char* type;
    double t;
    int k;
};

class Visit {
  public:
    explicit Visit(int maximum = 6) : limit(maximum) {}
    bool Take(double t, bool longhair = false, const Scene* visible = nullptr);
    void Finish(double t, bool cancel);
    void Advance(double t);
    void Move(double target, double t);
    Scene Frame(bool longhair = false) const;
    bool Available() const;
    bool Held() const { return held; }
    int Count() const;
    const int limit;
    int capacity = 3;
    double now = 0, x = Home(3);
    Mode mode = Mode::Auto;
    std::vector<Event> events{{"auto", 0, -1}};

  private:
    struct Bite {
        int k;
        double at, dir;
        bool linked, hit;
    };
    struct Mark {
        double t, x;
        bool manual;
    };
    struct Preview {
        int k;
        double distance;
    };
    void Emit(const char* type, int k = -1) { events.push_back({type, now, k}); }
    std::optional<Bite> bite;
    std::optional<Preview> prime;
    std::array<std::optional<Mark>, 6> marks{};
    std::optional<Scene> entry;
    bool held = false;
    double entryTime = 0, start = 0, lastMotion = 0, lastInput = 0, minX = Home(3);
    double revAt = -10000, lastStart = -10000;
    std::optional<double> completed;
};
} // namespace cardboard
