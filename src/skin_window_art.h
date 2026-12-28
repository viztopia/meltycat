#pragma once

#include "perch.h"

// All coordinates are in DIPs. These colours match the wardrobe on the site.
namespace wardrobe {
using namespace Gdiplus;
constexpr ARGB paper = 0xfffffdfa, ink = 0xff252238, muted = 0xff696478;
constexpr ARGB lilac = 0xffefedf7, yellow = 0xffffd45e, white = 0xffffffff;
constexpr int width = 464, height = 440;
constexpr int sceneY = 54, sceneH = 208, perchExtra = 18;
constexpr int arrowLeft = 28, arrowSize = 36, arrowRight = width - arrowLeft - arrowSize;
constexpr int ArrowY(bool shelf) { return sceneY + (sceneH + (shelf ? perchExtra : 0) - arrowSize) / 2; }
constexpr int tabWidth = 106, tabHeight = 30, tabPad = 3;
constexpr int tabsW = 2 * (tabWidth + tabPad), tabsH = tabHeight + 2 * tabPad;
constexpr int dropTop = 304;

inline const wchar_t* Typeface(std::wstring_view lang) {
    if (lang == L"zh-CN") return L"Microsoft YaHei UI";
    if (lang == L"zh-TW") return L"Microsoft JhengHei UI";
    if (lang == L"ja") return L"Yu Gothic UI";
    if (lang == L"ko") return L"Malgun Gothic";
    if (lang == L"th") return L"Leelawadee UI";
    return L"Segoe UI";
}

struct LabelFont {
    HDC dc;
    HFONT font;
    HGDIOBJ old;
    LabelFont(HDC dest, const wchar_t* face, int size, int weight) : dc(dest) {
        font = CreateFontW(-size, 0, 0, 0, weight, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
                           OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
                           DEFAULT_PITCH, face);
        old = SelectObject(dc, font);
        SetBkMode(dc, TRANSPARENT);
    }
    LabelFont(const LabelFont&) = delete;
    LabelFont& operator=(const LabelFont&) = delete;
    ~LabelFont() {
        SelectObject(dc, old);
        DeleteObject(font);
    }
};

inline COLORREF TextColor(Gdiplus::ARGB color) {
    return RGB((color >> 16) & 255, (color >> 8) & 255, color & 255);
}

inline void RoundedPath(GraphicsPath& path, float x, float y, float w, float h, float r) {
    const float d = 2 * r;
    path.AddArc(x, y, d, d, 180, 90);
    path.AddArc(x + w - d, y, d, d, 270, 90);
    path.AddArc(x + w - d, y + h - d, d, d, 0, 90);
    path.AddArc(x, y + h - d, d, d, 90, 90);
    path.CloseFigure();
}

inline void Round(Graphics& g, ARGB color, float x, float y, float w, float h, float r, ARGB border = 0) {
    GraphicsPath path;
    RoundedPath(path, x, y, w, h, r);
    SolidBrush fill(Color{color});
    g.FillPath(&fill, &path);
    if (border) {
        Pen edge(Color{border}, 1);
        g.DrawPath(&edge, &path);
    }
}

inline void Dot(Graphics& g, ARGB color, float x, float y, float r) {
    SolidBrush brush(Color{color});
    g.FillEllipse(&brush, x-r, y-r, 2*r, 2*r);
}

inline void Star(Graphics& g, float x, float y, float size, ARGB color) {
    const float a = size * .23f;
    const PointF points[]{{x,y-size}, {x+a,y-a}, {x+size*.82f,y}, {x+a,y+a},
                          {x,y+size}, {x-a,y+a}, {x-size*.82f,y}, {x-a,y-a}};
    SolidBrush fill(Color{color});
    g.FillPolygon(&fill, points, 8);
}

inline void Sky(Graphics& g, bool shelf) {
    const int skyHeight = sceneH + (shelf ? perchExtra : 0);
    const auto state = g.Save();
    GraphicsPath clip;
    RoundedPath(clip, 16, sceneY, width - 32, float(skyHeight), 16);
    LinearGradientBrush dusk(PointF{0,sceneY-1.f}, PointF{0,sceneY+skyHeight+1.f},
                             Color(0xffe3dffd), Color(0xffffe6d2));
    g.FillPath(&dusk, &clip);
    g.SetClip(&clip, CombineModeIntersect);
    // Fit the decorative sky independently of the cat and perch.
    g.TranslateTransform(16, sceneY);
    g.ScaleTransform((width - 32) / 480.f, skyHeight / 222.f);
    g.TranslateTransform(-20, -64);
    // A small crescent and two drifting banks of clouds.
    GraphicsPath moon(FillModeWinding);
    moon.AddBezier(406, 96, 382, 96, 381, 132, 406, 132);
    moon.AddBezier(406, 132, 415, 132, 421, 126, 423, 119);
    moon.AddBezier(423, 119, 406, 124, 397, 106, 406, 96);
    SolidBrush gold(Color(0xffffcd62));
    g.FillPath(&gold, &moon);
    Star(g, 111, 111, 9, white);
    Star(g, 129, 100, 4, white);
    Star(g, 375, 162, 6, white);
    Star(g, 438, 139, 4, white);
    Star(g, 83, 213, 5, 0xffffc467);
    for (auto pt : {PointF{62,116}, PointF{163,137}, PointF{350,94}, PointF{411,191}, PointF{465,102}})
        Dot(g, white, pt.X, pt.Y, 1.8f);
    GraphicsPath clouds(FillModeWinding);
    for (auto p : {PointF{12,237},PointF{61,260},PointF{100,276},PointF{422,281},PointF{468,253},PointF{510,231}})
        clouds.AddEllipse(p.X-38, p.Y-34, 76.f, 85.f);
    SolidBrush mist(Color(0x88ffffff));
    g.FillPath(&mist, &clouds);
    g.Restore(state);
}

inline void Scene(Graphics& g, const cat::SkinSpec& skin, const Perch& shelf) {
    Sky(g, !!shelf);
    const auto state = g.Save();
    // Keep the desktop cat at 1:1 and the hanging scene at its original 94%.
    g.SetClip(Rect(arrowLeft + arrowSize, sceneY, arrowRight - arrowLeft - arrowSize, sceneH + (shelf ? perchExtra : 0)), CombineModeIntersect);
    g.TranslateTransform(width / 2.f - 260, sceneY - 64.f);
    if (shelf) {
        g.TranslateTransform(203.f, 108.f);
        g.ScaleTransform(.94f, .94f);
        perch::Draw(g, *shelf);
    } else {
        // A miniature window, with enough space beyond its edge for the whole tail.
        g.TranslateTransform(0.f, -14.f);
        Round(g, 0x11392f67, 108, 170, 224, 148, 14);
        Round(g, 0xfffcfbff, 110, 166, 220, 148, 12, 0xffd1cbe3);
        Pen divider(Color(0xffe9e5f1), 1);
        g.DrawLine(&divider, 111, 193, 329, 193);
        Dot(g, 0xffffa99a, 126, 180, 3.5f);
        Dot(g, 0xffffcf6a, 138, 180, 3.5f);
        Dot(g, 0xff9ad5bf, 150, 180, 3.5f);
        // A faint paw print on the mock window, clear of the hanging paws.
        SolidBrush watermark(Color(0xffefedf7));
        g.FillEllipse(&watermark, 193, 228, 6, 9);
        g.FillEllipse(&watermark, 201, 221, 7, 10);
        g.FillEllipse(&watermark, 211, 221, 7, 10);
        g.FillEllipse(&watermark, 220, 228, 6, 9);
        GraphicsPath pad;
        pad.AddBezier(198, 245, 198, 241, 205, 234, 209, 234);
        pad.AddBezier(209, 234, 214, 234, 221, 241, 221, 245);
        pad.AddBezier(221, 245, 221, 253, 214, 249, 209, 249);
        pad.AddBezier(209, 249, 205, 249, 198, 253, 198, 245);
        g.FillPath(&watermark, &pad);
        g.TranslateTransform(330.f - cat::cornerX, 166.f - cat::cornerY);
    }
    cat::Pose pose{};
    pose.cursor = {54, 47};
    pose.eyeOpen = pose.alert = pose.tailDirection = 1;
    pose.tailMotion = skin.longhair ? .26f : .65f;
    pose.swing = .12f;
    cat::Draw(g, pose, skin, 6);
    g.Restore(state);
}

enum class Icon { Cat, Shelf, Folder, Clipboard, Sparkles, Back, Forward, Down, External, Trash, Drop, Check };

inline void Symbol(Graphics& g, Icon icon, ARGB color, float x, float y) {
    const auto state = g.Save();
    g.TranslateTransform(x-10, y-10);
    Pen pen(Color{color}, 1.65f);
    pen.SetLineJoin(LineJoinRound);
    pen.SetLineCap(LineCapRound, LineCapRound, DashCapRound);
    const auto line = [&](std::initializer_list<PointF> points) {
        g.DrawLines(&pen, points.begin(), static_cast<int>(points.size()));
    };
    switch (icon) {
    case Icon::Check: line({{6,10},{9,13},{14,7}}); break;
    case Icon::Cat: {
        GraphicsPath face;
        face.AddBezier(3,10, 2,7, 3,3, 4,3);
        face.AddLine(4,3, 8,6);
        face.AddLine(8,6, 12,6);
        face.AddLine(12,6, 16,3);
        face.AddBezier(16,3, 17,3, 18,7, 17,10);
        face.AddBezier(17,10, 20,20, 0,20, 3,10);
        g.DrawPath(&pen, &face);
        Dot(g, color, 7, 11, 1);
        Dot(g, color, 13, 11, 1);
        break;
    }
    case Icon::Shelf:
        g.DrawRectangle(&pen, 2, 13, 16, 3);
        line({{4,12},{5,5}});
        line({{16,12},{15,5}});
        Dot(g, color, 5, 4, 2);
        Dot(g, color, 15, 4, 2);
        break;
    case Icon::Folder:
        line({{2,15},{2,4},{8,4},{10,6},{17,6},{17,9}});
        line({{2,16},{5,9},{19,9},{16,16},{2,16}});
        break;
    case Icon::Clipboard:
        line({{6,5},{4,5},{4,18},{16,18},{16,5},{14,5}});
        g.DrawRectangle(&pen, 7, 3, 6, 4);
        line({{7,11},{13,11}});
        line({{7,14},{11,14}});
        break;
    case Icon::Sparkles:
        line({{8,5},{10,10},{15,12},{10,14},{8,19},{6,14},{1,12},{6,10},{8,5}});
        Star(g, 15, 4.5f, 4.5f, color);
        break;
    case Icon::Back: line({{12,5},{7,10},{12,15}}); break;
    case Icon::Forward: line({{8,5},{13,10},{8,15}}); break;
    case Icon::Down: line({{6,8},{10,12},{14,8}}); break;
    case Icon::External:
        line({{5,15},{15,5}});
        line({{6,5},{15,5},{15,14}});
        break;
    case Icon::Drop:
        line({{10,2},{10,12}});
        line({{6,8},{10,12},{14,8}});
        line({{2,12},{2,17},{18,17},{18,12}});
        break;
    case Icon::Trash:
        line({{3,5},{17,5}});
        line({{8,2},{12,2}});
        line({{5,8},{6,17},{14,17},{15,8}});
        break;
    }
    g.Restore(state);
}
} // namespace wardrobe
