#pragma once
#include <functional>
#include <windows.h>

namespace cardboard {
// Only this rectangle participates in hit testing. The artwork stays click-through.
class Input {
    HWND window_ = nullptr;
    bool held_ = false;
    static LRESULT CALLBACK Proc(HWND w, UINT msg, WPARAM wp, LPARAM lp) {
        if (msg == WM_NCCREATE)
            SetWindowLongPtrW(w, GWLP_USERDATA,
                              reinterpret_cast<LONG_PTR>(reinterpret_cast<CREATESTRUCTW*>(lp)->lpCreateParams));
        auto self = reinterpret_cast<Input*>(GetWindowLongPtrW(w, GWLP_USERDATA));
        if (!self)
            return DefWindowProcW(w, msg, wp, lp);
        POINT p{static_cast<short>(LOWORD(lp)), static_cast<short>(HIWORD(lp))};
        switch (msg) {
        case WM_MOUSEACTIVATE:
            return MA_NOACTIVATE;
        case WM_LBUTTONDOWN:
            ClientToScreen(w, &p);
            if (!self->held_ && self->take(p.x)) {
                self->held_ = true;
                SetCapture(w);
            }
            return 0;
        case WM_MOUSEMOVE:
            if (self->held_) {
                ClientToScreen(w, &p);
                if (wp & MK_LBUTTON)
                    self->move(p.x);
                else
                    self->End(true);
            }
            return 0;
        case WM_LBUTTONUP:
            self->End(false);
            return 0;
        case WM_CANCELMODE:
        case WM_CAPTURECHANGED:
            self->End(true);
            return 0;
        }
        return DefWindowProcW(w, msg, wp, lp);
    }

  public:
    Input() = default;
    Input(const Input&) = delete;
    Input& operator=(const Input&) = delete;
    std::function<bool(int)> take;
    std::function<void(int)> move;
    std::function<void(bool)> finish;
    bool Held() const { return held_; }
    void End(bool cancel) {
        if (!held_)
            return;
        held_ = false;
        if (GetCapture() == window_)
            ReleaseCapture();
        finish(cancel);
    }
    void Hide() {
        End(true);
        if (window_)
            ShowWindow(window_, SW_HIDE);
    }
    void Place(RECT r) {
        if (!window_) {
            WNDCLASSW wc{};
            wc.lpfnWndProc = Proc;
            wc.hInstance = GetModuleHandleW(nullptr);
            wc.lpszClassName = L"MeltyCatBoxInput";
            wc.hbrBackground = GetSysColorBrush(COLOR_WINDOW);
            wc.hCursor = LoadCursorW(nullptr, IDC_HAND);
            RegisterClassW(&wc);
            window_ =
                CreateWindowExW(WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_LAYERED | WS_EX_TOPMOST, wc.lpszClassName,
                                L"", WS_POPUP, 0, 0, 0, 0, nullptr, nullptr, wc.hInstance, this);
            if (!SetLayeredWindowAttributes(window_, 0, 1, LWA_ALPHA)) {
                if (window_)
                    DestroyWindow(window_);
                window_ = nullptr;
                return;
            }
        }
        SetWindowPos(window_, HWND_TOPMOST, r.left, r.top, r.right - r.left, r.bottom - r.top,
                     SWP_NOACTIVATE | SWP_SHOWWINDOW);
    }
    ~Input() {
        if (window_)
            DestroyWindow(window_);
    }
};
} // namespace cardboard
