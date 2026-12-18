#pragma once
#include "cat.h"
#include "cardboard.h"

namespace cardboard {
void DrawBack(Gdiplus::Graphics& graphics, const Scene& scene);
void DrawFront(Gdiplus::Graphics& graphics, const Scene& scene);
void Blend(cat::Pose& pose, const Scene& scene, double weight);
}
