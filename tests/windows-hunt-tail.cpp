#include "../src/animation.h"
#include "../src/skin_library.h"

#include <winrt/base.h>

#include <algorithm>
#include <cmath>
#include <iostream>

namespace {

using namespace std::chrono_literals;
using cat::Ears;
using cat::HuntTail;

void Check(bool condition, std::string_view label, int& failures) {
    std::cout << (condition ? "PASS " : "FAIL ") << label << '\n';
    failures += !condition;
}

void CheckParsing(int& failures) {
    const auto parse = [](std::string_view fields) {
        constexpr auto start = R"({"formatVersion":1,"name":"Hunt tail test","palette":{"coat":"#19191D","iris":"#CFF54F"})";
        std::wstring error;
        return cat::ParseSkin(std::string(start).append(fields).append("}"), error);
    };
    const struct {
        std::string_view field;
        HuntTail expected;
        const char* label;
    } cases[]{
        {"", HuntTail::Sharp, "absent huntTail reads as sharp"},
        {R"(,"huntTail":"sharp")", HuntTail::Sharp, "sharp huntTail reads as sharp"},
        {R"(,"huntTail":"gentle")", HuntTail::Gentle, "gentle huntTail reads as gentle"},
        {R"(,"huntTail":"wiggly")", HuntTail::Sharp, "unknown huntTail reads as sharp"},
        {R"(,"huntTail":3)", HuntTail::Sharp, "non-string huntTail reads as sharp"},
    };
    for (const auto& [field, expected, label] : cases) {
        const auto skin = parse(std::string(R"(,"body":"shorthair")").append(field));
        Check(skin && skin->huntTail == expected, label, failures);
    }
    const auto shortFold = parse(R"(,"body":"shorthair","ears":"folded")");
    const auto longFold = parse(R"(,"body":"longhair","ears":"folded")");
    Check(shortFold && shortFold->ears == Ears::Folded, "shorthair keeps its folded ears", failures);
    Check(longFold && longFold->ears == Ears::Plain, "longhair with folded ears reads as plain", failures);
}

float FastestTip(HuntTail huntTail, bool longhair, bool guest = false) {
    cat::Animation animation{11};
    constexpr int jiggleFrames = 30;
    constexpr int shakeFrames = 600;
    constexpr int measuredFrames = 120;
    constexpr auto frameInterval = 1s / 60.0;
    Gdiplus::PointF previous{};
    float fastest = 0;

    for (int i = 0; i < jiggleFrames + shakeFrames; ++i) {
        const auto now = cat::Animation::Clock::time_point{} + 120s +
                         std::chrono::duration_cast<cat::Animation::Clock::duration>(i * frameInterval);
        const bool jiggle = i < jiggleFrames;
        LONG x = 56;
        if (jiggle && i % 2) x += 3;
        if (!jiggle && !guest) x += i % 2 ? 25 : -25;
        animation.Observe(now, {x, 53}, static_cast<DWORD>(jiggle || !guest ? i + 1 : jiggleFrames),
                          1.0f, false);
        if (guest && !jiggle) animation.AttendGuest({31, 53}, cat::Animation::GuestHuntLevel::LevelTwo);
        const auto pose = animation.Sample(now, {static_cast<float>(x), 53}, 1.0f, i == 0, {}, huntTail);
        constexpr int firstMeasuredFrame = jiggleFrames + shakeFrames - measuredFrames;
        if (i < firstMeasuredFrame) continue;
        const auto tip = cat::TailSpine(pose, longhair, huntTail == HuntTail::Gentle).back();
        if (i > firstMeasuredFrame) fastest = std::max(fastest, std::hypot(tip.X - previous.X, tip.Y - previous.Y));
        previous = tip;
    }
    return fastest;
}

auto RenderTrayIcon(const cat::SkinSpec& skin) {
    constexpr int size = 32;
    std::array<BYTE, size * size * 4> pixels{};
    {
        Gdiplus::Bitmap image(size, size, size * 4, PixelFormat32bppPARGB, pixels.data());
        Gdiplus::Graphics graphics(&image);
        cat::DrawTrayIcon(graphics, skin);
    }
    return pixels;
}

int RunTests() {
    int failures = 0;
    CheckParsing(failures);

    const auto sharp = FastestTip(HuntTail::Sharp, false);
    const auto gentle = FastestTip(HuntTail::Gentle, false);
    const auto longSharp = FastestTip(HuntTail::Sharp, true);
    const auto longGentle = FastestTip(HuntTail::Gentle, true);
    const auto guestSharp = FastestTip(HuntTail::Sharp, false, true);
    const auto guestGentle = FastestTip(HuntTail::Gentle, false, true);
    std::cout << "Peak tip travel per frame: shorthair " << sharp << " / " << gentle
              << ", longhair " << longSharp << " / " << longGentle
              << ", guest " << guestSharp << " / " << guestGentle << " (sharp / gentle)\n";
    Check(sharp > 2.4f && sharp > 1.5f * gentle, "sharp shorthair tip flicks fast", failures);
    Check(gentle > 0 && gentle < 2, "gentle shorthair tip flicks slowly", failures);
    Check(longGentle > 0 && longGentle < longSharp, "gentle longhair tip also flicks slowly", failures);
    Check(guestGentle > 0 && guestSharp > 1.5f * guestGentle, "guest hunt uses the chosen tail motion", failures);

    const SkinLibrary library(std::filesystem::path{});
    Check(!library.Find("scottish-fold"), "the old built-in Fold ID is unknown", failures);
    std::wstring error;
    const auto bytes = ReadSkinFile(L"tests/skins/scottish-fold.meltycat", error);
    const auto fold = bytes ? cat::ParseSkin(*bytes, error) : std::nullopt;
    Check(fold && !fold->longhair && fold->ears == Ears::Folded && fold->huntTail == HuntTail::Gentle,
          "the shared Fold skin loads with folded ears and a gentle hunting tail", failures);
    if (fold) {
        auto upright = *fold;
        upright.ears = Ears::Plain;
        Check(RenderTrayIcon(*fold) != RenderTrayIcon(upright), "the tray icon renders the folded ears", failures);
    }
    return failures != 0;
}

} // namespace

int main() {
    winrt::init_apartment(winrt::apartment_type::single_threaded);
    Gdiplus::GdiplusStartupInput startup;
    ULONG_PTR token = 0;
    if (Gdiplus::GdiplusStartup(&token, &startup, nullptr) != Gdiplus::Ok) return 2;
    const int result = RunTests();
    Gdiplus::GdiplusShutdown(token);
    winrt::uninit_apartment();
    return result;
}
