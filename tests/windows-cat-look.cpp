#include "../src/animation.h"
#include "../src/cardboard_renderer.h"
#include "../src/skin_library.h"

#include <winrt/base.h>
#include <algorithm>
#include <cmath>
#include <iostream>

namespace {

int failures = 0;
void Check(bool ok, const char* label) {
    std::cout << (ok ? "PASS " : "FAIL ") << label << '\n';
    if (!ok) ++failures;
}

struct Driver {
    cat::Animation animation;
    int frame = 0;
    bool holdsStill = false;

    explicit Driver(unsigned seed) : animation(seed) {}

    cat::Pose Step(LONG x = 56, bool over = false) {
        using Clock = cat::Animation::Clock;
        const auto now = Clock::time_point{} + std::chrono::duration_cast<Clock::duration>(
            std::chrono::duration<double>(frame / 60.0));
        animation.Observe(now, {x, 53}, std::nullopt, 1, over);
        return animation.Sample(now, {float(x), 53}, 1, frame++ == 0, {}, cat::HuntTail::Sharp, holdsStill);
    }

    void Still(int frames) {
        while (frames-- > 0) Step();
    }

    void Rise() {
        while (!animation.DeepAsleep() && frame < 60 * 60) Step();
        Check(animation.DeepAsleep(), "entered deep sleep");
        while (animation.DeepAsleep() && frame < 240 * 60) Step();
        Check(!animation.DeepAsleep() && animation.AsleepFromInput(), "surfaced into light sleep");
    }
};

void CheckTurn() {
    cat::Animation animation(5);
    const auto now = cat::Animation::Clock::time_point{};
    const auto first = animation.Sample(now, {10, 20}, 1, true);
    const auto second = animation.Sample(now + std::chrono::milliseconds(16), {110, 60}, 1, false);
    const float follow = 1 - std::exp(-19.0f * 0.016f);
    Check(first.cursor.X == 10 && first.cursor.Y == 20 &&
          std::abs(second.cursor.X - (10 + 100 * follow)) < 0.001f &&
          std::abs(second.cursor.Y - (20 + 40 * follow)) < 0.001f, "gaze eases toward cursor");
    const auto clamped = animation.Sample(now + std::chrono::seconds(5), {10, 20}, 1, false);
    const float step = 1 - std::exp(-19.0f * 0.08f);
    Check(std::abs(clamped.cursor.X - (second.cursor.X + (10 - second.cursor.X) * step)) < 0.001f,
          "frame gap is capped at 0.08 seconds");
}

void CheckSleepTail() {
    Driver d(19);
    d.Still(359);
    auto last = cat::TailSpine(d.Step(), true, false).back();
    float jump = 0;
    cat::Pose pose{};
    for (int i = 0; i <= 13 * 60; ++i) {
        pose = d.Step();
        const auto tip = cat::TailSpine(pose, true, false).back();
        jump = std::max(jump, std::hypot(tip.X - last.X, tip.Y - last.Y));
        last = tip;
        if (i == 4 * 60) Check(pose.tailMotion == 1, "tail keeps swinging at the start of light sleep");
    }
    Check(jump < 2 && pose.tailMotion == .5f, "longhair tail eases into a half swing without a jump");
}

void CheckSleepCurl() {
    // Locate the first curl independently of the library's random distribution.
    Driver reference(19);
    int onset = 0;
    while (reference.frame < 22 * 60) {
        auto pose = reference.Step(56 + reference.frame % 2);
        if (pose.curl > .5f) { onset = reference.frame - 1; break; }
    }
    Check(onset > 360, "awake cat starts a curl");
    if (onset <= 360) return;
    Driver awake(19), sleeping(19);
    bool continuous = true, slept = false;
    for (int i = 0; i < onset + 3 * 60; ++i) {
        auto control = awake.Step(56 + i % 2);
        auto pose = sleeping.Step(56 + std::min(i, onset - 360) % 2);
        if (!sleeping.animation.AsleepFromInput()) continue;
        slept |= pose.eyeOpen == 0 && pose.curl > .5f;
        for (float side : {-1.f, 1.f}) {
            control.tailDirection = pose.tailDirection = side;
            const auto delta = cat::TailSpine(pose, false, false).back() -
                               cat::TailSpine(control, false, false).back();
            continuous &= std::hypot(delta.X, delta.Y) < .001f;
        }
    }
    Check(slept && continuous, "short tails finish a curl unchanged while the eyes close, on either side");
    for (int i = 0; i < 22 * 60; ++i)
        continuous &= sleeping.Step(56 + (onset - 360) % 2).curl == 0;
    Check(continuous, "no new curls during light sleep");
}

void CheckWakeBlink() {
    bool once = false, never = false, more = false;
    for (unsigned seed = 1; seed <= 40; ++seed) {
        Driver d(seed);
        d.Still(12 * 60);
        bool open = false;
        int count = 0;
        for (int i = 0; i < 120; ++i) {
            const float eye = d.Step(i < 30 ? 56 + 3 * (i % 2) : 56).eyeOpen;
            if (eye > 0.9f) open = true;
            if (open && eye < 0.5f) {
                open = false;
                ++count;
            }
        }
        never |= count == 0;
        once |= count == 1;
        more |= count > 1;
    }
    Check(once && never && !more, "waking, the cat blinks once or not at all");
}

void CheckWake(unsigned seed, bool deep, bool holdsStill = false) {
    Driver d(seed);
    if (deep) d.Rise();
    else d.Still(28 * 60);
    d.holdsStill = holdsStill;
    float peak = 0;
    bool delayed = true, still = true;
    cat::Pose pose{};
    for (int i = 0; i < 332; ++i) {
        pose = d.Step(i < 30 ? 56 + 3 * (i % 2) : 56);
        peak = std::max(peak, pose.yawn);
        if (i < 60 && pose.yawn != 0) delayed = false;
        if (pose.headNudge.y != 0 || pose.headNudge.angle != 0) still = false;
    }
    Check(!d.animation.AsleepFromInput() && delayed, "awake before yawning");
    if (holdsStill) Check(peak == 0 && still, "snow or reduced motion suppresses wake gestures");
    else if (deep) Check(peak > 0.99f, "deep sleep always leads to a yawn");
    else Check(peak == 0, "light sleep alone never leads to a yawn");
    if (seed == 19) Check(pose.eyeOpen > 0.9f, "eyes reopen after waking");
    Check(pose.yawn == 0 && pose.stretch == 0 && pose.headNudge.y == 0 && pose.headNudge.angle == 0 && pose.alert == 1,
          "wake gesture finishes");
    if (holdsStill && deep) {
        d.holdsStill = false;
        float stretch = 0;
        bool interrupted = false;
        for (int i = 0; i < 265; ++i) {
            pose = d.Step(56);
            stretch = std::max(stretch, pose.stretch);
            if (pose.yawn > 0 && d.animation.AsleepFromInput()) interrupted = true;
        }
        Check(!interrupted, "finish deferred yawn before a nap");
        Check(stretch > .98f && pose.stretch == 0 && pose.yawn == 0, "deferred yawn lifts and relaxes chest");
    }
}

void CheckGuestNap(unsigned seed) {
    Driver d(seed);
    d.Rise();
    d.animation.AttendGuest({-30, 60}, cat::Animation::GuestHuntLevel::LevelTwo);
    d.Still(60);
    d.animation.DozeForGuest(false);
    d.Still(120);
    d.animation.ReleaseGuest();
    d.Still(60);
    float peak = 0;
    for (int i = 0; i < 332; ++i) peak = std::max(peak, d.Step(i < 30 ? 56 + 3 * (i % 2) : 56).yawn);
    Check(!d.animation.AsleepFromInput() && peak == 0, "a nap taken after a guest starts afresh, with no yawn");
}

void CheckStroke() {
    // Start the three-second stroke during deep sleep so petting takes effect at peak yawn.
    Driver reference(19);
    reference.Rise();
    Driver d(19);
    d.Still(reference.frame - 12);
    float previous = 0, largestDrop = 0;
    bool heart = false;
    for (int i = 0; i < 300; ++i) {
        const auto pose = d.Step(56 + 3 * (i % 2), true);
        if (i == 179) Check(pose.yawn > 0.9f, "mouth is open before petting");
        if (i == 192) Check(pose.yawn == 0 && pose.purr > 0 && pose.nuzzle > 0, "petting ends yawn early");
        largestDrop = std::max(largestDrop, previous - pose.yawn);
        previous = pose.yawn;
        if (pose.petSymbolCount && !pose.petIsNote) heart = true;
    }
    Check(largestDrop < 0.15f, "mouth closes smoothly");
    Check(heart, "first pet symbol is a heart");
    d.Still(120);
    const auto released = d.Step();
    Check(released.purr == 0 && released.nuzzle == 0, "relaxes after petting");
}

void CheckBlend() {
    cardboard::Scene scene{};
    scene.cat.dy = 4;
    scene.cat.angle = 1;
    cat::Pose pose{};
    pose.headNudge = {2, -2, 5};
    pose.yawn = pose.purr = pose.nuzzle = 1;
    cardboard::Blend(pose, scene, 0.5);
    Check(pose.headNudge.x == 1 && pose.headNudge.y == 1 && pose.headNudge.angle == 3,
          "box entry blends the existing head offset");
    Check(pose.yawn == 0.5f && pose.purr == 0.5f && pose.nuzzle == 0.5f, "box entry blends the gesture");
}

void CheckEars(const cat::SkinSpec& skin) {
    cat::Pose rest{};
    rest.cursor = {56, 53};
    rest.alert = 1;
    auto spread = rest;
    spread.yawn = 1;
    bool gained = false, lost = false;
    for (int y = 6; y < 25; ++y) {
        for (int x = 16; x < 52; ++x) {
            Gdiplus::PointF point{float(x), float(y)};
            const bool before = cat::HitsPettingArea(point, rest, skin, 24);
            const bool after = cat::HitsPettingArea(point, spread, skin, 24);
            gained |= !before && after;
            lost |= before && !after;
        }
    }
    Check(gained && lost, "ear hit area follows the yawn");

    spread.squint = 0.75f;
    spread.headNudge = {0, -2.2f, 5};
    spread.cursor = {56, -37};
    std::vector<BYTE> pixels(cat::width * cat::height * 4);
    {
        Gdiplus::Bitmap bitmap(cat::width, cat::height, cat::width * 4, PixelFormat32bppPARGB, pixels.data());
        Gdiplus::Graphics g(&bitmap);
        cat::Draw(g, spread, skin, 24);
    }
    bool tongue = false;
    for (size_t i = 0; i < pixels.size(); i += 4)
        if (pixels[i] == 146 && pixels[i + 1] == 138 && pixels[i + 2] == 240) tongue = true;
    Check(tongue, "open yawn renders the tongue");
}

void CheckDrawing() {
    const SkinLibrary library(std::filesystem::path{});
    for (auto id : {"black", "classic-tuxedo", "li-hua", "maine-coon", "orange-tabby",
                    "ragdoll", "ragdoll-mix", "siberian", "tuxedo"}) {
        auto skin = library.Find(id);
        Check(skin && skin->mouth.GetValue() == Gdiplus::Color(255, 112, 42, 54).GetValue(), id);
        if (skin) CheckEars(*skin);
    }
    auto skin = library.Find("ragdoll");
    Check(skin && skin->marks.size() == 12, "updated ragdoll markings");
    if (!skin) return;
    cat::Pose pose{};
    pose.dreamCount = 1;
    pose.dreamAge = cat::dreamLifetime / 2;
    std::vector<BYTE> pixels(cat::width * cat::height * 4);
    {
        Gdiplus::Bitmap bitmap(cat::width, cat::height, cat::width * 4, PixelFormat32bppPARGB, pixels.data());
        Gdiplus::Graphics g(&bitmap);
        cat::DrawDreamOverlay(g, pose, *skin);
    }
    for (int y : {21, 25, 28})
        Check(pixels[(y * cat::width + 107) * 4 + 3] > 100, "dream strokes at half life");
}

} // namespace

int main() {
    CheckTurn();
    CheckSleepTail();
    CheckSleepCurl();
    CheckWakeBlink();
    for (unsigned seed = 1; seed <= 8; ++seed) {
        CheckWake(seed, true);
        CheckWake(seed, false);
        CheckGuestNap(seed);
    }
    CheckWake(19, true);
    CheckWake(19, true, true);
    CheckStroke();
    CheckBlend();
    winrt::init_apartment(winrt::apartment_type::single_threaded);
    Gdiplus::GdiplusStartupInput startup;
    ULONG_PTR handle = 0;
    if (Gdiplus::GdiplusStartup(&handle, &startup, nullptr) != Gdiplus::Ok) return 2;
    CheckDrawing();
    Gdiplus::GdiplusShutdown(handle);
    winrt::uninit_apartment();
    return failures != 0;
}
