#include "cardboard_stage.h"
#include "animation.h"
#include "music.h"
#include "encounters.h"
#include "encounter_stage.h"
#include "poof.h"
#include "skin_window.h"
#include "encounters_window.h"
#include "settings_window.h"
#include "updates.h"
#include "snow.h"
#include "perch.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <roapi.h>
#include <shellapi.h>
#include <shellscalingapi.h>
#include <wtsapi32.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <deque>
#include <cwchar>
#include <future>
#include <iterator>
#include <list>
#include <optional>
#include <string_view>
#include <thread>
#include <vector>

namespace {

constexpr wchar_t windowClass[] = L"MeltyCat.Overlay";
constexpr UINT trayMessage = WM_APP + 1;
constexpr UINT_PTR trayTimer = 2;
constexpr UINT_PTR updateTimer = 3;
constexpr UINT_PTR menuFrameTimer = 4;
constexpr UINT updateIntervalMs = 60 * 60 * 1000;
constexpr ULONG_PTR importSkinMessage = 1, importEncounterMessage = 2;
constexpr UINT openEncounterMessage = WM_APP + 2;
using Clock = cat::Animation::Clock;
constexpr auto frameInterval = std::chrono::nanoseconds(1000000000) / 60;
constexpr auto noPerchInterval = std::chrono::milliseconds(250);
constexpr auto trayFocusHandoff = std::chrono::milliseconds(500);

Clock::duration PerchFrameInterval(const cat::Pose& pose, bool recentInput) {
    if (recentInput || pose.hunt > 0 || pose.brace > 0 || pose.chatter > 0 ||
        pose.squint > 0 || pose.petSymbolCount > 0 || pose.tailMotion > 0 ||
        pose.dreamCount > 0 || pose.earTwitch > 0 || (pose.alert == 0 && pose.eyeOpen > 0)) {
        return frameInterval;
    }
    return pose.alert > 0 ? frameInterval * 2 : frameInterval * 4;
}

class FrameTimer {
public:
    FrameTimer() : timer_(CreateWaitableTimerExW(nullptr, nullptr, CREATE_WAITABLE_TIMER_HIGH_RESOLUTION,
                                                TIMER_MODIFY_STATE | SYNCHRONIZE)) {
        if (!timer_) timer_ = CreateWaitableTimerW(nullptr, FALSE, nullptr);
    }
    FrameTimer(const FrameTimer&) = delete;
    FrameTimer& operator=(const FrameTimer&) = delete;
    ~FrameTimer() { if (timer_) CloseHandle(timer_); }

    bool Schedule(Clock::time_point frameStart, Clock::duration interval) {
        if (!timer_) return false;
        const auto now = Clock::now();
        const auto next = deadline_ + interval;
        deadline_ = interval == interval_ && next > now ? next : std::max(frameStart + interval, now);
        interval_ = interval;

        using TimerTicks = std::chrono::duration<LONGLONG, std::ratio<1, 10000000>>;
        LARGE_INTEGER due{};
        due.QuadPart = -std::max(1LL, std::chrono::duration_cast<TimerTicks>(deadline_ - now).count());
        return SetWaitableTimer(timer_, &due, 0, nullptr, nullptr, FALSE) != FALSE;
    }

    DWORD Wait() const {
        return MsgWaitForMultipleObjectsEx(1, &timer_, INFINITE, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
    }

private:
    HANDLE timer_;
    Clock::time_point deadline_{};
    Clock::duration interval_{};
};

class Surface {
public:
    Surface() = default;
    Surface(const Surface&) = delete;
    Surface& operator=(const Surface&) = delete;
    ~Surface() { Reset(); }

    bool Resize(int width, int height) {
        if (bitmap_ && size_.cx == width && size_.cy == height) return true;
        Reset();

        BITMAPINFO info{};
        info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
        info.bmiHeader.biWidth = width;
        info.bmiHeader.biHeight = -height;
        info.bmiHeader.biPlanes = 1;
        info.bmiHeader.biBitCount = 32;
        info.bmiHeader.biCompression = BI_RGB;

        dc_ = CreateCompatibleDC(nullptr);
        if (!dc_) return false;
        void* pixels = nullptr;
        bitmap_ = CreateDIBSection(dc_, &info, DIB_RGB_COLORS, &pixels, nullptr, 0);
        if (!bitmap_) return false;
        previous_ = SelectObject(dc_, bitmap_);
        if (!previous_) {
            Reset();
            return false;
        }
        pixels_ = static_cast<BYTE*>(pixels);
        size_ = {width, height};
        return true;
    }

    HDC Dc() const { return dc_; }
    HBITMAP Handle() const { return bitmap_; }
    BYTE* Pixels() const { return pixels_; }
    SIZE Size() const { return size_; }

private:
    void Reset() {
        if (previous_) SelectObject(dc_, previous_);
        if (bitmap_) DeleteObject(bitmap_);
        if (dc_) DeleteDC(dc_);
        dc_ = nullptr;
        bitmap_ = nullptr;
        previous_ = nullptr;
        pixels_ = nullptr;
        size_ = {};
    }

    HDC dc_ = nullptr;
    HBITMAP bitmap_ = nullptr;
    HGDIOBJ previous_ = nullptr;
    BYTE* pixels_ = nullptr;
    SIZE size_{};
};

HWND CreateOverlay(const wchar_t* title, void* context = nullptr) {
    const HWND window = CreateWindowExW(WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOPMOST |
                                            WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE,
                                        windowClass, title, WS_POPUP, 0, 0, 0, 0,
                                        nullptr, nullptr, GetModuleHandleW(nullptr), context);
    if (window) {
        const BOOL disabled = TRUE;
        DwmSetWindowAttribute(window, DWMWA_TRANSITIONS_FORCEDISABLED, &disabled, sizeof(disabled));
    }
    return window;
}

bool Present(HWND window, const Surface& surface, POINT position, BYTE opacity, bool raise) {
    POINT source{};
    SIZE size = surface.Size();
    BLENDFUNCTION blend{AC_SRC_OVER, 0, opacity, AC_SRC_ALPHA};
    if (!UpdateLayeredWindow(window, nullptr, &position, &size, surface.Dc(), &source, 0, &blend, ULW_ALPHA)) {
        return false;
    }
    if (raise) {
        SetWindowPos(window, HWND_TOPMOST, 0, 0, 0, 0,
                     SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
    }
    return true;
}

HICON MakeTrayIcon(const cat::SkinSpec& skin) {
    Surface image;
    if (!image.Resize(32, 32)) return nullptr;
    {
        Gdiplus::Bitmap bitmap(32, 32, 32 * 4, PixelFormat32bppPARGB, image.Pixels());
        Gdiplus::Graphics graphics(&bitmap);
        graphics.Clear(Gdiplus::Color(0, 0, 0, 0));
        cat::DrawTrayIcon(graphics, skin);
    }

    std::array<BYTE, 32 * 4> maskBits{};
    const HBITMAP mask = CreateBitmap(32, 32, 1, 1, maskBits.data());
    if (!mask) return nullptr;
    ICONINFO info{};
    info.fIcon = TRUE;
    info.hbmMask = mask;
    info.hbmColor = image.Handle();
    const HICON icon = CreateIconIndirect(&info);
    DeleteObject(mask);
    return icon;
}

bool IsTrayOverflowClass(std::wstring_view name) {
    return name == L"NotifyIconOverflowWindow" || name == L"TopLevelWindowForOverflowXamlIsland";
}

bool IsTrayClass(std::wstring_view name) {
    return name == L"Shell_TrayWnd" || name == L"Shell_SecondaryTrayWnd" || IsTrayOverflowClass(name);
}

bool IsShellSurface(HWND window) {
    if (window == GetDesktopWindow() || window == GetShellWindow()) return true;

    wchar_t name[128]{};
    GetClassNameW(window, name, static_cast<int>(std::size(name)));
    if (IsTrayClass(name)) return true;
    for (const wchar_t* shellClass : {L"Progman", L"WorkerW", L"MultitaskingViewFrame",
                                     L"LockScreenBackstopFrame", L"Windows.UI.Core.CoreWindow"}) {
        if (std::wcscmp(name, shellClass) == 0) return true;
    }
    return false;
}

struct Placement {
    HWND target = nullptr;
    POINT origin{};
    float scale = 1.0f;
    float tailDirection = 1.0f;
    LONG topPadding = 0;
    LONG leftEdge = 0;
    RECT work{};
    HMONITOR shelf = nullptr;

    // Presence only compares this token. Keep the actual HWND for focus handoff.
    HWND Identity() const { return shelf ? reinterpret_cast<HWND>(shelf) : target; }

    bool operator==(const Placement& other) const {
        return Identity() == other.Identity() && origin.x == other.origin.x && origin.y == other.origin.y &&
               scale == other.scale && tailDirection == other.tailDirection && topPadding == other.topPadding &&
               leftEdge == other.leftEdge && EqualRect(&work, &other.work);
    }

    Gdiplus::PointF LocalCursor(POINT cursor) const {
        return {(cursor.x - origin.x) / scale, (cursor.y - origin.y - topPadding) / scale};
    }

    float BoxRoom() const { return shelf ? 54.f : (origin.x - leftEdge) / scale; }

    float GuestRoom() const {
        return BoxRoom() - encounters::crabWidth;
    }
};

bool PlaceOnFrame(HWND target, const RECT& frame, const RECT& work, float dpiFactor, int catSize,
                  Placement& placement) {
    const float scale = std::min({dpiFactor * (catSize / 100.0f),
                                  (work.right - work.left) / static_cast<float>(cat::width),
                                  (work.bottom - work.top) / static_cast<float>(cat::height)});
    if (scale <= 0) return false;

    const auto pixels = [scale](int value) { return std::lround(value * scale); };
    const LONG desiredX = frame.right - pixels(cat::cornerX);
    const LONG normalTop = frame.top - pixels(cat::cornerY);
    if (frame.right <= work.left || frame.left >= work.right ||
        frame.bottom <= work.top || frame.top >= work.bottom) {
        return false;
    }
    // A perch moved away from the corner would leave the cat floating over the window.
    constexpr LONG slack = 1;
    if (frame.right > work.right + slack || desiredX < work.left - slack ||
        normalTop < work.top - slack || normalTop + pixels(cat::height) > work.bottom + slack) {
        return false;
    }
    const bool tailOutside = desiredX + pixels(cat::width) <= work.right;
    const LONG rightLimit = work.right - pixels(tailOutside ? cat::width : cat::foldedRight);
    const LONG topPadding = std::clamp(normalTop - work.top, 0L, pixels(cat::topPadding));
    placement = {target,
                 {std::clamp(desiredX, work.left, rightLimit), normalTop - topPadding},
                 scale, tailOutside ? 1.0f : -1.0f, topPadding, std::max(work.left, frame.left), work};
    return true;
}

bool PlaceOnShelf(HWND target, HMONITOR monitor, RECT room, float scale, PerchSpot spot, Placement& placement) {
    const perch::Bounds bounds(room, scale);
    if (!bounds.Fits()) return false;
    const auto corner = bounds.Corner(spot);
    const LONG padding = std::lround(cat::topPadding * scale);
    const POINT origin{corner.x - std::lround(cat::cornerX * scale),
                       corner.y - std::lround(cat::cornerY * scale) - padding};
    placement = {target, origin, scale, 1.f, padding, corner.x - std::lround(206 * scale), room, monitor};
    return true;
}

bool FindPlacement(HWND foreground, HWND overlay, const TrayMenu& menu, HMONITOR& pinned, Placement& placement) {
    const int catSize = menu.CatSize();
    if (menu.Mode() == PerchMode::Always) {
        MONITORINFO info{sizeof(info)};
        if (!pinned || !GetMonitorInfoW(pinned, &info)) {
            POINT cursor{};
            GetCursorPos(&cursor);
            pinned = MonitorFromPoint(cursor, MONITOR_DEFAULTTOPRIMARY);
            if (!GetMonitorInfoW(pinned, &info)) return false;
        }
        DEVICE_SCALE_FACTOR factor = SCALE_100_PERCENT;
        GetScaleFactorForMonitor(pinned, &factor);
        return PlaceOnShelf(foreground, pinned, info.rcWork, factor * catSize / 10000.f, menu.Spot(), placement);
    }
    pinned = nullptr;
    const HWND target = GetAncestor(foreground, GA_ROOTOWNER);
    if (!target || target == overlay || !IsWindowVisible(target) || IsIconic(target) ||
        IsShellSurface(target)) {
        return false;
    }

    DWORD cloaked = 0;
    DwmGetWindowAttribute(target, DWMWA_CLOAKED, &cloaked, sizeof(cloaked));
    if (cloaked) return false;

    RECT frame{};
    if (FAILED(DwmGetWindowAttribute(target, DWMWA_EXTENDED_FRAME_BOUNDS, &frame, sizeof(frame))) &&
        !GetWindowRect(target, &frame)) {
        return false;
    }
    if (IsRectEmpty(&frame)) return false;

    const POINT corner{frame.right - 1, frame.top};
    HMONITOR monitor = MonitorFromPoint(corner, MONITOR_DEFAULTTONULL);
    if (!monitor) monitor = MonitorFromRect(&frame, MONITOR_DEFAULTTONULL);
    MONITORINFO info{};
    info.cbSize = sizeof(info);
    if (!monitor || !GetMonitorInfoW(monitor, &info)) return false;

    const RECT& work = info.rcWork;
    const RECT& screen = info.rcMonitor;
    DEVICE_SCALE_FACTOR factor = SCALE_100_PERCENT;
    GetScaleFactorForMonitor(monitor, &factor);
    const auto covers = [&](RECT rect) {
        return frame.left <= rect.left && frame.top <= rect.top &&
               frame.right >= rect.right && frame.bottom >= rect.bottom;
    };
    if (IsZoomed(target) || covers(screen) || covers(work)) {
        RECT room{};
        return menu.Mode() == PerchMode::FullScreen && IntersectRect(&room, &screen, &frame) &&
               PlaceOnShelf(target, monitor, room, factor * catSize / 10000.f, menu.Spot(), placement);
    }
    return PlaceOnFrame(target, frame, work, factor / 100.0f, catSize, placement);
}

bool RenderShelf(Surface& surface, const cat::PerchSpec& spec, float scale, bool input) {
    const auto width = std::lround(226 * scale), height = std::lround(176 * scale);
    if (!surface.Resize(width, height)) return false;
    Gdiplus::Bitmap bitmap(width, height, width * 4, PixelFormat32bppPARGB, surface.Pixels());
    Gdiplus::Graphics g(&bitmap);
    g.Clear(Gdiplus::Color(0, 0, 0, 0));
    g.ScaleTransform(scale, scale);
    g.TranslateTransform(64, 44);
    perch::Draw(g, spec, input);
    return true;
}

class ShelfWindow {
    Surface surface_;
    Perch art_;
    float scale_ = 0;
    POINT position_{};
    BYTE opacity_ = 0;
public:
    HWND window = nullptr;
    ~ShelfWindow() { if (window) DestroyWindow(window); }
    void Hide() {
        if (window && art_) ShowWindow(window, SW_HIDE);
        art_.reset();
    }
    void Show(HWND overlay, const Placement& p, const Perch& art, BYTE opacity, bool raise) {
        if (!p.shelf || !art || !window) return Hide();
        const POINT pos{p.origin.x - std::lround(64 * p.scale),
                        p.origin.y + p.topPadding - std::lround(44 * p.scale)};
        const bool redraw = art != art_ || scale_ != p.scale;
        if (redraw && !RenderShelf(surface_, *art, p.scale, true)) return;
        if (redraw || opacity != opacity_ || position_.x != pos.x || position_.y != pos.y) {
            if (!Present(window, surface_, pos, opacity, false)) return;
        }
        if (raise || !art_) SetWindowPos(window, overlay, 0, 0, 0, 0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
        art_ = art;
        scale_ = p.scale;
        position_ = pos;
        opacity_ = opacity;
    }
};

class SnowWindow {
    HWND window_ = nullptr;
    Surface surface_;
    struct Dot { int radius; std::vector<UINT> pixels; };
    std::array<Dot, 8> dots_{};
    float scale_ = 0;
    double last_ = -1;

    void Prepare(float scale) {
        scale_ = scale;
        for (int i=0;i<8;++i) {
            const double radius = (.9+1.5*i/7)*scale;
            auto& dot = dots_[i];
            const int r = int(ceil(radius+1));
            dot.radius = r;
            dot.pixels.clear();
            for (int y=-r;y<=r;++y) for (int x=-r;x<=r;++x) {
                const double edge = radius-sqrt(double(x*x+y*y));
                const double white = .96*std::clamp(edge+.5,0.,1.);
                const double rim = .35*std::clamp(edge+.9,0.,1.)*(1-white);
                auto channel = [&](int value) { return UINT(255*white+value*rim); };
                dot.pixels.push_back((channel(255)<<24)|(channel(143)<<16)|(channel(169)<<8)|channel(196));
            }
        }
    }
public:
    ~SnowWindow() { if (window_) DestroyWindow(window_); }
    void Hide() {
        if (window_ && last_>=0) ShowWindow(window_,SW_HIDE);
        last_ = -1;
    }
    void Draw(const snow::Weather& weather,const Placement& p,double now,bool raise) {
        if (weather.air.empty() && weather.grains.empty()) return Hide();
        if (!raise && weather.grains.empty() && last_>=0 && now-last_<.029) return;
        if (!window_) window_=CreateOverlay(L"MeltyCat snow");
        if (!window_) return;
        if (p.scale!=scale_) Prepare(p.scale);
        const int w=int(ceil(450*scale_)), h=int(ceil(226*scale_));
        if (!surface_.Resize(w,h)) return;
        auto pixels=reinterpret_cast<UINT*>(surface_.Pixels());
        std::fill_n(pixels,w*h,0u);
        for (const auto& f : weather.air) {
            double age=now-f.born;
            int cx=int(lround((240+f.X(age))*scale_)), cy=int(lround((102+f.Y(age))*scale_));
            double radius=f.vx!=0 ? f.radius*std::min(1.,(f.life-age)/.18) : f.radius;
            if (radius<.45) continue;
            const auto& dot=dots_[size_t(std::clamp(lround((radius-.9)*7/1.5),0L,7L))];
            int r=dot.radius;
            for (int y=std::max(-r,-cy);y<=std::min(r,h-1-cy);++y)
                for (int x=std::max(-r,-cx);x<=std::min(r,w-1-cx);++x) {
                    auto& dst=pixels[(cy+y)*w+cx+x];
                    dst=std::max(dst,dot.pixels[(y+r)*(2*r+1)+x+r]);
                }
        }
        if (!weather.grains.empty()) {
            Gdiplus::Bitmap bitmap(w,h,w*4,PixelFormat32bppPARGB,surface_.Pixels());
            Gdiplus::Graphics g(&bitmap);
            g.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
            g.ScaleTransform(scale_,scale_);
            g.TranslateTransform(240,102);
            for (const auto& grain : weather.grains) {
                double t=now-grain.born;
                snow::DrawGrain(g,grain.X(t),grain.Y(t),grain.r,grain.Opacity(t));
            }
        }
        POINT pos{p.origin.x-lround(240*scale_),p.origin.y+p.topPadding-lround(102*scale_)};
        if (Present(window_,surface_,pos,255,raise || last_<0)) last_=now;
    }
};

struct DisplayedFrame {
    Placement placement;
    cat::Pose pose;
    Skin skin;
    bool resting;
    BYTE opacity;
    encounters::GuestFrame guest;
    encounters::InstalledEncounter scripted;
    std::optional<encounters::AssetPosition> asset;

    std::optional<cardboard::Scene> box = std::nullopt;
    snow::Snapshot snowScene{};
    Perch shelfArt{};

    bool SameDrawing(const DisplayedFrame& other) const {
        if (box || other.box || snowScene != other.snowScene || TopOutset()!=other.TopOutset()) return false;
        if (placement.scale != other.placement.scale || placement.topPadding != other.placement.topPadding ||
            skin != other.skin || !pose.SameDrawing(other.pose) || !guest.SameDrawing(other.guest) ||
            scripted != other.scripted || !(asset == other.asset) || LeftOutset() != other.LeftOutset()) return false;
        if (!scripted) return true;
        const LONG width = std::lround(cat::width * placement.scale);
        const LONG height = std::lround(cat::height * placement.scale) + placement.topPadding;
        return TopOutset() == other.TopOutset() && RightOutset(width) == other.RightOutset(width) &&
               BottomOutset(height) == other.BottomOutset(height);
    }

    POINT OverlayOrigin() const {
        return {placement.origin.x - LeftOutset(), placement.origin.y - TopOutset()};
    }

    LONG Pixels(float units) const { return static_cast<LONG>(std::ceil(units * placement.scale)); }

    LONG LeftOutset() const {
        const float extent = box ? 300.0f : scripted ? scripted->scripted->left : guest.visible ? guest.leftExtent : 0;
        // A scripted path needs room for its keys even when the foreground window is narrow.
        const LONG edge = scripted ? placement.work.left : placement.leftEdge;
        const LONG snowEdge = placement.shelf ? placement.work.left : placement.leftEdge;
        const LONG extra = snowScene && !snowScene->ledge.empty ?
            std::clamp(Pixels(placement.shelf ? 64.f : 230.f), 0L, std::max(0L, placement.origin.x - snowEdge)) : 0;
        return std::max(extra, std::clamp(Pixels(extent), 0L, std::max(0L, placement.origin.x - edge)));
    }

    LONG TopOutset() const {
        LONG rise = scripted ? Pixels(scripted->scripted->top) - placement.topPadding : 0;
        if (snowScene && snowScene->shed) rise = std::max(rise, Pixels(46));
        return std::clamp(rise, 0L, std::max(0L, placement.origin.y - placement.work.top));
    }

    LONG RightOutset(LONG width) const {
        if (!scripted) return 0;
        const LONG extra = Pixels(scripted->scripted->right) - width;
        return std::clamp(extra, 0L, std::max(0L, placement.work.right - placement.origin.x - width));
    }

    LONG BottomOutset(LONG height) const {
        if (!scripted) return 0;
        const LONG extra = placement.topPadding + Pixels(scripted->scripted->bottom) - height;
        return std::clamp(extra, 0L, std::max(0L, placement.work.bottom - placement.origin.y - height));
    }
};

bool RenderCat(Surface& surface, const DisplayedFrame& frame, cat::RasterCache* cache = nullptr) {
    const auto& placement = frame.placement;
    const LONG left = frame.LeftOutset(), top = frame.TopOutset();
    const LONG catWidth = std::lround(cat::width * placement.scale);
    const LONG catHeight = std::lround(cat::height * placement.scale) + placement.topPadding;
    const LONG width = catWidth + left + frame.RightOutset(catWidth);
    const LONG height = catHeight + top + frame.BottomOutset(catHeight);
    if (!surface.Resize(width, height)) return false;
    if (cache && !frame.snowScene && !frame.box && !frame.guest.visible && !frame.scripted) {
        cache->Render(surface.Pixels(), frame.pose, frame.skin, width, height, placement.topPadding, placement.scale);
        return true;
    }
    Gdiplus::Bitmap bitmap(width, height, width * 4, PixelFormat32bppPARGB, surface.Pixels());
    Gdiplus::Graphics g(&bitmap);
    g.Clear(Gdiplus::Color(0, 0, 0, 0));
    g.TranslateTransform(static_cast<float>(left), static_cast<float>(placement.topPadding + top));
    g.ScaleTransform(placement.scale, placement.scale);
    if (frame.snowScene) snow::DrawLedge(g, *frame.snowScene, placement.BoxRoom());
    encounters::DrawCrab(g, frame.guest);
    if (frame.box) cardboard::DrawBack(g, *frame.box);
    snow::DrawCat(g, frame.pose, *frame.skin, placement.topPadding / placement.scale, frame.snowScene);
    if (frame.box) cardboard::DrawFront(g, *frame.box);
    if (frame.asset && frame.scripted && frame.scripted->scripted->asset) {
        encounters::DrawVectorAsset(g, *frame.scripted->scripted->asset, *frame.asset);
    }
    return true;
}

class DreamRaster {
public:
    bool Render(Surface& surface, const DisplayedFrame& frame) {
        if (frame.box || !frame.pose.dreamCount || frame.pose.petSymbolCount || frame.guest.visible || frame.scripted) {
            return RenderCat(surface, frame, &cache_);
        }

        // Restore the original pixels before drawing the next set of Zs in the same order as Draw.
        auto base = frame;
        base.pose.dreamCount = 0;
        if (!frame_ || !base.SameDrawing(*frame_)) {
            frame_.reset();
            if (!RenderCat(base_, base)) return RenderCat(surface, frame);
            frame_ = base;
        }
        const auto size = base_.Size();
        if (!surface.Resize(size.cx, size.cy)) return false;
        std::memcpy(surface.Pixels(), base_.Pixels(), static_cast<std::size_t>(size.cx) * size.cy * 4);
        Gdiplus::Bitmap bitmap(size.cx, size.cy, size.cx * 4, PixelFormat32bppPARGB, surface.Pixels());
        Gdiplus::Graphics graphics(&bitmap);
        graphics.TranslateTransform(float(frame.LeftOutset()), float(frame.placement.topPadding + frame.TopOutset()));
        graphics.ScaleTransform(frame.placement.scale, frame.placement.scale);
        cat::DrawDreamOverlay(graphics, frame.pose, *frame.skin);
        return true;
    }

private:
    cat::RasterCache cache_;
    Surface base_;
    std::optional<DisplayedFrame> frame_;
};

bool PresentCat(HWND overlay, Surface& surface, DreamRaster& dreams, const DisplayedFrame& frame,
                const std::optional<DisplayedFrame>& displayed, bool raise) {
    auto position = frame.OverlayOrigin();
    if (!raise && displayed && frame.opacity == displayed->opacity && frame.SameDrawing(*displayed)) {
        const auto previous = displayed->OverlayOrigin();
        if (position.x == previous.x && position.y == previous.y) return true;
        if (UpdateLayeredWindow(overlay, nullptr, &position, nullptr, nullptr, nullptr, 0, nullptr, 0)) return true;
    }
    return dreams.Render(surface, frame) && Present(overlay, surface, position, frame.opacity, raise);
}

bool ReduceMotion() {
    BOOL animate = TRUE;
    return SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, &animate, 0) && !animate;
}

float PoofProgress(Clock::time_point start, Clock::time_point now) {
    return std::chrono::duration<float>(now - start) / std::chrono::duration<float>(poofDuration);
}

class PoofWindow {
public:
    PoofWindow(Placement placement, Clock::time_point start, bool reduceMotion,
               const DisplayedFrame* leaving = nullptr)
        : placement_(placement), start_(start), reduceMotion_(reduceMotion),
          window_(CreateOverlay(L"MeltyCat poof")) {
        if (leaving) {
            opacity_ = leaving->opacity;
            if (leaving->shelfArt) RenderShelf(board_, *leaving->shelfArt, placement.scale, false);
            auto catOnly = *leaving;
            catOnly.guest = {};
            catOnly.scripted.reset();
            catOnly.asset.reset();
            if (catOnly.snowScene) {
                auto snow = std::make_shared<snow::Scene>(*catOnly.snowScene);
                snow->ledge = {};
                catOnly.snowScene = snow;
                snapshotTop_ = catOnly.TopOutset();
            }
            RenderCat(snapshot_, catOnly);
        }
    }

    ~PoofWindow() { if (window_) DestroyWindow(window_); }

    bool Advance(Clock::time_point now) {
        const float progress = PoofProgress(start_, now);
        if (!window_ || progress >= 1) return false;
        const float scale = placement_.scale;
        const LONG margin = std::lround(poofMargin * scale);
        const LONG left = board_.Handle() ? std::lround(64 * scale) : margin;
        const LONG width = std::lround(cat::width * scale) + left + margin;
        const LONG height = std::lround(cat::height * scale) + placement_.topPadding + 2 * margin;
        if (!surface_.Resize(width, height)) return false;
        {
            Gdiplus::Bitmap frame(width, height, width * 4, PixelFormat32bppPARGB, surface_.Pixels());
            Gdiplus::Graphics g(&frame);
            g.Clear(Gdiplus::Color(0, 0, 0, 0));
            if (board_.Handle()) {
                const auto size = board_.Size();
                Gdiplus::Bitmap board(size.cx, size.cy, size.cx * 4, PixelFormat32bppPARGB, board_.Pixels());
                DrawWithOpacity(g, board, {0.f, margin + placement_.topPadding - 44 * scale,
                                static_cast<float>(size.cx), static_cast<float>(size.cy)},
                                PoofCatOpacity(false, reduceMotion_, progress) * (opacity_ / 255.0f));
            }
            if (snapshot_.Handle()) {
                const auto size = snapshot_.Size();
                Gdiplus::Bitmap cat(size.cx, size.cy, size.cx * 4, PixelFormat32bppPARGB, snapshot_.Pixels());
                const auto offset = static_cast<float>(margin);
                DrawWithOpacity(g, cat, {static_cast<float>(left), offset - snapshotTop_, static_cast<float>(size.cx), static_cast<float>(size.cy)},
                                PoofCatOpacity(false, reduceMotion_, progress) * (opacity_ / 255.0f));
            }
            if (!reduceMotion_) {
                g.TranslateTransform(static_cast<float>(left), static_cast<float>(margin + placement_.topPadding));
                g.ScaleTransform(scale, scale);
                DrawPoof(g, progress, scale);
            }
        }
        const POINT position{placement_.origin.x - left, placement_.origin.y - margin};
        if (!Present(window_, surface_, position, 255, !visible_)) return false;
        visible_ = true;
        return true;
    }

private:
    Placement placement_;
    Clock::time_point start_;
    bool reduceMotion_;
    BYTE opacity_ = 255;
    HWND window_;
    bool visible_ = false;
    Surface surface_;
    LONG snapshotTop_ = 0;
    Surface snapshot_, board_;
};

struct App {
    HWND overlay = nullptr;
    HWND menuOwner = nullptr;
    HWND trayPerch = nullptr;
    Clock::time_point trayFocusHandoffUntil{};
    UINT taskbarCreated = RegisterWindowMessageW(L"TaskbarCreated");
    bool menuOpen = false;
    POINT menuPosition{};
    UINT previewCommand = 0;
    Skin previewSkin;
    Perch previewPerch;
    std::optional<DisplayedFrame> displayed;
    struct Arrival { Clock::time_point start; bool reduceMotion; };
    std::optional<Arrival> arrival;
    PerchPresence presence;
    PoofGate poofGate;
    std::list<PoofWindow> poofs;
    POINT cursor{};
    Surface surface;
    DreamRaster dreams;
    snow::Weather weather;
    snow::Opening opening;
    SnowWindow sky;
    ShelfWindow shelf;
    HMONITOR pinned = nullptr;
    std::optional<POINT> grab;
    std::optional<snow::Stroke::Position> brushCursor;
    cat::Animation animation;
    music::Capture musicCapture;
    music::MusicMood musicMood;
    music::Groove groove;
    std::vector<Clock::time_point> heardBeats;
    music::Motion groovePose;
    std::optional<Clock::time_point> grooveAt;
    encounters::Runtime encounters;
    cardboard::Stage box;
    Preferences preferences = Preferences::Open();
    encounters::Library encounterLibrary{preferences};
    encounters::ScriptedStage scriptedStage;
    encounters::TrashWatcher trashWatcher;
    std::deque<std::filesystem::path> pendingEncounterFiles;
    HPOWERNOTIFY displayNotification = nullptr;
    bool sessionNotification = false;
    bool displayOff = false;
    bool systemSuspended = false;
    bool sessionLocked = false;
    NOTIFYICONDATAW tray{};
    SkinLibrary skins;
    TrayMenu trayMenu{skins, preferences};
    SkinWindow skinWindow{skins, trayMenu, [this] { RefreshTrayIcon(); }};
    EncountersWindow encountersWindow{
        trayMenu, encounters, encounterLibrary,
        [this] {
            encounters.SetEnabled(trayMenu.EncountersEnabled(), true);
            encounters.SetBoxEnabled(encounterLibrary.Enabled(L"cardboard"), true);
            Frame(GetForegroundWindow());
        },
        [this](std::wstring_view id) { scriptedStage.Cancel(id); },
        [this](encounters::InstalledEncounter encounter) { TryEncounter(std::move(encounter)); }
    };
    SettingsWindow settingsWindow{
        trayMenu,
        [this] { Frame(GetForegroundWindow()); },
        [this] {
            skinWindow.Refresh();
            encountersWindow.Refresh();
        },
        [this] { StartUpdateCheck(false); }
    };
    std::future<std::optional<std::wstring>> updateRequest;
    std::wstring availableUpdate;
    bool showUpdateResult = false;
    bool updateDialogOpen = false;

    ~App() {
        if (menuOwner) DestroyWindow(menuOwner);
        if (tray.hIcon) DestroyIcon(tray.hIcon);
    }

    void RegisterTrayIcon() {
        if (Shell_NotifyIconW(NIM_ADD, &tray)) {
            KillTimer(overlay, trayTimer);
        } else {
            // Explorer can be temporarily unavailable during sign-in or a restart.
            SetTimer(overlay, trayTimer, 2000, nullptr);
        }
    }

    HWND PerchForeground(HWND foreground) {
        // Explorer can take focus before the tray icon callback. Remember
        // the application even if a maximized window currently has no ledge.
        if (!foreground) return Clock::now() < trayFocusHandoffUntil ? trayPerch : nullptr;
        const HWND root = GetAncestor(foreground, GA_ROOT);
        trayFocusHandoffUntil = Clock::now() + trayFocusHandoff;
        if (root == menuOwner && menuOwner) return trayPerch;
        if (foreground == trayPerch) return foreground;
        wchar_t name[128]{};
        GetClassNameW(root, name, static_cast<int>(std::size(name)));
        if (IsTrayClass(name)) return IsWindow(trayPerch) ? trayPerch : nullptr;
        trayPerch = foreground;
        return foreground;
    }

    bool Paused() const { return displayOff || systemSuspended || sessionLocked; }

    void PowerStateChanged() {
        encounters.SetPaused(Paused());
        if (Paused()) {
            scriptedStage.Cancel();
            trashWatcher.Poll(Clock::now(), false, false);
        }
        Frame(GetForegroundWindow());
    }

    void TryEncounter(encounters::InstalledEncounter encounter) {
        const auto foreground = GetForegroundWindow();
        Frame(foreground);
        if (foreground != encountersWindow.Handle() || !displayed || displayed->placement.target != foreground ||
            Paused() || ReduceMotion() || menuOpen || encounters.HoldsStage() || box.Active() || scriptedStage.Active()) return;
        if (encounter->metadata.id == L"cardboard") {
            box.Start(cardboard::Cells(displayed->placement.BoxRoom()), false, Clock::now());
            Frame(foreground);
            return;
        }
        if (scriptedStage.Start(std::move(encounter), true, Clock::now())) Frame(foreground);
    }

    Clock::duration Frame(HWND foreground) {
        // The menu owns focus, but the cat stays on the underlying window.
        foreground = menuOpen ? trayPerch : PerchForeground(foreground);
        Placement placement{};
        const bool encountersFocused = foreground && foreground == encountersWindow.Handle();
        const bool observed = (trayMenu.Mode() == PerchMode::Always || foreground != skinWindow.Handle()) &&
                              FindPlacement(foreground, overlay, trayMenu, pinned, placement);
        if (grab && (!observed || !placement.shelf || Paused()) && GetCapture() == shelf.window)
            ReleaseCapture();
        const auto now = Clock::now();
        const int primaryButton = GetSystemMetrics(SM_SWAPBUTTON) ? VK_RBUTTON : VK_LBUTTON;
        const bool holding = observed && !presence.Shown() && (GetAsyncKeyState(primaryButton) & 0x8000) != 0;
        const auto event = presence.Update(now, observed ? placement.Identity() : nullptr, holding);
        const bool puff = poofGate.AllowsEffect(event, now, trayMenu.PoofCloudMode());
        const auto style = PoofStyleFor(puff, puff && ReduceMotion());
        const bool fade = style == PoofStyle::Fade;
        if (event == PerchEvent::Disappear) {
            if (displayed && style != PoofStyle::None) {
                poofs.emplace_back(displayed->placement, now, fade, &*displayed);
            }
        }
        if (event == PerchEvent::Appear && style != PoofStyle::None) {
            arrival = Arrival{now, fade};
        }
        if (event == PerchEvent::Move) arrival.reset();
        poofs.remove_if([now](PoofWindow& effect) { return !effect.Advance(now); });

        // A momentary loss of the perch keeps the last valid position.
        const bool hasPerch = presence.Shown() && (observed || displayed.has_value());
        if (hasPerch && !observed) placement = displayed->placement;
        POINT position{};
        const bool hasCursor = GetCursorPos(&position) != FALSE;
        if (hasCursor) cursor = position;
        const bool newPerch = !displayed || displayed->placement.Identity() != placement.Identity();
        const bool samePlacement = hasPerch && displayed && displayed->placement == placement;
        const float headroom = placement.topPadding / placement.scale;
        const auto localCursor = placement.LocalCursor(cursor);
        const bool overCat = hasCursor && samePlacement &&
                             cat::HitsPettingArea(localCursor, displayed->pose, *displayed->skin, headroom);
        LASTINPUTINFO input{sizeof(input), 0};
        const auto inputTick = GetLastInputInfo(&input) ? std::optional<DWORD>(input.dwTime) : std::nullopt;
        const bool paused = Paused();
        musicCapture.SetEnabled(trayMenu.MusicEnabled() && !paused);
        const auto sound = musicCapture.Take(heardBeats);
        groove.Add(heardBeats);
        const auto musicMode = musicMood.Update(now, sound);
        const bool musicPresent = sound.Present(now);
        const bool switchedWindow = observed && displayed && displayed->placement.Identity() != placement.Identity();
        if (switchedWindow && box.Held()) box.CancelDrag();
        box.CheckButton();
        auto occupied = [&] { return scriptedStage.Active() || box.Active() || encounters.HoldsStage(); };
        const bool waiting = !weather.Ready() && (opening.holding || (!opening.taken && occupied()));
        animation.Observe(now, cursor, inputTick, placement.scale, overCat, switchedWindow,
                          !waiting && (encounters.SleepGameActive() || box.Sleeping()), musicPresent, box.Held());

        const bool crabEnabled = trayMenu.EncountersEnabled();
        const bool boxEnabled = encounterLibrary.Enabled(L"cardboard");
        encounters.SetEnabled(crabEnabled);
        encounters.SetBoxEnabled(boxEnabled);
        const bool previouslyHeld = opening.holding;
        const auto listener = encounterLibrary.FirstTrashListener();
        const bool scriptedWasActive = static_cast<bool>(scriptedStage.Active());
        const bool crabWasActive = encounters.HoldsStage();
        const bool reduceMotion = ReduceMotion();
        const bool snowOn = trayMenu.SnowEnabled() && !reduceMotion && !paused;
        if (!snowOn) weather.Stop();
        auto openStage = [&] {
            opening.Update(occupied(), weather.Ready());
            encounters.SetPaused(paused || opening.holding);
            if (opening.holding || previouslyHeld) {
                if (box.Active()) box.HoldStart(now);
                if (scriptedStage.Active()) scriptedStage.HoldStart(now);
            }
        };
        openStage();
        const bool canDraw = observed && hasPerch && !paused;
        const bool available = canDraw && !reduceMotion;
        auto scripted = scriptedStage.Frame(now, available, encounterLibrary);
        const auto room = hasPerch ? std::optional<float>(placement.GuestRoom()) : std::nullopt;
        const int cells = available ? cardboard::Cells(placement.BoxRoom()) : 0;
        const bool boxWasActive = box.Active();
        if (!opening.holding && box.Advance(now, cells, canDraw, animation.SleepInterrupted() || !boxEnabled)) encounters.OtherLeft();
        auto guest = boxWasActive ? encounters::GuestFrame{} : encounters.Frame(now, room, reduceMotion,
                                            {animation.CatLooking(), animation.AttentionOnGuest(), animation.BracedAtGuest(),
                                             animation.AsleepFromInput(), animation.DeepAsleep(), animation.SleepInterrupted(),
                                             animation.SleepInterruption() == cat::Animation::Interruption::Music},
                                            !scriptedStage.Active(), cells != 0);
        if (!boxWasActive && encounters.HandedOff()) box.Start(cells, true, now);
        const bool free = available && !box.Active() && !scriptedStage.Active() && !encounters.HoldsStage() && !guest.visible;
        const bool eventFree = free && !boxWasActive && !scriptedWasActive && !crabWasActive;
        if (trashWatcher.Poll(now, static_cast<bool>(listener) && !paused, eventFree)) {
            scriptedStage.Start(listener, false, now);
            scripted = scriptedStage.Frame(now, available, encounterLibrary);
        }
        openStage();
        if (opening.holding) {
            guest = {};
            scripted = {};
            animation.ReleaseGuest();
        } else if (scriptedStage.Active()) scripted.ApplyRequest(animation);
        else guest.ApplyRequest(animation);
        encountersWindow.SetTryAvailable(encountersFocused && free && !scriptedStage.Active(), cells != 0);

        if (!grooveAt || now - *grooveAt >= frameInterval * 2) {
            groovePose = groove.Update(now, reduceMotion ? music::GrooveMode::Off : musicMode);
            grooveAt = now;
        }
        if (!hasPerch) {
            brushCursor.reset();
            sky.Hide();
            if (snowOn && trayMenu.SnowAlways() && !opening.holding) weather.waiting=true;
            else {
                weather.Leave();
                if (opening.holding) weather.Stop();
            }
            const bool wasShown = displayed.has_value();
            displayed.reset();
            arrival.reset();
            if (previewCommand && !paused && DrawPreview(now, false)) return frameInterval;
            shelf.Hide();
            if (wasShown || previewCommand) ShowWindow(overlay, SW_HIDE);
            return poofs.empty() && !presence.Settling() ? noPerchInterval : frameInterval;
        }

        const auto& skin = trayMenu.ActiveSkin();
        auto pose = animation.Sample(now, localCursor, placement.tailDirection, newPerch, groovePose, skin->huntTail,
                                     reduceMotion || weather.Burdens());
        if (reduceMotion) pose.purr = pose.nuzzle = 0;
        const double seconds = std::chrono::duration<double>(now.time_since_epoch()).count();
        if (!snowOn || !hasCursor || opening.taken || newPerch)
            brushCursor.reset();
        if (snowOn) {
            // Observe existing cursor samples only after the cat and guests have handled input.
            std::optional<snow::Stroke> stroke;
            if (hasCursor && !opening.taken) {
                const snow::Stroke::Position point{
                    (cursor.x-placement.origin.x)/double(placement.scale),
                    (cursor.y-placement.origin.y-placement.topPadding)/double(placement.scale)};
                if (brushCursor && samePlacement && weather.shown)
                    stroke.emplace(*brushCursor,point);
                brushCursor=point;
            }
            const float top = (placement.work.top - placement.origin.y - placement.topPadding) / placement.scale;
            weather.Advance(seconds, animation.AsleepFromInput(), pose, opening, skin, placement.BoxRoom(),
                            std::max(-98.f, top), stroke, trayMenu.SnowAlways(), placement.topPadding / placement.scale,
                            placement.shelf ? trayMenu.ActivePerch() : nullptr, newPerch);
        }
        auto scene = opening.holding ? std::nullopt :
            box.Render(now, pose, skin->longhair, placement.origin, placement.topPadding, placement.scale);
        const bool arriving = arrival.has_value();
        BYTE opacity = 255;
        if (arrival) {
            const float progress = PoofProgress(arrival->start, now);
            opacity = static_cast<BYTE>(std::lround(255 * PoofCatOpacity(true, arrival->reduceMotion, progress)));
            if (progress >= 1) arrival.reset();
        }
        const bool guestChanged = box.Active() || !displayed || displayed->box || !guest.SameDrawing(displayed->guest) ||
                                  scriptedStage.Active() != displayed->scripted || !(scripted.asset == displayed->asset);
        const bool guestAnimating = guest.visible && (guestChanged || pose.eyeOpen != displayed->pose.eyeOpen);
        auto nextFrame = (presence.Settling() || arrival || !poofs.empty() || box.Active() || guestAnimating ||
                                scriptedStage.Active()) ? frameInterval
            : PerchFrameInterval(pose, inputTick && GetTickCount() - *inputTick < 800);
        if ((musicPresent && !reduceMotion) || groove.Amount() > 0)
            nextFrame = std::min(nextFrame, frameInterval * 2);
        if (weather.falling || !weather.air.empty()) nextFrame = std::min(nextFrame, frameInterval * 2);
        if (weather.shed || !weather.grains.empty()) nextFrame = frameInterval;
        if (!newPerch) sky.Draw(weather, placement, seconds, false);
        const bool resting = pose.alert == 0 && pose.eyeOpen == 0 && pose.tailMotion == 0 && pose.dreamCount == 0 &&
                             pose.earTwitch == 0 && pose.squint == 0 && pose.petSymbolCount == 0 &&
                             pose.grooveNod == 0 && pose.grooveTilt == 0;
        const auto art = placement.shelf ? trayMenu.ActivePerch() : nullptr;
        if (!placement.shelf && !previewPerch) shelf.Hide();
        if (!arriving && resting && samePlacement && displayed->resting && displayed->skin == skin && displayed->shelfArt == art &&
            !guestChanged && weather.shown == displayed->snowScene &&
            pose.pawTuckLeft == displayed->pose.pawTuckLeft && pose.pawTuckRight == displayed->pose.pawTuckRight) {
            return nextFrame;
        }

        const DisplayedFrame frame{placement, pose, skin, resting, opacity, guest,
            opening.holding ? nullptr : scriptedStage.Active(), scripted.asset, std::move(scene), weather.shown, art};
        if (previewCommand && !paused) {
            displayed = frame;
            DrawPreview(now, newPerch);
        } else {
            if (!PresentCat(overlay, surface, dreams, frame, displayed, newPerch)) return nextFrame;
            if (art) shelf.Show(overlay, placement, art, opacity, newPerch);
            displayed = frame;
        }
        if (newPerch) sky.Draw(weather, placement, seconds, true);
        if (event == PerchEvent::Appear && style == PoofStyle::Cloud) {
            // The arrival cloud is above the main overlay.
            poofs.emplace_back(placement, now, false);
            if (!poofs.back().Advance(now)) poofs.pop_back();
        }
        return nextFrame;
    }

    void StartUpdateCheck(bool manual) {
        if (updateDialogOpen) return;
        if (!manual && !updates::AutoCheckDue(updates::Now(), trayMenu.LastUpdateCheck(),
                                              trayMenu.AutoCheckUpdates(), updates::CurrentVersion())) {
            return;
        }
        if (updateRequest.valid()) {
            // A manual click can use the same request and still show its result.
            showUpdateResult = showUpdateResult || manual;
            return;
        }
        showUpdateResult = manual;
        std::packaged_task<std::optional<std::wstring>()> fetch(updates::FetchLatestTag);
        auto result = fetch.get_future();
        try {
            // The worker owns the request and shares no window or App state.
            std::thread(std::move(fetch)).detach();
            updateRequest = std::move(result);
        } catch (const std::system_error&) {
            if (manual) ShowUpdateDialog(false, false);
        }
    }

    void FinishUpdateCheck() {
        if (!updateRequest.valid() ||
            updateRequest.wait_for(std::chrono::seconds::zero()) != std::future_status::ready) {
            return;
        }
        std::optional<std::wstring> tag;
        try {
            tag = updateRequest.get();
        } catch (const std::exception&) {
            // A worker failure has the same result as a failed request.
        }
        const bool newer = tag && updates::IsNewer(*tag, updates::CurrentVersion());
        if (tag) {
            trayMenu.RecordUpdateCheck(updates::Now());
            availableUpdate = newer ? updates::VersionName(*tag) : std::wstring_view{};
        }
        if (showUpdateResult) ShowUpdateDialog(tag.has_value(), newer);
    }

    void ShowUpdateDialog(bool answered, bool newer) {
        const auto& text = trayMenu.UpdateLabels();
        const auto current = updates::VersionName(updates::CurrentVersion());
        const std::wstring message = newer ? text.Newer(availableUpdate, current)
                                           : answered ? text.UpToDate(current) : text.failed;
        const TASKDIALOG_BUTTON buttons[]{
            {newer ? IDYES : IDOK, newer ? text.download : text.ok},
            {IDCANCEL, text.later},
        };
        const bool wasEnabled = trayMenu.AutoCheckUpdates();
        TASKDIALOGCONFIG dialog{};
        dialog.cbSize = sizeof(dialog);
        dialog.hwndParent = overlay;
        dialog.dwFlags = TDF_ALLOW_DIALOG_CANCELLATION;
        if (wasEnabled) dialog.dwFlags |= TDF_VERIFICATION_FLAG_CHECKED;
        dialog.pszWindowTitle = L"meltycat";
        dialog.pszContent = message.c_str();
        dialog.cButtons = newer ? 2 : 1;
        dialog.pButtons = buttons;
        dialog.pszVerificationText = text.automatically;
        BOOL enabled = wasEnabled;
        int pressed = 0;
        updateDialogOpen = true;
        const auto result = TaskDialogIndirect(&dialog, &pressed, nullptr, &enabled);
        updateDialogOpen = false;
        if (FAILED(result)) return;
        trayMenu.SetAutoCheckUpdates(enabled != FALSE);
        settingsWindow.RefreshUpdateCheck();
        if (newer && pressed == IDYES) {
            ShellExecuteW(nullptr, L"open", updates::downloadPage, nullptr, nullptr, SW_SHOWNORMAL);
        }
        if (!wasEnabled && enabled) StartUpdateCheck(false);
    }

    void HandleTrayCommand(UINT command) {
        const auto action = trayMenu.Select(command);
        if (action == TrayMenu::Action::Exit) {
            DestroyWindow(overlay);
            return;
        }
        if (action == TrayMenu::Action::CheckForUpdates) {
            StartUpdateCheck(true);
            return;
        }
        if (action == TrayMenu::Action::OpenEncounters) {
            encountersWindow.Show();
            return;
        }
        if (action == TrayMenu::Action::OpenSettings) {
            settingsWindow.Show();
            Frame(GetForegroundWindow());
            return;
        }
        if (action == TrayMenu::Action::OpenMusicPrivacy) {
            ShellExecuteW(nullptr, L"open", L"ms-settings:privacy", nullptr, nullptr, SW_SHOWNORMAL);
            return;
        }
        if (action == TrayMenu::Action::ChangeSkin || action == TrayMenu::Action::ChangePerch) {
            skinWindow.Show({}, action == TrayMenu::Action::ChangePerch);
        } else {
            if (action == TrayMenu::Action::SkinChanged) {
                RefreshTrayIcon();
                const HWND foreground = GetForegroundWindow();
                Frame(foreground ? foreground : menuOwner);
            }
            if (command) {
                skinWindow.Refresh();
                encountersWindow.Refresh();
            }
        }
    }

    void RefreshTrayIcon() {
        const HICON icon = MakeTrayIcon(*trayMenu.ActiveSkin());
        if (!icon) return;
        const HICON previousIcon = tray.hIcon;
        tray.hIcon = icon;
        if (!Shell_NotifyIconW(NIM_MODIFY, &tray)) RegisterTrayIcon();
        if (previousIcon) DestroyIcon(previousIcon);
    }

    void RememberTrayPerch() {
        if (displayed && displayed->placement.target) trayPerch = displayed->placement.target;
        trayFocusHandoffUntil = Clock::now() + trayFocusHandoff;
    }

    // Preview only changes what gets painted. The live pose, weather and
    // encounters keep advancing against the real window and selected skin.
    bool DrawPreview(Clock::time_point now, bool raise) {
        DisplayedFrame frame{};
        if (displayed) frame = *displayed;
        if (!displayed || (previewPerch && !frame.placement.shelf)) {
            const auto monitor = MonitorFromPoint(menuPosition, MONITOR_DEFAULTTONEAREST);
            MONITORINFO info{sizeof(info)};
            DEVICE_SCALE_FACTOR factor = SCALE_100_PERCENT;
            GetScaleFactorForMonitor(monitor, &factor);
            const float scale = factor * trayMenu.CatSize() / 10000.f;
            frame = {};
            if (!GetMonitorInfoW(monitor, &info) ||
                !PlaceOnShelf(nullptr, monitor, info.rcWork, scale, trayMenu.Spot(), frame.placement)) return false;
            frame.shelfArt = trayMenu.ActivePerch();
            frame.opacity = 255;
            if (displayed) {
                frame.pose = displayed->pose;
                frame.pose.tailDirection = 1;
            } else {
                const auto& skin = previewSkin ? previewSkin : trayMenu.ActiveSkin();
                frame.pose = animation.Sample(now, frame.placement.LocalCursor(cursor), 1, raise,
                                              groovePose, skin->huntTail, ReduceMotion());
            }
        }
        frame.skin = previewSkin ? previewSkin : trayMenu.ActiveSkin();
        if (previewPerch && previewPerch!=frame.shelfArt) {
            frame.shelfArt = previewPerch;
            if (frame.snowScene && !frame.snowScene->ledge.empty) {
                auto preview = std::make_shared<snow::Scene>(*frame.snowScene);
                preview->ledge = {};
                frame.snowScene = preview;
            }
        }
        if (displayed && frame.skin != displayed->skin) frame.snowScene.reset();
        if (!dreams.Render(surface, frame) ||
            !Present(overlay, surface, frame.OverlayOrigin(), frame.opacity, raise)) return false;
        shelf.Show(overlay, frame.placement, frame.shelfArt, frame.opacity, raise);
        return true;
    }

    void ClearPreview() {
        previewCommand = 0;
        previewSkin.reset();
        previewPerch.reset();
    }

    void RestorePreview() {
        if (!previewCommand) return;
        ClearPreview();
        if (displayed) {
            const auto& frame = *displayed;
            if (dreams.Render(surface, frame))
                Present(overlay, surface, frame.OverlayOrigin(), frame.opacity, false);
            shelf.Show(overlay, frame.placement, frame.shelfArt, frame.opacity, false);
        } else {
            ShowWindow(overlay, SW_HIDE);
            shelf.Hide();
        }
    }

    void PreviewChoice(UINT command) {
        if (command == previewCommand || Paused()) return;
        const auto board = trayMenu.PerchChoice(command);
        const auto skinId = trayMenu.SkinChoice(command);
        if (!board && skinId.empty()) return RestorePreview();
        const bool raise = !displayed && !previewCommand;
        previewCommand = command;
        previewSkin = skinId.empty() ? nullptr : skins.Find(skinId);
        previewPerch = board ? board->skin : nullptr;
        if (!DrawPreview(Clock::now(), raise)) RestorePreview();
    }

    static LRESULT CALLBACK MenuProc(HWND window, UINT message, WPARAM w, LPARAM l, UINT_PTR, DWORD_PTR context) {
        auto& app = *reinterpret_cast<App*>(context);
        if (message == WM_TIMER && w == menuFrameTimer) {
            if (app.menuOpen && !app.Paused()) app.Frame(app.trayPerch);
            return 0;
        }
        if (message == WM_MENUSELECT && HIWORD(w) != 0xffff)
            app.PreviewChoice((HIWORD(w) & MF_POPUP) ? 0 : LOWORD(w));
        return DefSubclassProc(window, message, w, l);
    }

    static LRESULT CALLBACK ShelfProc(HWND window, UINT message, WPARAM w, LPARAM l, UINT_PTR, DWORD_PTR context) {
        auto& app = *reinterpret_cast<App*>(context);
        if (message == WM_NCHITTEST) return HTCLIENT;
        if (message == WM_SETCURSOR) {
            SetCursor(LoadCursorW(nullptr, IDC_SIZEALL));
            return TRUE;
        }
        if (message == WM_CANCELMODE && GetCapture() == window) ReleaseCapture();
        if (message == WM_CAPTURECHANGED && app.grab) {
            app.grab.reset();
            app.trayMenu.SetSpot(app.trayMenu.Spot(), true);
        }
        if (app.displayed && app.displayed->placement.shelf &&
            (message == WM_LBUTTONDOWN || message == WM_MOUSEMOVE || message == WM_LBUTTONUP)) {
            const auto& p = app.displayed->placement;
            POINT cursor{static_cast<short>(LOWORD(l)), static_cast<short>(HIWORD(l))};
            ClientToScreen(window, &cursor);
            if (message == WM_LBUTTONDOWN) {
                const auto corner = perch::Bounds(p.work, p.scale).Corner(app.trayMenu.Spot());
                app.grab = POINT{cursor.x - corner.x, cursor.y - corner.y};
                SetCapture(window);
                if (GetCapture() != window) app.grab.reset();
                return 0;
            }
            if (app.grab && (message == WM_MOUSEMOVE || message == WM_LBUTTONUP)) {
                const POINT corner{cursor.x - app.grab->x, cursor.y - app.grab->y};
                app.trayMenu.SetSpot(perch::Bounds(p.work, p.scale).Spot(corner, app.trayMenu.Spot()), false);
                if (message == WM_LBUTTONUP) ReleaseCapture();
                return 0;
            }
        }
        return DefSubclassProc(window, message, w, l);
    }

    void ShowTrayMenu() {
        if (menuOpen) return;
        const HMENU menu = trayMenu.Create(availableUpdate, musicCapture.Read().status);
        if (!menu) return;
        RememberTrayPerch();
        menuOpen = true;
        GetCursorPos(&menuPosition);
        const HWND previousForeground = GetForegroundWindow();
        ShowWindow(menuOwner, SW_SHOWNOACTIVATE);
        SetForegroundWindow(menuOwner);
        // TrackPopupMenu pumps window messages but never waits on FrameTimer.
        // Keep painting on this same UI thread until the nested loop returns.
        SetTimer(menuOwner, menuFrameTimer, 16, nullptr);
        const UINT command = trayMenu.Track(menuOwner, menu, menuPosition);
        KillTimer(menuOwner, menuFrameTimer);
        PostMessageW(menuOwner, WM_NULL, 0, 0);
        const HWND foreground = GetForegroundWindow();
        if (!foreground || foreground == menuOwner) {
            const HWND restore = previousForeground ? previousForeground : trayPerch;
            if (restore && restore != menuOwner) SetForegroundWindow(restore);
        }
        ShowWindow(menuOwner, SW_HIDE);
        trayFocusHandoffUntil = Clock::now() + trayFocusHandoff;
        menuOpen = false;
        // Keep a confirmed preview visible until the normal renderer takes over.
        const bool confirmed = displayed && command && command == previewCommand &&
                               (displayed->shelfArt || !trayMenu.SkinChoice(command).empty());
        if (confirmed) ClearPreview();
        else RestorePreview();
        HandleTrayCommand(command);
        if (trayMenu.PerchChoice(command)) Frame(GetForegroundWindow());
    }
};

LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam) {
    if (message == WM_NCHITTEST) return HTTRANSPARENT;
    if (message == WM_MOUSEACTIVATE) return MA_NOACTIVATE;
    if (message == WM_NCCREATE) {
        const auto* create = reinterpret_cast<const CREATESTRUCTW*>(lParam);
        SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(create->lpCreateParams));
    }

    auto* app = reinterpret_cast<App*>(GetWindowLongPtrW(window, GWLP_USERDATA));
    if (!app) return DefWindowProcW(window, message, wParam, lParam);
    if (message && message == app->taskbarCreated) {
        app->RegisterTrayIcon();
        return 0;
    }

    switch (message) {
    case WM_COPYDATA: {
        const auto data = reinterpret_cast<const COPYDATASTRUCT*>(lParam);
        if (!data || (data->dwData != importSkinMessage && data->dwData != importEncounterMessage) || !data->lpData ||
            data->cbData < 2 * sizeof(wchar_t) || data->cbData > 32768 * sizeof(wchar_t) ||
            data->cbData % sizeof(wchar_t) != 0) return FALSE;
        const auto text = static_cast<const wchar_t*>(data->lpData);
        const auto length = data->cbData / sizeof(wchar_t);
        if (std::wmemchr(text, L'\0', length) != text + length - 1) return FALSE;
        const std::filesystem::path file(text);
        if (data->dwData == importEncounterMessage) {
            if (!encounters::IsEncounterFile(file)) return FALSE;
            app->pendingEncounterFiles.push_back(file);
            if (!PostMessageW(window, openEncounterMessage, 0, 0)) {
                app->pendingEncounterFiles.pop_back();
                return FALSE;
            }
        } else {
            if (!IsSkinFile(file)) return FALSE;
            app->skinWindow.Show(file);
        }
        return TRUE;
    }
    case openEncounterMessage: {
        if (app->pendingEncounterFiles.empty()) return 0;
        auto file = std::move(app->pendingEncounterFiles.front());
        app->pendingEncounterFiles.pop_front();
        app->encountersWindow.Show(file);
        return 0;
    }
    case WM_TIMER:
        if (wParam == trayTimer) app->RegisterTrayIcon();
        if (wParam == updateTimer) app->StartUpdateCheck(false);
        return 0;
    case WM_POWERBROADCAST:
        if (wParam == PBT_APMSUSPEND) app->systemSuspended = true;
        if (wParam == PBT_APMRESUMEAUTOMATIC || wParam == PBT_APMRESUMESUSPEND) app->systemSuspended = false;
        if (wParam == PBT_POWERSETTINGCHANGE && lParam) {
            const auto* setting = reinterpret_cast<const POWERBROADCAST_SETTING*>(lParam);
            if (setting->PowerSetting == GUID_SESSION_DISPLAY_STATUS && setting->DataLength == sizeof(DWORD)) {
                DWORD state;
                std::memcpy(&state, setting->Data, sizeof(state));
                app->displayOff = state == 0;
            }
        }
        app->PowerStateChanged();
        return TRUE;
    case WM_WTSSESSION_CHANGE:
        if (wParam == WTS_SESSION_LOCK || wParam == WTS_SESSION_UNLOCK) {
            app->sessionLocked = wParam == WTS_SESSION_LOCK;
            app->PowerStateChanged();
        }
        return 0;
    case trayMessage:
        if (lParam == WM_LBUTTONDOWN || lParam == WM_RBUTTONDOWN) app->RememberTrayPerch();
        if (lParam == WM_LBUTTONUP || lParam == WM_RBUTTONUP) app->ShowTrayMenu();
        return 0;
    case WM_DESTROY:
        if (app->displayNotification) UnregisterPowerSettingNotification(app->displayNotification);
        if (app->sessionNotification) WTSUnRegisterSessionNotification(window);
        KillTimer(window, trayTimer);
        KillTimer(window, updateTimer);
        Shell_NotifyIconW(NIM_DELETE, &app->tray);
        PostQuitMessage(0);
        return 0;
    default:
        return DefWindowProcW(window, message, wParam, lParam);
    }
}

int Run(HINSTANCE instance, const std::filesystem::path& file) {
    App app;
    // Keep tray commands available even when the cat overlay itself is hidden.
    app.menuOwner = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_LAYERED, L"STATIC", L"", WS_POPUP,
                                    0, 0, 1, 1, nullptr, nullptr, instance, nullptr);
    if (!app.menuOwner || !SetLayeredWindowAttributes(app.menuOwner, 0, 0, LWA_ALPHA)) return 1;

    const WNDCLASSW windowType{0, WindowProc, 0, 0, instance, nullptr, nullptr, nullptr,
                               nullptr, windowClass};
    if (!RegisterClassW(&windowType)) return 1;

    app.overlay = CreateOverlay(L"meltycat", &app);
    if (!app.overlay) return 1;
    app.shelf.window = CreateOverlay(L"MeltyCat perch");
    if (!app.shelf.window ||
        !SetWindowSubclass(app.shelf.window, App::ShelfProc, 1, reinterpret_cast<DWORD_PTR>(&app)) ||
        !SetWindowSubclass(app.menuOwner, App::MenuProc, 1, reinterpret_cast<DWORD_PTR>(&app))) return 1;
    SetWindowLongPtrW(app.shelf.window, GWL_EXSTYLE,
                      GetWindowLongPtrW(app.shelf.window, GWL_EXSTYLE) & ~WS_EX_TRANSPARENT);
    app.displayNotification = RegisterPowerSettingNotification(app.overlay, &GUID_SESSION_DISPLAY_STATUS,
                                                               DEVICE_NOTIFY_WINDOW_HANDLE);
    app.sessionNotification = WTSRegisterSessionNotification(app.overlay, NOTIFY_FOR_THIS_SESSION) != FALSE;

    app.tray.cbSize = sizeof(app.tray);
    app.tray.hWnd = app.overlay;
    app.tray.uID = 1;
    app.tray.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
    app.tray.uCallbackMessage = trayMessage;
    app.tray.hIcon = MakeTrayIcon(*app.trayMenu.ActiveSkin());
    wcscpy_s(app.tray.szTip, L"meltycat");
    if (!app.tray.hIcon) {
        DestroyWindow(app.overlay);
        return 1;
    }

    app.RegisterTrayIcon();
    SetTimer(app.overlay, updateTimer, updateIntervalMs, nullptr);
    app.StartUpdateCheck(false);
    app.trayMenu.RefreshStartupRegistration();
    RegisterSkinAssociation();
    RegisterDocumentAssociation(L".meltyperch", L"meltycat.perch", L"meltycat perch");
    RegisterDocumentAssociation(encounters::encounterExtension, L"meltycat.encounter", L"meltycat encounter");
    if (encounters::IsEncounterFile(file)) app.encountersWindow.Show(file);
    else if (!file.empty()) app.skinWindow.Show(file);
    FrameTimer timer;
    const auto start = Clock::now();
    auto nextFrame = app.Frame(GetForegroundWindow());
    bool running = timer.Schedule(start, nextFrame);
    while (running) {
        const DWORD event = timer.Wait();
        if (event == WAIT_OBJECT_0) {
            const auto frameStart = Clock::now();
            nextFrame = app.Frame(GetForegroundWindow());
            running = timer.Schedule(frameStart, nextFrame);
        } else if (event != WAIT_OBJECT_0 + 1) {
            break;
        }

        MSG message{};
        for (int i = 0; i < 64 && PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE); ++i) {
            if (message.message == WM_QUIT) return static_cast<int>(message.wParam);
            if (app.skinWindow.HandleKey(message) || app.encountersWindow.HandleKey(message) ||
                app.settingsWindow.HandleKey(message)) continue;
            TranslateMessage(&message);
            DispatchMessageW(&message);
        }
        if (IsWindow(app.overlay)) app.FinishUpdateCheck();
    }
    DestroyWindow(app.overlay);
    return 1;
}

std::filesystem::path DocumentArgument() {
    int count = 0;
    const auto arguments = CommandLineToArgvW(GetCommandLineW(), &count);
    if (!arguments) return {};
    std::filesystem::path file;
    if (count == 2 && (IsSkinFile(arguments[1]) || encounters::IsEncounterFile(arguments[1]))) {
        std::error_code ec;
        file = std::filesystem::absolute(arguments[1], ec);
        if (ec) file.clear();
    }
    LocalFree(arguments);
    return file;
}

void ForwardDocument(const std::filesystem::path& file) {
    if (file.empty()) return;
    HWND overlay = nullptr;
    for (int attempt = 0; attempt < 80 && !overlay; ++attempt) {
        overlay = FindWindowW(windowClass, L"meltycat");
        if (!overlay) Sleep(25);
    }
    if (!overlay) return;
    DWORD pid = 0;
    if (GetWindowThreadProcessId(overlay, &pid)) AllowSetForegroundWindow(pid);
    auto path = file.native();
    if (path.size() >= 32768) return;
    const auto type = encounters::IsEncounterFile(file) ? importEncounterMessage : importSkinMessage;
    COPYDATASTRUCT data{type, static_cast<DWORD>((path.size() + 1) * sizeof(wchar_t)), path.data()};
    SendMessageTimeoutW(overlay, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG, 3000, nullptr);
}

} // namespace

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE, PWSTR, int) {
    const auto file = DocumentArgument();
    const HANDLE singleInstance = CreateMutexW(nullptr, FALSE, L"Local\\MeltyCat.Prototype");
    const DWORD mutexError = GetLastError();
    if (!singleInstance) return 1;
    if (mutexError == ERROR_ALREADY_EXISTS) {
        ForwardDocument(file);
        CloseHandle(singleInstance);
        return 0;
    }

    Gdiplus::GdiplusStartupInput input;
    ULONG_PTR gdiplus = 0;
    int result = 1;
    if (SUCCEEDED(RoInitialize(RO_INIT_SINGLETHREADED))) {
        if (Gdiplus::GdiplusStartup(&gdiplus, &input, nullptr) == Gdiplus::Ok) {
            try {
                result = Run(instance, file);
            } catch (const std::exception&) {
                result = 1;
            }
            Gdiplus::GdiplusShutdown(gdiplus);
        }
        RoUninitialize();
    }
    CloseHandle(singleInstance);
    if (result != 0) {
        MessageBoxW(nullptr, L"启动失败。请从 Windows 桌面重新运行 meltycat。",
                    L"meltycat", MB_OK | MB_ICONERROR);
    }
    return result;
}
