#include "skin_window.h"
#include "clipboard.h"
#include "file_drop.h"

#include "skin_window_art.h"
#include "skin_resources.h"

#include <commctrl.h>
#include <commdlg.h>
#include <shellapi.h>
#include <winrt/base.h>

#include <algorithm>
#include <cwchar>

namespace {

constexpr wchar_t skinWindowClass[] = L"MeltyCat.SkinWindow";
constexpr DWORD windowStyle = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_CLIPCHILDREN;
constexpr int windowWidth = wardrobe::width;
constexpr int windowHeight = wardrobe::height;
constexpr UINT_PTR statusTimer = 1;
enum Control { Choose = 101, Paste, Guide, SkinList, Remove, SkinsPage, CatTab, ShelfTab, Previous, Next };

LRESULT CALLBACK ButtonProc(HWND button, UINT message, WPARAM w, LPARAM l, UINT_PTR, DWORD_PTR) {
    if (message == WM_SETCURSOR) {
        SetCursor(LoadCursorW(nullptr, IDC_HAND));
        return TRUE;
    }
    if (message == WM_MOUSEMOVE || message == WM_MOUSELEAVE) {
        TRACKMOUSEEVENT event{sizeof(event), TME_QUERY, button};
        TrackMouseEvent(&event);
        if (message == WM_MOUSELEAVE || !(event.dwFlags & TME_LEAVE)) {
            if (message == WM_MOUSEMOVE) {
                event = {sizeof(event), TME_LEAVE, button};
                TrackMouseEvent(&event);
            }
            InvalidateRect(button, nullptr, FALSE);
        }
    }
    return DefSubclassProc(button, message, w, l);
}

// Draw to a backing bitmap to avoid flashing on hover and tab changes.
struct Canvas {
    HDC target, dc;
    HBITMAP image;
    HGDIOBJ old;
    int w, h;
    Canvas(HDC dest, RECT bounds) : target(dest), dc(CreateCompatibleDC(dest)),
        w(bounds.right - bounds.left), h(bounds.bottom - bounds.top) {
        image = CreateCompatibleBitmap(target, w, h);
        old = SelectObject(dc, image);
    }
    ~Canvas() {
        BitBlt(target, 0, 0, w, h, dc, 0, 0, SRCCOPY);
        SelectObject(dc, old);
        DeleteObject(image);
        DeleteDC(dc);
    }
};

} // namespace

SkinWindow::SkinWindow(SkinLibrary& library, TrayMenu& menu, std::function<void()> changed)
    : library_(library), menu_(menu), changed_(std::move(changed)) {}

SkinWindow::~SkinWindow() {
    if (window_) DestroyWindow(window_);
}

void SkinWindow::Show(const std::filesystem::path& file, bool perchTab) {
    perchTab_ = perchTab;
    if (!window_) {
        const HINSTANCE instance = GetModuleHandleW(nullptr);
        const auto loadIcon = [instance](int widthMetric, int heightMetric) {
            return static_cast<HICON>(LoadImageW(instance, MAKEINTRESOURCEW(ID_APP_ICON), IMAGE_ICON,
                                                GetSystemMetrics(widthMetric), GetSystemMetrics(heightMetric),
                                                LR_SHARED));
        };
        const WNDCLASSEXW type{sizeof(WNDCLASSEXW), 0, WindowProc, 0, 0, instance,
                               loadIcon(SM_CXICON, SM_CYICON), LoadCursorW(nullptr, IDC_ARROW),
                               GetSysColorBrush(COLOR_WINDOW), nullptr, skinWindowClass,
                               loadIcon(SM_CXSMICON, SM_CYSMICON)};
        if (!RegisterClassExW(&type) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return;

        POINT cursor{};
        GetCursorPos(&cursor);
        MONITORINFO monitor{sizeof(monitor)};
        GetMonitorInfoW(MonitorFromPoint(cursor, MONITOR_DEFAULTTOPRIMARY), &monitor);
        window_ = CreateWindowExW(WS_EX_CONTROLPARENT, skinWindowClass, menu_.Text().title, windowStyle,
                                  cursor.x, cursor.y, windowWidth, windowHeight,
                                  nullptr, nullptr, instance, this);
        if (!window_) return;
        ole_ = SUCCEEDED(OleInitialize(nullptr));
        if (ole_) {
            dropRegistered_ = file_drop::Register(window_, IsSkinFile, [this](std::filesystem::path path) {
                pendingDrop_ = std::move(path);
                PostMessageW(window_, file_drop::importDropMessage, 0, 0);
            });
        }
        if (!dropRegistered_) DragAcceptFiles(window_, TRUE);
        const UINT dpi = GetDpiForWindow(window_);
        RECT bounds{0, 0, MulDiv(windowWidth, dpi, 96), MulDiv(windowHeight, dpi, 96)};
        AdjustWindowRectExForDpi(&bounds, windowStyle, FALSE, WS_EX_CONTROLPARENT, dpi);
        const LONG w = bounds.right - bounds.left, h = bounds.bottom - bounds.top;
        const RECT& work = monitor.rcWork;
        SetWindowPos(window_, nullptr, work.left + std::max(0L, (work.right - work.left - w) / 2),
                     work.top + std::max(0L, (work.bottom - work.top - h) / 2), w, h,
                     SWP_NOZORDER | SWP_NOACTIVATE);
    }
    Refresh();
    Status(L"");
    ShowWindow(window_, SW_SHOW);
    SetForegroundWindow(window_);
    if (!file.empty()) ImportFile(file);
}

void SkinWindow::Refresh() {
    if (!window_) return;
    const auto& text = menu_.Text();
    const auto& shelf = menu_.PerchLabels();
    SetWindowTextW(catTab_, shelf.cat);
    SetWindowTextW(shelfTab_, shelf.title);
    // Reserve the footer until the perch gallery has a published URL.
    EnableWindow(skinsPage_, !perchTab_);
    std::wstring title = perchTab_ ? shelf.change : text.title;
    if (!title.empty() && title.back() == L'…') title.pop_back();
    SetWindowTextW(window_, title.c_str());
    SetWindowTextW(choose_, text.chooseFile);
    SetWindowTextW(paste_, text.paste);
    SetWindowTextW(guide_, text.copyGuide);
    SetWindowTextW(skinsPage_, perchTab_ ? shelf.pageSoon : text.skinsPage);
    SetWindowTextW(remove_, text.remove);

    choices_.clear();
    const auto populate = [&](const auto& library) {
        size_t index = 0;
        for (const auto& item : library.Builtins()) {
            const auto name = perchTab_ ? shelf.names[index] : menu_.SkinLabel(item.id);
            choices_.push_back({item.id, name, false});
            ++index;
        }
        for (const auto& item : library.CustomSkins()) choices_.push_back({item.id, item.skin->name, true});
    };
    if (perchTab_) populate(menu_.perches);
    else populate(library_);
    const auto& id = perchTab_ ? menu_.PerchId() : menu_.SkinId();
    current_ = 0;
    for (size_t i = 0; i < choices_.size(); ++i)
        if (choices_[i].id == id) current_ = i;
    SetWindowTextW(list_, choices_[current_].title.c_str());
    SetWindowTextW(previous_, choices_[(current_ + choices_.size() - 1) % choices_.size()].title.c_str());
    SetWindowTextW(next_, choices_[(current_ + 1) % choices_.size()].title.c_str());
    ShowWindow(remove_, choices_[current_].imported ? SW_SHOW : SW_HIDE);
    Layout();
    RedrawWindow(window_, nullptr, nullptr, RDW_INVALIDATE | RDW_ALLCHILDREN);
}

void SkinWindow::Select(size_t index) {
    if (index == current_ || index >= choices_.size()) return;
    const auto& id = choices_[index].id;
    if (perchTab_ ? menu_.SetPerch(id) : menu_.SetSkin(id)) {
        if (!perchTab_) changed_();
        Status(L"");
        Refresh();
    }
}

void SkinWindow::Browse(int step) {
    const auto count = choices_.size();
    if (count) Select((current_ + (step > 0 ? 1 : count - 1)) % count);
}

void SkinWindow::ShowChoices() {
    const auto popup = CreatePopupMenu();
    if (!popup) return;
    for (size_t i = 0; i < choices_.size(); ++i) {
        if (i && choices_[i].imported && !choices_[i-1].imported) AppendMenuW(popup, MF_SEPARATOR, 0, nullptr);
        std::wstring label;
        for (auto c : choices_[i].title) {
            if (c == L'&') label += c;
            label += c;
        }
        AppendMenuW(popup, current_ == i ? MF_CHECKED : MF_STRING, i + 1, label.c_str());
    }
    RECT bounds{};
    GetWindowRect(list_, &bounds);
    const auto pick = menu_.Track(window_, popup, {(bounds.left + bounds.right) / 2, bounds.bottom},
                                  TrayMenu::Popup::Choices);
    if (pick) Select(static_cast<size_t>(pick - 1));
}

bool SkinWindow::HandleKey(MSG& message) {
    if (!window_ || !IsWindowVisible(window_) ||
        (message.hwnd != window_ && !IsChild(window_, message.hwnd))) return false;
    if (message.message == WM_KEYDOWN && message.wParam == 'V' && GetKeyState(VK_CONTROL) < 0) {
        Paste();
        return true;
    }
    if (message.message == WM_KEYDOWN) {
        if (message.wParam == VK_ESCAPE) { ShowWindow(window_, SW_HIDE); return true; }
        if (message.wParam == VK_LEFT || message.wParam == VK_RIGHT) {
            Browse(message.wParam == VK_LEFT ? -1 : 1);
            return true;
        }
    }
    return IsDialogMessageW(window_, &message) != FALSE;
}

void SkinWindow::Layout() {
    const auto dpi = GetDpiForWindow(window_);
    const auto px = [dpi](int v) { return MulDiv(v, dpi, 96); };
    const auto place = [&](HWND control, int x, int y, int w, int h) {
        MoveWindow(control, px(x), px(y), px(x+w)-px(x), px(y+h)-px(y), FALSE);
    };
    using namespace wardrobe;
    place(catTab_, width/2 - tabWidth, 12, tabWidth, tabHeight);
    place(shelfTab_, width/2, 12, tabWidth, tabHeight);
    const int arrowY = ArrowY(perchTab_);
    const int offset = perchTab_ ? perchExtra : 0;
    place(previous_, arrowLeft, arrowY, arrowSize, arrowSize);
    place(next_, arrowRight, arrowY, arrowSize, arrowSize);
    const bool custom = !choices_.empty() && choices_[current_].imported;
    place(list_, custom ? 112 : 82, 265 + offset, custom ? 240 : 300, 34);
    place(remove_, 354, 266 + offset, 94, 32);
    const int y = perchTab_ ? 376 : 361;
    place(choose_, 16, y, 148, 36);
    place(paste_, 172, y, 100, 36);
    place(guide_, 280, y, 168, 36);
    place(skinsPage_, 16, perchTab_ ? 413 : 403, 432, perchTab_ ? 23 : 28);
}

void SkinWindow::Paint(HDC dc) {
    using namespace wardrobe;
    RECT client{};
    GetClientRect(window_, &client);
    Canvas canvas(dc, client);
    const auto dpi = GetDpiForWindow(window_);
    const auto px = [dpi](int v) { return MulDiv(v, dpi, 96); };
    const int zoneTop = dropTop + (perchTab_ ? perchExtra : 0);
    const int dropBottom = zoneTop + 47;
    {
        Graphics g(canvas.dc);
        g.Clear(Color(paper));
        g.SetSmoothingMode(SmoothingModeAntiAlias);
        g.ScaleTransform(dpi/96.f, dpi/96.f);
        Round(g, lilac, (width-tabsW)/2, 9, tabsW, tabsH, tabsH/2);
        Scene(g, *menu_.ActiveSkin(), perchTab_ ? menu_.ActivePerch() : nullptr);
        GraphicsPath zone;
        RoundedPath(zone, 17, float(zoneTop), width - 34, float(dropBottom - zoneTop), 12);
        SolidBrush fill(Color(dragOver_ ? 0xffeee8ff : 0xfffaf9ff));
        g.FillPath(&fill, &zone);
        Pen outline(Color(dragOver_ ? 0xff8164c7 : 0xffc7bfdb), dragOver_ ? 2.f : 1.f);
        outline.SetDashStyle(DashStyleDash);
        outline.SetDashCap(DashCapRound);
        g.DrawPath(&outline, &zone);
        if (status_.empty() || dragOver_)
            Symbol(g, Icon::Drop, dragOver_ ? 0xff6747b1 : 0xff86799f, 39, (zoneTop + dropBottom)/2.f);
    }
    const bool hintVisible = status_.empty() || dragOver_;
    const auto text = hintVisible ? (perchTab_ ? menu_.PerchLabels().drop : menu_.Text().dropHint) : status_.c_str();
    RECT hint{px(hintVisible ? 52 : 24), px(zoneTop + 1), px(width - (hintVisible ? 42 : 24)), px(dropBottom - 1)};
    const auto flags = DT_CENTER | DT_WORDBREAK | DT_NOPREFIX;
    LabelFont font(canvas.dc, Typeface(menu_.Language()), px(12), FW_NORMAL);
    SetTextColor(canvas.dc, TextColor(dragOver_ ? 0xff563997 : error_ ? 0xffb13141 : hintVisible ? muted : ink));
    auto measured = hint;
    DrawTextW(canvas.dc, text, -1, &measured, flags | DT_CALCRECT);
    hint.top += std::max(0L, (hint.bottom - measured.bottom) / 2);
    DrawTextW(canvas.dc, text, -1, &hint, flags | DT_END_ELLIPSIS);
}

void SkinWindow::DrawControl(const DRAWITEMSTRUCT& item) {
    using namespace wardrobe;
    Canvas canvas(item.hDC, item.rcItem);
    const auto dpi = GetDpiForWindow(window_);
    const float scale = dpi / 96.f;
    const float w = canvas.w / scale, h = canvas.h / scale;
    const auto id = item.CtlID;
    const bool tab = id == CatTab || id == ShelfTab;
    const bool arrow = id == Previous || id == Next;
    const bool selected = tab && (perchTab_ == (id == ShelfTab));
    const bool pressed = (item.itemState & ODS_SELECTED) != 0;
    POINT cursor{};
    GetCursorPos(&cursor);
    ScreenToClient(item.hwndItem, &cursor);
    const bool hot = PtInRect(&item.rcItem, cursor) != FALSE;
    const auto icon = id == CatTab ? Icon::Cat : id == ShelfTab ? Icon::Shelf :
                      id == Choose ? Icon::Folder : id == Control::Paste ? Icon::Clipboard :
                      id == Guide ? Icon::Sparkles : id == Previous ? Icon::Back :
                      id == Next ? Icon::Forward : id == SkinList ? Icon::Down :
                      id == Remove ? Icon::Trash : Icon::External;
    const bool trailing = id == SkinList || id == SkinsPage;
    const bool comingSoon = id == SkinsPage && perchTab_;
    const ARGB color = comingSoon ? muted : id == Remove ? 0xffa74350 : id == SkinsPage ? (hot ? ink : 0xff68578c)
                                      : tab && !selected && !hot ? muted : ink;
    const int size = id == SkinList ? 16 : id == SkinsPage || id == Remove ? 12 : 13;
    const auto face = Typeface(menu_.Language());
    const std::wstring label = [&] {
        std::wstring text(GetWindowTextLengthW(item.hwndItem)+1, L'\0');
        text.resize(GetWindowTextW(item.hwndItem, text.data(), static_cast<int>(text.size())));
        if (id == Choose && !text.empty() && text.back() == L'…') text.pop_back();
        return text;
    }();
    // Keep the whole translated action readable. Long labels get the
    // icon's space first, then a smaller type size if necessary.
    SIZE extent{};
    const int weight = selected || id == Choose || id == SkinList ? FW_SEMIBOLD : FW_NORMAL;
    std::optional<LabelFont> font;
    bool showIcon = !comingSoon;
    for (int points = size; points >= 11; --points) {
        font.emplace(canvas.dc, face, MulDiv(points, dpi, 96), weight);
        GetTextExtentPoint32W(canvas.dc, label.c_str(), static_cast<int>(label.size()), &extent);
        if (arrow || id == SkinList || extent.cx <= (w - 44) * scale) break;
        showIcon = false;
        if (extent.cx <= (w - 18) * scale) break;
    }
    const float padding = showIcon ? 26.f : 0.f;
    const float textWidth = std::min(extent.cx / scale, w - padding - 18);
    const float start = (w - textWidth - padding) / 2;
    const float center = h / 2 + (pressed ? 1.f : 0.f);
    {
        Graphics g(canvas.dc);
        g.SetSmoothingMode(SmoothingModeAntiAlias);
        g.Clear(Color(paper));
        g.ScaleTransform(scale, scale);
        if (arrow) {
            const auto saved = g.Save();
            g.TranslateTransform(-float(id == Previous ? arrowLeft : arrowRight), -float(ArrowY(perchTab_)));
            Sky(g, perchTab_);
            g.Restore(saved);
            Dot(g, pressed ? lilac : hot ? white : 0xcaffffff, w / 2, h / 2, 16);
        } else if (tab) {
            Round(g, lilac, -float(tabPad + (id == CatTab ? 0 : tabWidth)), -tabPad, tabsW, tabsH, tabsH/2);
            if (selected) Round(g, ink, 0, 0, w, h, h/2);
            else if (hot) Round(g, 0x80ffffff, 1, 1, w-2, h-2, h/2-1);
        } else if (id == Choose) {
            Round(g, pressed ? 0xffedb72d : hot ? 0xffffdf83 : yellow, 0, 0, w, h, h / 2);
        } else if (id == Guide || id == Control::Paste) {
            Round(g, pressed ? lilac : hot ? 0xfff7f5ff : white, 1, 1, w-2, h-2, h/2-1, 0xffdad6e2);
        } else if (hot && id != SkinsPage) {
            Round(g, id == Remove ? 0xffffeff1 : lilac, 0, 0, w, h, h/2);
        }
        if (showIcon) Symbol(g, icon, selected ? white : color,
                             arrow ? w/2 : trailing ? start + textWidth + 16 : start + 10, center);
        if ((item.itemState & (ODS_FOCUS | ODS_NOFOCUSRECT)) == ODS_FOCUS &&
            !(SendMessageW(window_, WM_QUERYUISTATE, 0, 0) & UISF_HIDEFOCUS))
            Round(g, 0, 2, 2, w-4, h-4, h/2-2, selected ? yellow : 0xff8b78cc);
    }
    if (arrow) return;
    const LONG left = std::lround((trailing ? start : start + padding)*scale);
    RECT rect{left, pressed ? 1L : 0L, left + std::lround(textWidth*scale) + 1, canvas.h};
    SetTextColor(canvas.dc, TextColor(selected ? white : color));
    DrawTextW(canvas.dc, label.c_str(), -1, &rect, DT_SINGLELINE | DT_VCENTER | DT_NOPREFIX | DT_END_ELLIPSIS);
}

void SkinWindow::Status(std::wstring_view text, bool error) {
    error_ = error;
    status_ = text;
    KillTimer(window_, statusTimer);
    if (!text.empty()) SetTimer(window_, statusTimer, error ? 12000 : 7000, nullptr);
    InvalidateRect(window_, nullptr, FALSE);
}

void SkinWindow::ChooseFile() {
    std::wstring path(32768, L'\0');
    OPENFILENAMEW dialog{sizeof(dialog)};
    dialog.hwndOwner = window_;
    dialog.lpstrFilter = L"meltycat (*.meltycat, *.meltyperch, *.json)\0*.meltycat;*.meltyperch;*.json\0\0";
    dialog.lpstrFile = path.data();
    dialog.nMaxFile = static_cast<DWORD>(path.size());
    dialog.lpstrDefExt = perchTab_ ? L"meltyperch" : L"meltycat";
    dialog.lpstrTitle = menu_.Text().chooseFile;
    dialog.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR | OFN_EXPLORER;
    if (GetOpenFileNameW(&dialog)) ImportFile(path.c_str());
}

void SkinWindow::ImportFile(const std::filesystem::path& path) {
    std::wstring error;
    if (IsSkinFile(path)) {
        if (const auto data = ReadSkinFile(path, error)) return ImportText(*data);
    } else error = L"expected a .meltycat, .meltyperch or .json file";
    Status(std::wstring(menu_.Text().importFailed) + L": " + error, true);
}

void SkinWindow::ImportText(std::string_view text) {
    std::wstring error;
    const auto importArt = [&](auto& library, bool shelf) {
        const auto skin = library.Import(text, error);
        if (!skin) {
            if (cat::IsAccessoryItem(text)) Status(menu_.Text().accessoryFile);
            else Status(std::wstring(menu_.Text().importFailed) + L": " + error, true);
            return;
        }
        perchTab_ = shelf;
        if (shelf) menu_.SetPerch(skin->id);
        else menu_.SetSkin(skin->id);
        changed_();
        Refresh();
        Status(std::wstring(menu_.Text().imported) + L": " + skin->skin->name);
    };
    if (cat::IsPerch(text)) importArt(menu_.perches, true);
    else importArt(library_, false);
}

void SkinWindow::Paste() {
    if (!OpenClipboard(window_)) return;
    std::wstring text;
    bool tooLarge = false;
    std::filesystem::path file;
    if (const auto data = GetClipboardData(CF_HDROP)) {
        file = file_drop::DroppedFile(static_cast<HDROP>(data));
    } else if (const auto unicode = GetClipboardData(CF_UNICODETEXT)) {
        if (const auto value = static_cast<const wchar_t*>(GlobalLock(unicode))) {
            const auto size = std::min(GlobalSize(unicode) / sizeof(wchar_t), cat::maxSkinBytes + 1);
            if (const auto end = std::wmemchr(value, L'\0', size)) text.assign(value, end);
            else tooLarge = true;
            GlobalUnlock(unicode);
        }
    }
    CloseClipboard();
    if (!file.empty()) {
        ImportFile(file);
    } else if (!text.empty()) {
        try {
            ImportText(winrt::to_string(text));
        } catch (const winrt::hresult_error&) {
            Status(menu_.Text().importFailed, true);
        }
    } else if (tooLarge) {
        Status(std::wstring(menu_.Text().importFailed) + L": file is larger than 512 KB", true);
    }
}

void SkinWindow::CopyGuide() {
    if (CopyPlainText(window_, perchTab_ ? PerchLibrary::Guide() : SkinLibrary::Guide()))
        Status(perchTab_ ? menu_.PerchLabels().copied : menu_.Text().guideCopied);
}

void SkinWindow::DeleteSelected() {
    if (current_ >= choices_.size() || !choices_[current_].imported) return;
    const auto& selected = choices_[current_].id;
    if (perchTab_) {
        if (!menu_.perches.Delete(selected)) return;
        if (selected == menu_.PerchId()) menu_.SetPerch("maple", false);
    } else {
        if (!library_.Delete(selected)) return;
        if (selected == menu_.SkinId() && menu_.SetSkin("black")) changed_();
    }
    SetFocus(list_);
    Refresh();
    Status(L"");
}

LRESULT CALLBACK SkinWindow::WindowProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam) {
    if (message == WM_NCCREATE) {
        const auto create = reinterpret_cast<const CREATESTRUCTW*>(lParam);
        const auto self = static_cast<SkinWindow*>(create->lpCreateParams);
        self->window_ = window;
        SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    }
    const auto self = reinterpret_cast<SkinWindow*>(GetWindowLongPtrW(window, GWLP_USERDATA));
    if (!self) return DefWindowProcW(window, message, wParam, lParam);
    if (message == WM_NCDESTROY) {
        self->window_ = nullptr;
        return DefWindowProcW(window, message, wParam, lParam);
    }
    return self->OnMessage(message, wParam, lParam);
}

LRESULT SkinWindow::OnMessage(UINT message, WPARAM wParam, LPARAM lParam) {
    switch (message) {
    case WM_CREATE: {
        const auto button = [&](int id) {
            const auto child = CreateWindowExW(0, L"BUTTON", L"", WS_CHILD | WS_VISIBLE | WS_TABSTOP | BS_OWNERDRAW,
                0, 0, 0, 0, window_, reinterpret_cast<HMENU>(static_cast<INT_PTR>(id)), GetModuleHandleW(nullptr), nullptr);
            if (child) SetWindowSubclass(child, ButtonProc, 1, 0);
            return child;
        };
        catTab_ = button(CatTab);
        shelfTab_ = button(ShelfTab);
        previous_ = button(Previous);
        list_ = button(SkinList);
        next_ = button(Next);
        remove_ = button(Remove);
        choose_ = button(Choose);
        paste_ = button(Control::Paste);
        guide_ = button(Guide);
        skinsPage_ = button(SkinsPage);
        if (!catTab_ || !shelfTab_ || !previous_ || !next_ || !list_ || !choose_ || !paste_ ||
            !guide_ || !skinsPage_ || !remove_) return -1;
        Layout();
        return 0;
    }
    case WM_DPICHANGED: {
        const auto rect = reinterpret_cast<const RECT*>(lParam);
        SetWindowPos(window_, nullptr, rect->left, rect->top, rect->right - rect->left,
                     rect->bottom - rect->top, SWP_NOZORDER | SWP_NOACTIVATE);
        Layout();
        RedrawWindow(window_, nullptr, nullptr, RDW_INVALIDATE | RDW_ALLCHILDREN);
        return 0;
    }
    case WM_ERASEBKGND: return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps{};
        Paint(BeginPaint(window_, &ps));
        EndPaint(window_, &ps);
        return 0;
    }
    case WM_PRINTCLIENT: Paint(reinterpret_cast<HDC>(wParam)); return 0;
    case WM_DRAWITEM: DrawControl(*reinterpret_cast<DRAWITEMSTRUCT*>(lParam)); return TRUE;
    case WM_TIMER:
        if (wParam == statusTimer) Status(L"");
        return 0;
    case file_drop::overDropMessage:
        if (dragOver_ != (wParam != 0)) {
            dragOver_ = wParam != 0;
            RedrawWindow(window_, nullptr, nullptr, RDW_INVALIDATE | RDW_UPDATENOW);
        }
        return 0;
    case file_drop::importDropMessage: {
        const auto path = std::exchange(pendingDrop_, {});
        if (!path.empty()) ImportFile(path);
        return 0;
    }
    case WM_DESTROY:
        if (dropRegistered_) RevokeDragDrop(window_);
        if (ole_) OleUninitialize();
        dropRegistered_ = ole_ = dragOver_ = false;
        pendingDrop_.clear();
        return 0;
    case WM_DROPFILES: {
        const auto drop = reinterpret_cast<HDROP>(wParam);
        const auto path = file_drop::DroppedFile(drop);
        DragFinish(drop);
        ImportFile(path);
        return 0;
    }
    case WM_COMMAND:
        switch (LOWORD(wParam)) {
        case CatTab:
        case ShelfTab:
            perchTab_ = LOWORD(wParam) == ShelfTab;
            Refresh();
            Status(L"");
            return 0;
        case Choose: ChooseFile(); return 0;
        case Control::Paste: Paste(); return 0;
        case Guide: CopyGuide(); return 0;
        case Remove: DeleteSelected(); return 0;
        case Previous: Browse(-1); return 0;
        case Next: Browse(1); return 0;
        case SkinList: ShowChoices(); return 0;
        case SkinsPage: {
            if (perchTab_) return 0;
            const auto language = menu_.Language();
            const auto url = language == L"zh-CN" || language == L"zh-TW"
                ? L"https://meltycat.app/zh/skins/" : L"https://meltycat.app/skins/";
            ShellExecuteW(window_, L"open", url, nullptr, nullptr, SW_SHOWNORMAL);
            return 0;
        }
        }
        break;
    case WM_CLOSE:
        ShowWindow(window_, SW_HIDE);
        return 0;
    }
    return DefWindowProcW(window_, message, wParam, lParam);
}

