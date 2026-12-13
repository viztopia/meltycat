#include "../src/cat.h"

#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Data.Json.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <iterator>

namespace {

using cat::Pose;
using cat::SkinSpec;
using winrt::Windows::Data::Json::JsonArray;
using winrt::Windows::Data::Json::JsonObject;

void Check(bool condition, std::string_view label, int& failures) {
    if (!condition) std::cout << "FAIL " << label << '\n';
    failures += !condition;
}

std::vector<BYTE> Render(const Pose& pose, const SkinSpec& skin, int extraTop = 0) {
    const int rows = cat::height + cat::topPadding + extraTop;
    constexpr int stride = cat::width * 4;
    std::vector<BYTE> pixels(rows * stride);
    Gdiplus::Bitmap bitmap(cat::width, rows, stride, PixelFormat32bppPARGB, pixels.data());
    Gdiplus::Graphics graphics(&bitmap);
    graphics.TranslateTransform(0, float(cat::topPadding + extraTop));
    cat::Draw(graphics, pose, skin, float(cat::topPadding));
    return pixels;
}

std::size_t CountChangedPixels(const std::vector<BYTE>& a, const std::vector<BYTE>& b) {
    std::size_t count = 0;
    for (std::size_t i = 0; i < a.size(); i += 4) {
        if (!std::equal(a.begin() + i, a.begin() + i + 4, b.begin() + i)) ++count;
    }
    return count;
}

auto RenderTrayIcon(const SkinSpec& skin) {
    constexpr int size = 32;
    constexpr int stride = size * 4;
    std::array<BYTE, size * stride> pixels{};
    Gdiplus::Bitmap bitmap(size, size, stride, PixelFormat32bppPARGB, pixels.data());
    {
        Gdiplus::Graphics graphics(&bitmap);
        cat::DrawTrayIcon(graphics, skin);
    }
    return pixels;
}

// Change just one dependency at a time, then repeat with only the tail moving.
// A separate premultiplied layer rounds at its own transparent edges.
void CheckCache(cat::RasterCache& cache, const SkinSpec& spec, int& failures) {
    const auto skin = std::make_shared<const SkinSpec>(spec);
    Pose pose{{56, 53}, 0, 0, 1, 1, 1, 1, 0, 0};
    const auto check = [&](float scale, int top) {
        const int w = std::lround(cat::width * scale), h = std::lround(cat::height * scale) + top;
        std::vector<BYTE> expected(w * h * 4), actual(expected.size(), 255);
        {
            Gdiplus::Bitmap bitmap(w, h, w * 4, PixelFormat32bppPARGB, expected.data());
            Gdiplus::Graphics g(&bitmap);
            g.TranslateTransform(0, float(top));
            g.ScaleTransform(scale, scale);
            cat::Draw(g, pose, *skin, top / scale);
        }
        cache.Render(actual.data(), pose, skin, w, h, top, scale);
        Check(std::equal(expected.begin(), expected.end(), actual.begin(), [](BYTE a, BYTE b) {
            return std::abs(int(a) - int(b)) <= 3;
        }), "cached frame matches direct rendering", failures);
    };
    const auto repeat = [&] {
        check(1, 24);
        pose.swing = .4f - pose.swing;
        check(1, 24);
        pose.tailDirection *= -1;
        check(1, 24);
    };
    repeat();
    pose.eyeOpen = .6f;
    check(1, 24);
    pose.eyeOpen = .04f;
    repeat();
    pose.eyeOpen = 1;
    pose.cursor = {-150, 120};
    repeat();
    pose.hunt = 1;
    repeat();
    pose.brace = 1;
    repeat();
    pose.pawTuckLeft = .6f;
    repeat();
    pose.pawTuckRight = 1;
    repeat();
    pose.chatter = .8f;
    pose.chatterAge = .12f;
    pose.chatterCode = "-.";
    repeat();
    pose.chatter = 0;
    pose.chatterCode = {};
    pose.earTwitch = 1;
    repeat();
    pose.petSymbolCount = 2;
    pose.petSymbolAge = .5f;
    repeat();
    pose.grooveNod = .5f;
    pose.grooveTilt = -.4f;
    repeat();
    for (int top : {0, 9, 9, 17, 17}) check(1.2f, top);
    // Odd surface dimensions exercise the last one to three scalar pixels.
    check(1.04f, 7);
    check(1.04f, 7);
    check(1, 24);
    check(1, 24);
}

std::string ReadFixture(const char* filename) {
    const auto path = std::filesystem::path("tests/skins") / filename;
    std::ifstream file(path, std::ios::binary);
    return {std::istreambuf_iterator<char>{file}, std::istreambuf_iterator<char>{}};
}

void CheckFixture(const char* filename, int& failures) {
    const auto bytes = ReadFixture(filename);
    std::wstring error;
    const auto skin = cat::ParseSkin(bytes, error);
    if (!skin) {
        Check(false, filename, failures);
        std::wcerr << error << L'\n';
        return;
    }
    const auto items = JsonObject::Parse(winrt::to_hstring(bytes)).GetNamedArray(L"accessories");
    Check(!skin->accessories.empty() && skin->accessories.size() == items.Size(), "accessory count", failures);
    for (unsigned int i = 0; i < items.Size() && i < skin->accessories.size(); ++i) {
        const auto raw = items.GetObjectAt(i);
        const auto& accessory = skin->accessories[i];
        const auto part = raw.GetNamedString(L"part");
        Check(accessory.front == (raw.GetNamedString(L"layer", L"front") != L"back"), "layer", failures);
        if (part == L"tail") {
            Check(accessory.mark.part == cat::Part::Tail &&
                  accessory.at == std::clamp(raw.GetNamedNumber(L"at", 20), 0.0, 24.0), "tail segment", failures);
        }
        if (part == L"head") {
            Check(accessory.mark.part == cat::Part::Head && accessory.mark.onHead == !raw.HasKey(L"depth"),
                  "head surface", failures);
        }
        Check(accessory.mark.dome.has_value() == raw.HasKey(L"dome"), "dome presence", failures);
        if (accessory.mark.dome && raw.HasKey(L"dome")) {
            const auto dome = raw.GetNamedObject(L"dome");
            std::optional<float> expectedBase;
            if (dome.HasKey(L"base")) expectedBase = static_cast<float>(dome.GetNamedNumber(L"base"));
            Check(accessory.mark.dome->base == expectedBase, "dome base", failures);
        }
    }
    cat::RasterCache cache;
    CheckCache(cache, *skin, failures);
    auto bare = *skin;
    bare.accessories.clear();
    CheckCache(cache, bare, failures);
    Check(RenderTrayIcon(*skin) == RenderTrayIcon(bare), "tray icon draws the bare head", failures);
    const Pose awake{{56, 53}, 0, 0, 1, 1, 1, 1, 0, 0};
    auto left = awake;
    left.cursor = {-100, 53};
    auto right = awake;
    right.cursor = {220, 53};
    auto down = awake;
    down.cursor = {56, 220};
    auto hunt = awake;
    hunt.hunt = 1;
    hunt.brace = 1;
    hunt.cursor = {120, -40};
    for (const auto& pose : {awake, left, right, down, hunt}) {
        Check(Render(pose, *skin) != Render(pose, bare), "accessories change the rendered pixels", failures);
    }
    if (std::string_view(filename) == "christmas-orange.meltycat") {
        constexpr int extraTop = 32;
        const auto dressed = Render(hunt, *skin, extraTop);
        const auto undressed = Render(hunt, bare, extraTop);
        const auto end = dressed.begin() + extraTop * cat::width * 4;
        Check(std::equal(dressed.begin(), end, undressed.begin()), "Santa hat fits the hunting window", failures);
    }
    std::cout << "Checked " << filename << '\n';
}

void CheckValidation(int& failures) {
    const auto parse = [](std::string_view fields, std::wstring& error) {
        constexpr std::string_view start =
            R"({"formatVersion":1,"name":"Accessory test","body":"shorthair","palette":{"coat":"#202020","iris":"#00FF00"},"outfit":{},"accessories":[{"outfit":true,"color":"#FF0000","path":"M 0 0 L 4 0 L 4 4 Z",)";
        return cat::ParseSkin(std::string(start).append(fields).append("}]}"), error);
    };
    const struct {
        std::string_view fields;
        std::wstring_view error;
    } invalid[]{
        {R"("part":"ear","space":"ear")", L"accessories[0].part: accessories go on head, body or tail"},
        {R"("part":"head","space":"head","layer":"middle")", L"accessories[0].layer: expected front or back"},
        {R"("part":"body","space":"body","dome":{})", L"accessories[0].dome: only for head accessories in head space"},
        {R"("part":"head","space":"head","dome":{"center":[0,0],"radius":[0,4],"height":2})",
         L"accessories[0].dome: expected"}
    };
    std::wstring error;
    for (const auto& item : invalid) {
        Check(!parse(item.fields, error) && error.compare(0, item.error.size(), item.error) == 0,
              item.fields, failures);
    }
    const auto tail = parse(R"("part":"tail","space":"tail")", error);
    Check(tail && tail->accessories.size() == 1 && tail->accessories.front().at == 20,
          "shorthair tail accessory defaults to segment 20", failures);
    const auto head = parse(R"("part":"head","space":"head","depth":0,"dome":{"center":[-900,700],"radius":[1,600],"height":-2,"base":60})", error);
    Check(head && !head->accessories.front().mark.onHead, "explicit zero depth stays flat", failures);
    if (head && head->accessories.front().mark.dome) {
        const auto& dome = *head->accessories.front().mark.dome;
        Check(dome.center.X == -500 && dome.center.Y == 500 && dome.radius.X == 1 && dome.radius.Y == 500 &&
              dome.height == 0 && dome.base == 30, "dome dimensions and depth are clamped", failures);
    } else {
        Check(false, "dome dimensions parse", failures);
    }
}

void CheckEyeLayers(int& failures) {
    const auto parse = [](const std::string& layers) {
        std::wstring error;
        return cat::ParseSkin(R"({"formatVersion":1,"name":"Eyes","body":"shorthair",)"
                              R"("palette":{"coat":"#FFFFFF","iris":"#000000"},"eyeLayers":[)" + layers + "]}", error);
    };
    const std::string open = R"({"path":"M -6 -6 L 6 -6 L 6 6 L -6 6 Z","color":"#FF0000","fadeTo":"#0000FF",)"
                             R"("stroke":"#00FF00","strokeWidth":2,"followPupil":true})";
    const std::string shut = R"({"path":"M -6 -2 L 6 -2 L 6 2 L -6 2 Z","color":"#00FF00","closed":true})";
    const auto both = parse(open + "," + shut), onlyOpen = parse(open), onlyShut = parse(shut), bare = parse("");
    Check(both && onlyOpen && onlyShut && bare, "custom eyes parse", failures);
    if (!both || !onlyOpen || !onlyShut || !bare) return;
    Pose pose{{56, 53}, 0, 0, 1, 1, 1, 1, 0, 0};
    const auto pixels = Render(pose, *both);
    const auto defaultOpen = Render(pose, *bare);
    Check(pixels == Render(pose, *onlyOpen) && Render(pose, *onlyShut) == Render(pose, *bare),
          "open layers replace only the open eyes", failures);
    for (int x : {42, 69}) {
        const auto channel = [&](int y, int c) { return pixels[((cat::topPadding + y) * cat::width + x) * 4 + c]; };
        Check(channel(49, 2) > channel(49, 0) && channel(55, 2) < channel(55, 0) && channel(46, 1) > 128,
              "gradient and outline on both eyes", failures);
    }
    const std::string overlay = R"({"path":"M 3 -7 L 7 -7 L 7 -3 L 3 -3 Z","color":"#FF0000","over":true})";
    const std::string faded = R"({"path":"M 3 -7 L 7 -7 L 7 -3 L 3 -3 Z","color":"#FF0000",)"
                              R"("fadeTo":"#FF00FF","over":true})";
    const std::string replacement = R"({"path":"M 3 -7 L 7 -7 L 7 -3 L 3 -3 Z","color":"#0000FF","over":false})";
    const std::string closedOverlay = R"({"path":"M 3 -5 L 7 -5 L 7 -2 L 3 -2 Z","color":"#FF0000",)"
                                      R"("closed":true,"over":true})";
    const auto over = parse(overlay), gradient = parse(faded), replace = parse(replacement);
    const auto redLast = parse(replacement + "," + overlay), blueLast = parse(overlay + "," + replacement);
    const auto overClosed = parse(closedOverlay);
    Check(over && gradient && replace && redLast && blueLast && overClosed, "overlay eye layers parse", failures);
    if (!over || !gradient || !replace || !redLast || !blueLast || !overClosed) return;
    const auto overPixels = Render(pose, *over), gradientPixels = Render(pose, *gradient);
    const auto replacePixels = Render(pose, *replace);
    const auto redPixels = Render(pose, *redLast), bluePixels = Render(pose, *blueLast);
    const auto pixel = [](int x, int y) { return ((cat::topPadding + y) * cat::width + x) * 4; };
    const auto pupil = pixel(69, 52), overlayCenter = pixel(74, 47);
    Check(overPixels != defaultOpen && overPixels[pupil + 2] == defaultOpen[pupil + 2] &&
          replacePixels[pupil + 2] != defaultOpen[pupil + 2] &&
          CountChangedPixels(overPixels, defaultOpen) < CountChangedPixels(replacePixels, defaultOpen),
          "open overlay preserves the default eye", failures);
    Check(redPixels[pupil + 2] == replacePixels[pupil + 2] && bluePixels[pupil + 2] == replacePixels[pupil + 2] &&
          redPixels[overlayCenter + 2] > redPixels[overlayCenter] && bluePixels[overlayCenter] > bluePixels[overlayCenter + 2],
          "one replacement suppresses the base and mixed layers keep file order", failures);
    bool gradientCoverage = gradientPixels != overPixels;
    for (std::size_t i = 2; i < overPixels.size(); i += 4) {
        if (std::abs(int(gradientPixels[i]) - int(overPixels[i])) > 1) gradientCoverage = false;
    }
    Check(gradientCoverage, "opaque gradient covers the same edge pixels as solid fill", failures);
    Check(Render(pose, *overClosed) == defaultOpen, "closed overlay leaves the open eye alone", failures);
    pose.eyeOpen = 0;
    Check(Render(pose, *both) == Render(pose, *onlyShut) && Render(pose, *onlyOpen) == Render(pose, *bare)
          && Render(pose, *both) != Render(pose, *bare), "closed layer and default lid", failures);
    const auto defaultClosed = Render(pose, *bare), closedPixels = Render(pose, *overClosed);
    const auto lid = pixel(69, 54);
    Check(closedPixels != defaultClosed && closedPixels[lid + 2] == defaultClosed[lid + 2] &&
          defaultClosed[lid + 2] != Render(pose, *onlyShut)[lid + 2] && Render(pose, *over) == defaultClosed,
          "closed overlay preserves the default lid", failures);
    std::string many = open;
    for (int i = 1; i < 32; ++i) many += "," + open;
    Check(parse(many) && !parse(many + "," + open), "eye layer limit", failures);
    Check(!parse("null") && !parse(R"({"path":"M 0 0","color":"#FFFFFF","fadeTo":true})") &&
          !parse(R"({"path":"M 0 0","color":"#FFFFFF","over":"true"})"),
          "invalid eye layer, gradient or overlay flag", failures);
    cat::RasterCache cache;
    CheckCache(cache, *redLast, failures);
}

template <typename Shapes, typename MarkOf>
void CheckSharedShapes(const JsonArray& raw, const Shapes& shapes, MarkOf markOf,
                       const std::string& label, int& failures) {
    Check(raw.Size() == shapes.size(), label + " count", failures);
    for (unsigned int i = 0; i < raw.Size() && i < shapes.size(); ++i) {
        const auto fields = raw.GetObjectAt(i);
        const auto& mark = markOf(shapes[i]);
        const auto at = label + '[' + std::to_string(i) + "] ";
        const auto checkPaint = [&](const wchar_t* key, const std::optional<Gdiplus::Color>& actual,
                                    std::string_view name) {
            const auto expected = cat::ParsePaint(fields.GetNamedString(key, L""));
            Check(expected.has_value() == actual.has_value() &&
                  (!expected || expected->GetValue() == actual->GetValue()), at + std::string(name), failures);
        };
        checkPaint(L"fadeTo", mark.fadeTo, "fadeTo");
        checkPaint(L"stroke", mark.stroke, "stroke");
        const auto width = static_cast<float>(std::clamp(fields.GetNamedNumber(L"strokeWidth", 1), 0.1, 6.0));
        Check(mark.strokeWidth == width, at + "strokeWidth", failures);
        Check(mark.asleep.empty() != fields.HasKey(L"asleep") && mark.braced.empty() != fields.HasKey(L"braced"),
              at + "morphs", failures);
    }
}

std::size_t CountNearColor(const std::vector<BYTE>& pixels, Gdiplus::Color color) {
    std::size_t count = 0;
    for (std::size_t i = 0; i < pixels.size(); i += 4) {
        const int difference = std::abs(pixels[i] - color.GetB()) + std::abs(pixels[i + 1] - color.GetG()) +
                               std::abs(pixels[i + 2] - color.GetR());
        if (pixels[i + 3] > 250 && difference < 12) ++count;
    }
    return count;
}

void CheckSharedStyle(const char* filename, int& failures) {
    const auto bytes = ReadFixture(filename);
    std::wstring error;
    const auto skin = cat::ParseSkin(bytes, error);
    if (!skin) {
        Check(false, filename, failures);
        std::wcerr << error << L'\n';
        return;
    }
    const std::string name = filename;
    const auto raw = JsonObject::Parse(winrt::to_hstring(bytes));
    const auto eyeLayers = raw.GetNamedArray(L"eyeLayers", JsonArray());
    const auto nestedMark = [](const auto& shape) -> const auto& { return shape.mark; };
    CheckSharedShapes(raw.GetNamedArray(L"marks", JsonArray()), skin->marks,
                      [](const auto& mark) -> const auto& { return mark; }, name + " marks", failures);
    CheckSharedShapes(raw.GetNamedArray(L"accessories", JsonArray()), skin->accessories,
                      nestedMark, name + " accessories", failures);
    CheckSharedShapes(eyeLayers, skin->eyeLayers, nestedMark, name + " eye layers", failures);
    for (unsigned int i = 0; i < eyeLayers.Size() && i < skin->eyeLayers.size(); ++i) {
        const auto fields = eyeLayers.GetObjectAt(i);
        const auto& layer = skin->eyeLayers[i];
        Check(layer.followPupil == fields.GetNamedBoolean(L"followPupil", false) &&
              layer.closed == fields.GetNamedBoolean(L"closed", false) && layer.over == fields.GetNamedBoolean(L"over", false),
              name + " eyeLayers[" + std::to_string(i) + "] flags", failures);
    }

    const Pose awake{{56, 53}, 0, 0, 1, 1, 1, 1, 0, 0};
    const auto open = Render(awake, *skin);
    if (name == "fades-outlines.meltycat") {
        auto plain = *skin;
        for (auto& mark : plain.marks) {
            mark.fadeTo.reset();
            mark.stroke.reset();
        }
        for (auto& accessory : plain.accessories) {
            accessory.mark.fadeTo.reset();
            accessory.mark.stroke.reset();
        }
        Check(open != Render(awake, plain), name + " draws fades and outlines", failures);
    } else {
        auto asleep = awake;
        asleep.alert = asleep.eyeOpen = asleep.tailMotion = 0;
        const auto shut = Render(asleep, *skin);
        auto bare = *skin;
        bare.eyeLayers.clear();
        const auto bareOpen = Render(awake, bare), bareShut = Render(asleep, bare);
        Check(open != bareOpen && shut != bareShut, name + " changes both eye states", failures);
        const auto ownIris = CountNearColor(bareOpen, skin->iris);
        if (name == "drawn-eyes.meltycat") {
            Check(ownIris > 50 && CountNearColor(open, skin->iris) == 0, name + " replaces the default iris", failures);
            auto still = *skin;
            for (auto& layer : still.eyeLayers) layer.mark.asleep.clear();
            Check(shut != Render(asleep, still), name + " morphs the closed eye while asleep", failures);
        } else {
            auto replacing = *skin;
            for (auto& layer : replacing.eyeLayers) layer.over = false;
            Check(ownIris > 50 && CountNearColor(open, skin->iris) * 10 >= ownIris * 7 &&
                  CountNearColor(Render(awake, replacing), skin->iris) * 10 < ownIris,
                  name + " preserves the default iris under overlays", failures);
            // GDI+ blends most pixels of the thin lid line with the coat.
            // Recolour the lid to detect its contribution even at those edges.
            const auto lidCoverage = [&](SkinSpec variant, const std::vector<BYTE>& frame) {
                variant.eyelid = Gdiplus::Color(255, 0, 255, 0);
                return CountChangedPixels(frame, Render(asleep, variant));
            };
            const auto ownLid = lidCoverage(bare, bareShut);
            const auto overlayLid = lidCoverage(*skin, shut);
            const auto replacementLid = lidCoverage(replacing, Render(asleep, replacing));
            Check(ownLid > 10 && overlayLid * 10 >= ownLid * 7 && replacementLid * 10 < ownLid,
                  name + " preserves the default lid under overlays", failures);
        }
    }
    cat::RasterCache cache;
    CheckCache(cache, *skin, failures);
    std::cout << "Checked " << filename << '\n';
}

void CheckStandaloneItems(int& failures) {
    constexpr std::string_view item = R"({"name":"Glasses","slot":"face","shapes":[]})";
    Check(cat::IsAccessoryItem(item), "standalone accessory is recognized", failures);
    Check(cat::IsAccessoryItem(std::string("\xEF\xBB\xBF").append(item)), "UTF-8 BOM is accepted", failures);
    const std::string atLimit = std::string(item) + std::string(cat::maxSkinBytes - item.size(), ' ');
    Check(cat::IsAccessoryItem(atLimit), "accessory at the byte limit is recognized", failures);
    Check(!cat::IsAccessoryItem(atLimit + ' '), "oversized accessory is rejected", failures);
    for (const auto* invalid : {
             R"({"format":null,"slot":"face","shapes":[]})",
             R"({"palette":null,"slot":"face","shapes":[]})",
             R"({"slot":1,"shapes":[]})",
             R"({"slot":"face","shapes":{}})",
             R"({"slot":"face"})",
             R"({"shapes":[]})",
             R"([{"slot":"face","shapes":[]}])",
             R"({"slot":"face","shapes":[])"}) {
        Check(!cat::IsAccessoryItem(invalid), invalid, failures);
    }
}

} // namespace

int main() {
    winrt::init_apartment(winrt::apartment_type::single_threaded);
    Gdiplus::GdiplusStartupInput startup;
    ULONG_PTR token = 0;
    if (Gdiplus::GdiplusStartup(&token, &startup, nullptr) != Gdiplus::Ok) return 2;
    int failures = 0;
    CheckValidation(failures);
    CheckEyeLayers(failures);
    CheckStandaloneItems(failures);
    for (const auto* name : {"christmas-orange.meltycat", "little-gentleman.meltycat",
                             "marshmallow.meltycat", "accessory-edges.meltycat"}) {
        CheckFixture(name, failures);
    }
    for (const auto* name : {"fades-outlines.meltycat", "drawn-eyes.meltycat", "over-eyes.meltycat"}) {
        CheckSharedStyle(name, failures);
    }
    Gdiplus::GdiplusShutdown(token);
    winrt::uninit_apartment();
    return failures != 0;
}
