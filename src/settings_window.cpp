#include "settings_window.h"
#include "skin_window_art.h"

#include <commctrl.h>

#include <utility>

namespace {
constexpr wchar_t windowClass[] = L"MeltyCat.Settings";
constexpr DWORD windowStyle = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_CLIPCHILDREN;
constexpr int clientWidth = 384;
constexpr int clientHeight = 210;

void AddChoice(HWND combo, const wchar_t* text) {
    SendMessageW(combo, CB_ADDSTRING, 0, reinterpret_cast<LPARAM>(text));
}

void Check(HWND control, bool checked) {
    SendMessageW(control, BM_SETCHECK, checked ? BST_CHECKED : BST_UNCHECKED, 0);
}

bool Checked(HWND control) {
    return SendMessageW(control, BM_GETCHECK, 0, 0) == BST_CHECKED;
}
} // namespace

SettingsWindow::SettingsWindow(TrayMenu& menu, std::function<void()> sizeChanged,
                               std::function<void()> languageChanged, std::function<void()> autoCheckEnabled)
    : menu_(menu), sizeChanged_(std::move(sizeChanged)), languageChanged_(std::move(languageChanged)),
      autoCheckEnabled_(std::move(autoCheckEnabled)) {}

SettingsWindow::~SettingsWindow() {
    if (window_) DestroyWindow(window_);
}

void SettingsWindow::Show() {
    if (!window_) {
        const INITCOMMONCONTROLSEX controls{sizeof(controls), ICC_BAR_CLASSES};
        if (!InitCommonControlsEx(&controls)) return;
        const HINSTANCE instance = GetModuleHandleW(nullptr);
        const WNDCLASSW type{0, WindowProc, 0, 0, instance, nullptr, LoadCursorW(nullptr, IDC_ARROW),
                             nullptr, nullptr, windowClass};
        if (!RegisterClassW(&type) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return;

        returnTo_ = GetForegroundWindow();
        const auto monitor = MonitorFromWindow(returnTo_, MONITOR_DEFAULTTONEAREST);
        MONITORINFO info{sizeof(info)};
        if (!GetMonitorInfoW(monitor, &info)) return;
        const auto& work = info.rcWork;
        const int centerX = work.left + (work.right - work.left) / 2;
        const int centerY = work.top + (work.bottom - work.top) / 2;
        if (!CreateWindowExW(WS_EX_CONTROLPARENT, windowClass, L"", windowStyle, centerX, centerY,
                             clientWidth, clientHeight, nullptr, nullptr, instance, this)) return;

        const UINT dpi = GetDpiForWindow(window_);
        RECT bounds{0, 0, MulDiv(clientWidth, dpi, 96), MulDiv(clientHeight, dpi, 96)};
        AdjustWindowRectExForDpi(&bounds, windowStyle, FALSE, WS_EX_CONTROLPARENT, dpi);
        const LONG width = bounds.right - bounds.left, height = bounds.bottom - bounds.top;
        SetWindowPos(window_, nullptr, std::max(work.left, centerX - width / 2),
                     std::max(work.top, centerY - height / 2), width, height, SWP_NOZORDER | SWP_NOACTIVATE);
    }
    Check(startup_, menu_.StartsWithWindows());
    RefreshUpdateCheck();
    ShowWindow(window_, SW_SHOW);
    SetForegroundWindow(window_);
}

bool SettingsWindow::HandleKey(MSG& message) const {
    return window_ && (message.hwnd == window_ || IsChild(window_, message.hwnd)) &&
           IsDialogMessageW(window_, &message) != FALSE;
}

bool SettingsWindow::CreateControls() {
    const auto control = [&](const wchar_t* kind, DWORD style) {
        return CreateWindowExW(0, kind, L"", WS_CHILD | WS_VISIBLE | WS_CLIPSIBLINGS | style,
                               0, 0, 0, 0, window_, nullptr, GetModuleHandleW(nullptr), nullptr);
    };
    constexpr DWORD labelStyle = SS_LEFT | SS_CENTERIMAGE | SS_NOPREFIX;
    constexpr DWORD comboStyle = WS_TABSTOP | WS_VSCROLL | CBS_DROPDOWNLIST;
    sizeLabel_ = control(WC_STATICW, labelStyle);
    slider_ = control(TRACKBAR_CLASSW, WS_TABSTOP | TBS_NOTICKS | TBS_BOTH);
    percent_ = control(WC_STATICW, SS_RIGHT | SS_CENTERIMAGE);
    poofLabel_ = control(WC_STATICW, labelStyle);
    poof_ = control(WC_COMBOBOXW, comboStyle);
    languageLabel_ = control(WC_STATICW, labelStyle);
    language_ = control(WC_COMBOBOXW, comboStyle);
    startup_ = control(WC_BUTTONW, WS_TABSTOP | BS_AUTOCHECKBOX);
    automatically_ = control(WC_BUTTONW, WS_TABSTOP | BS_AUTOCHECKBOX);
    if (!sizeLabel_ || !slider_ || !percent_ || !poofLabel_ || !poof_ || !languageLabel_ ||
        !language_ || !startup_ || !automatically_) return false;

    constexpr int units = cat_size::sliderUnitsPerPercent;
    SendMessageW(slider_, TBM_SETRANGE, TRUE, MAKELPARAM(cat_size::minimum * units, cat_size::maximum * units));
    SendMessageW(slider_, TBM_SETLINESIZE, 0, cat_size::step * units);
    SendMessageW(slider_, TBM_SETPAGESIZE, 0, cat_size::tickSpacing * units);
    for (std::size_t i = 0; i < TrayMenu::LanguageCount(); ++i) AddChoice(language_, TrayMenu::LanguageName(i));
    SendMessageW(language_, CB_SETCURSEL, menu_.SelectedLanguage(), 0);
    SendMessageW(language_, CB_SETMINVISIBLE, TrayMenu::LanguageCount(), 0);
    RefreshLabels();
    RefreshSize();
    return true;
}

void SettingsWindow::Layout() {
    const UINT dpi = GetDpiForWindow(window_);
    const auto px = [dpi](int value) { return MulDiv(value, dpi, 96); };
    const auto place = [&](HWND control, int x, int y, int width, int height) {
        MoveWindow(control, px(x), px(y), px(width), px(height), TRUE);
    };

    const HFONT old = font_;
    font_ = CreateFontW(-px(13), 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
                        OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
                        DEFAULT_PITCH, wardrobe::Typeface(menu_.Language()));
    const HFONT font = font_ ? font_ : static_cast<HFONT>(GetStockObject(DEFAULT_GUI_FONT));
    for (const HWND item : {sizeLabel_, slider_, percent_, poofLabel_, poof_, languageLabel_, language_,
                            startup_, automatically_}) {
        SendMessageW(item, WM_SETFONT, reinterpret_cast<WPARAM>(font), TRUE);
    }
    if (old) DeleteObject(old);

    // Give longer translations more label space without widening the window.
    const auto text = menu_.SettingsLabels();
    int column = 108;
    if (const auto dc = GetDC(window_)) {
        const auto previous = SelectObject(dc, font);
        for (const auto label : {text.size, text.poof, text.language}) {
            SIZE size{};
            GetTextExtentPoint32W(dc, label, lstrlenW(label), &size);
            column = std::max(column, 34 + MulDiv(size.cx, 96, dpi));
        }
        SelectObject(dc, previous);
        ReleaseDC(window_, dc);
    }
    constexpr int right = clientWidth - 20;
    place(sizeLabel_, 20, 12, column - 26, 28);
    place(slider_, column, 14, right - column - 50, 24);
    place(percent_, right - 48, 12, 48, 28);
    place(poofLabel_, 20, 48, column - 26, 28);
    place(languageLabel_, 20, 85, column - 26, 28);
    for (auto combo : {poof_, language_}) {
        const int y = combo == poof_ ? 48 : 85;
        place(combo, column, y, right - column, combo == poof_ ? 132 : 430);
        SendMessageW(combo, CB_SETITEMHEIGHT, 0, px(25));
        SendMessageW(combo, CB_SETITEMHEIGHT, static_cast<WPARAM>(-1), px(23));
        RECT bounds{};
        GetWindowRect(combo, &bounds);
        SetWindowPos(combo, nullptr, px(column), px(y + 14) - (bounds.bottom - bounds.top) / 2,
                     0, 0, SWP_NOZORDER | SWP_NOSIZE | SWP_NOACTIVATE);
    }
    place(startup_, 20, 135, right - 20, 26);
    place(automatically_, 20, 166, right - 20, 26);
    RedrawWindow(window_, nullptr, nullptr, RDW_INVALIDATE | RDW_ALLCHILDREN);
}

void SettingsWindow::RefreshLabels() {
    const auto text = menu_.SettingsLabels();
    std::wstring title(text.menuTitle);
    title.pop_back(); // The tray label ends in a single ellipsis character.
    SetWindowTextW(window_, title.c_str());
    SetWindowTextW(sizeLabel_, text.size);
    SetWindowTextW(poofLabel_, text.poof);
    SetWindowTextW(languageLabel_, text.language);
    SetWindowTextW(startup_, text.startup);
    SetWindowTextW(automatically_, text.automatically);
    SendMessageW(poof_, CB_RESETCONTENT, 0, 0);
    for (const auto mode : text.poofModes) AddChoice(poof_, mode);
    SendMessageW(poof_, CB_SETCURSEL, menu_.SelectedPoofMode(), 0);
}

void SettingsWindow::RefreshSize() {
    const int percent = menu_.CatSize();
    SetWindowTextW(percent_, (std::to_wstring(percent) + L"%").c_str());
    SendMessageW(slider_, TBM_SETPOS, TRUE, percent * cat_size::sliderUnitsPerPercent);
}

void SettingsWindow::RefreshUpdateCheck() {
    if (window_) Check(automatically_, menu_.AutoCheckUpdates());
}

LRESULT CALLBACK SettingsWindow::WindowProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam) {
    if (message == WM_NCCREATE) {
        const auto create = reinterpret_cast<const CREATESTRUCTW*>(lParam);
        const auto self = static_cast<SettingsWindow*>(create->lpCreateParams);
        self->window_ = window;
        SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    }
    const auto self = reinterpret_cast<SettingsWindow*>(GetWindowLongPtrW(window, GWLP_USERDATA));
    return self ? self->OnMessage(message, wParam, lParam) : DefWindowProcW(window, message, wParam, lParam);
}

LRESULT SettingsWindow::OnMessage(UINT message, WPARAM wParam, LPARAM lParam) {
    switch (message) {
    case WM_CREATE:
        background_ = CreateSolidBrush(wardrobe::TextColor(wardrobe::paper));
        if (!background_) return -1;
        if (!CreateControls()) return -1;
        Layout();
        return 0;
    case WM_CTLCOLORSTATIC:
    case WM_CTLCOLORBTN: {
        const auto dc = reinterpret_cast<HDC>(wParam);
        SetTextColor(dc, wardrobe::TextColor(reinterpret_cast<HWND>(lParam) == percent_
                                                ? 0xff68578c : wardrobe::ink));
        SetBkColor(dc, wardrobe::TextColor(wardrobe::paper));
        return reinterpret_cast<LRESULT>(background_);
    }
    case WM_ERASEBKGND:
    case WM_PRINTCLIENT: {
        const auto dc = reinterpret_cast<HDC>(wParam);
        RECT client{};
        GetClientRect(window_, &client);
        FillRect(dc, &client, background_);
        const UINT dpi = GetDpiForWindow(window_);
        const int margin = MulDiv(20, dpi, 96), y = MulDiv(125, dpi, 96);
        RECT line{margin, y, client.right - margin, y + MulDiv(1, dpi, 96)};
        SetDCBrushColor(dc, wardrobe::TextColor(0xffe6e1eb));
        FillRect(dc, &line, static_cast<HBRUSH>(GetStockObject(DC_BRUSH)));
        return TRUE;
    }
    case WM_DPICHANGED: {
        const auto& bounds = *reinterpret_cast<const RECT*>(lParam);
        SetWindowPos(window_, nullptr, bounds.left, bounds.top, bounds.right - bounds.left,
                     bounds.bottom - bounds.top, SWP_NOZORDER | SWP_NOACTIVATE);
        Layout();
        return 0;
    }
    case WM_HSCROLL:
        if (reinterpret_cast<HWND>(lParam) == slider_) {
            const auto raw = static_cast<int>(SendMessageW(slider_, TBM_GETPOS, 0, 0));
            const bool changed = menu_.PreviewCatSize(raw);
            RefreshSize();
            if (changed) sizeChanged_();
            if (LOWORD(wParam) != TB_THUMBTRACK) menu_.SaveCatSize();
        }
        return 0;
    case WM_COMMAND: {
        const auto control = reinterpret_cast<HWND>(lParam);
        if (control == language_ && HIWORD(wParam) == CBN_SELCHANGE) {
            const auto index = SendMessageW(language_, CB_GETCURSEL, 0, 0);
            if (index != CB_ERR && menu_.SetLanguage(static_cast<std::size_t>(index))) {
                RefreshLabels();
                Layout();
                languageChanged_();
            }
        } else if (control == poof_ && HIWORD(wParam) == CBN_SELCHANGE) {
            const auto index = SendMessageW(poof_, CB_GETCURSEL, 0, 0);
            if (index != CB_ERR) menu_.SetPoofMode(static_cast<std::size_t>(index));
        } else if (control == startup_ && HIWORD(wParam) == BN_CLICKED) {
            menu_.SetStartsWithWindows(Checked(startup_));
            Check(startup_, menu_.StartsWithWindows());
        } else if (control == automatically_ && HIWORD(wParam) == BN_CLICKED) {
            const bool enabled = Checked(automatically_);
            menu_.SetAutoCheckUpdates(enabled);
            if (enabled) autoCheckEnabled_();
        } else if (!control && LOWORD(wParam) == IDCANCEL) {
            SendMessageW(window_, WM_CLOSE, 0, 0);
        }
        return 0;
    }
    case WM_CLOSE:
        if (GetForegroundWindow() == window_ && IsWindow(returnTo_)) SetForegroundWindow(returnTo_);
        DestroyWindow(window_);
        return 0;
    case WM_DESTROY:
        menu_.SaveCatSize();
        return 0;
    case WM_NCDESTROY: {
        const HWND window = std::exchange(window_, nullptr);
        if (background_) DeleteObject(std::exchange(background_, nullptr));
        if (font_) DeleteObject(std::exchange(font_, nullptr));
        return DefWindowProcW(window, message, wParam, lParam);
    }
    }
    return DefWindowProcW(window_, message, wParam, lParam);
}
