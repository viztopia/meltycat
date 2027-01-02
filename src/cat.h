#pragma once

#include "skin_spec.h"

#include <memory>
#include <functional>
#include <string_view>

namespace cat {

constexpr int width = 224;
constexpr int height = 190;
constexpr int topPadding = 24;
constexpr int cornerX = 152;
constexpr int cornerY = 72;
constexpr int foldedRight = 167;
constexpr float dreamLifetime = 3.2f;
constexpr float dreamStagger = 0.8f;
constexpr float chatterMarkLifetime = 0.48f;
constexpr float chatterMarkStagger = 0.08f;
constexpr float petSymbolLifetime = 2.6f;
constexpr float petSymbolStagger = 0.45f;

struct Pose {
    Gdiplus::PointF cursor;
    float swing;
    float curl;
    float eyeOpen;
    float tailDirection;
    float alert;
    float tailMotion;
    float dreamAge;
    int dreamCount;
    float hunt = 0;
    float brace = 0;
    float tailTwitch = 0;
    float chatter = 0;
    float chatterAge = -1;
    float earTwitch = 0;
    std::string_view chatterCode{};
    float squint = 0;
    float petSymbolAge = 0;
    int petSymbolCount = 0;
    float pawTuckLeft = 0;
    float pawTuckRight = 0;
    float tailWave = 0;
    float tailWavePhase = 0;
    bool petIsNote = false;
    bool blendDozeEyes = false;
    std::optional<Gdiplus::PointF> peekTarget = std::nullopt;
    float grooveNod = 0;
    float grooveTilt = 0;
    struct HeadNudge { float x, y, angle; } headNudge{};
    std::optional<float> tailBrace = std::nullopt;

    float yawn = 0;
    float stretch = 0;
    float purr = 0;
    float nuzzle = 0;

    bool SameDrawing(const Pose& other) const;
};

// A single overlay with an immutable skin. Render into a top-down, tightly
// packed PARGB surface. Guests and custom outsets use the normal Draw path.
class RasterCache {
public:
    void Render(BYTE* pixels, const Pose& pose, const std::shared_ptr<const SkinSpec>& skin,
                int columns, int rows, int top, float scale);

private:
    struct Layer {
        std::vector<UINT> pixels;
        void Composite(BYTE* destination) const;
    };
    std::shared_ptr<const SkinSpec> skin_;
    int columns_ = 0, rows_ = 0, top_ = 0;
    float scale_ = 0;
    Layer body_, head_;
    bool hasFront_ = false, frontOnly_ = false;
    std::optional<Pose> previous_;
};

bool HitsPettingArea(Gdiplus::PointF cursor, const Pose& pose, const SkinSpec& skin, float headroom);
std::array<Gdiplus::PointF, tailSegments + 1> TailSpine(const Pose& pose, bool longhair, bool gentle);
struct HeadTransform { Gdiplus::PointF center; float angle; Gdiplus::PointF gaze; };
HeadTransform StockHead(const Pose& pose, bool longhair, float headroom = topPadding);
using PaintLayer = std::function<void(Gdiplus::Graphics&)>;
void Draw(Gdiplus::Graphics& graphics, const Pose& pose, const SkinSpec& skin, float headroom,
          const PaintLayer& overBody = {}, const PaintLayer& overHead = {});
void DrawDreamOverlay(Gdiplus::Graphics& graphics, const Pose& pose, const SkinSpec& skin);
void DrawTrayIcon(Gdiplus::Graphics& graphics, const SkinSpec& skin);

} // namespace cat
