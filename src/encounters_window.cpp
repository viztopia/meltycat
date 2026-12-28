#include "cardboard_renderer.h"
#include "encounters_window.h"
#include "clipboard.h"
#include "file_drop.h"
#include "skin_resources.h"
#include "skin_window_art.h"

#include <commctrl.h>
#include <commdlg.h>
#include <ole2.h>
#include <shellapi.h>
#include <windowsx.h>
#include <winrt/base.h>

#include <algorithm>
#include <utility>

#include <initguid.h>
#include <oleacc.h>

namespace {

constexpr wchar_t windowClass[] = L"MeltyCat.Encounters";
constexpr wchar_t listClass[] = L"MeltyCat.EncounterList";
constexpr UINT_PTR statusTimer = 1, copyTimer = 2;
constexpr UINT copiedDurationMs = 2000;
using file_drop::overDropMessage;
using file_drop::importDropMessage;
constexpr int chooseId = 301, pasteId = 302;
constexpr UINT_PTR messageTimer = 3;
constexpr DWORD windowStyle = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_THICKFRAME | WS_CLIPCHILDREN;
constexpr UINT wrap = DT_WORDBREAK | DT_NOPREFIX;
constexpr UINT single = DT_SINGLELINE | DT_VCENTER | DT_NOPREFIX | DT_END_ELLIPSIS;

std::wstring Caption(HWND control) {
    std::wstring text(GetWindowTextLengthW(control)+1, L'\0');
    text.resize(GetWindowTextW(control, text.data(), static_cast<int>(text.size())));
    return text;
}

struct Labels {
    const wchar_t *intro, *builtIn, *trash, *tryPlay, *remove, *removeConfirm, *removed,
                  *update, *cancel, *updateConfirm, *imported, *refused, *dropHint;
};
constexpr Labels english{
    L"Little things that happen to your cat on the desktop. Each can be switched on or off.",
    L"Built in", L"When you move a file to the Recycle Bin", L"Try", L"Remove", L"Remove “{name}”?",
    L"Removed “{name}”", L"Update", L"Cancel", L"Update “{name}” to {version}?", L"Imported “{name}”",
    L"Couldn't import", L"Drop an encounter file here, or paste its text"
};
constexpr Labels chinese{
    L"小猫在桌面上会遇到的小事。每件可以单独开关。", L"内置", L"把文件移到回收站时", L"试一下", L"卸载",
    L"卸载「{name}」？", L"已卸载「{name}」", L"更新", L"取消", L"用 {version} 更新「{name}」？",
    L"已导入「{name}」", L"无法导入", L"把际遇文件拖到这里，或粘贴它的内容"
};

const Labels& Text(const TrayMenu& menu) { return menu.Language() == L"zh-CN" ? chinese : english; }

std::wstring Substitute(std::wstring text, std::wstring_view key, std::wstring_view value) {
    if (const auto at = text.find(key); at != text.npos) text.replace(at, key.size(), value);
    return text;
}

std::wstring_view ToolName(std::wstring_view source) {
    if (source == L"claude-code") return L"Claude Code";
    if (source == L"codex") return L"Codex";
    return source;
}

std::wstring GuestText(const EncountersText& text, const encounters::VisitStatus& status) {
    using Kind = encounters::VisitStatus::Kind;
    switch (status.kind) {
    case Kind::Off: return text.off;
    case Kind::IdleGuest: return text.idleGuest;
    case Kind::SignalGuest: return Substitute(text.signalGuest, L"{tool}", ToolName(status.guestSource));
    case Kind::On: return text.on;
    }
    return {};
}

std::wstring SignalText(const EncountersText& text, const encounters::VisitStatus& status) {
    if (status.lastSignalSource.empty()) return text.noSignal;
    const auto minutes = status.lastSignalAge.count();
    const auto when = minutes == 0 ? text.justNow : Substitute(text.minutesAgo, L"{n}", std::to_wstring(minutes));
    return Substitute(Substitute(text.lastSignal, L"{tool}", ToolName(status.lastSignalSource)), L"{when}", when);
}

struct ChildPlacement {
    HWND window;
    int x, y, width, height;
};

void SetChildPositions(const std::vector<ChildPlacement>& controls) {
    constexpr UINT flags = SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOREDRAW | SWP_NOCOPYBITS;
    if (controls.empty()) return;
    auto batch = BeginDeferWindowPos(static_cast<int>(controls.size()));
    for (const auto& control : controls) {
        if (!batch) break;
        batch = DeferWindowPos(batch, control.window, nullptr, control.x, control.y,
                               control.width, control.height, flags);
    }
    if (batch && EndDeferWindowPos(batch)) return;
    for (const auto& control : controls) {
        SetWindowPos(control.window, nullptr, control.x, control.y, control.width, control.height, flags);
    }
}

void PaintIcon(const DRAWITEMSTRUCT& item, const encounters::EncounterFile& entry) {
    const auto& rect = item.rcItem;
    FillRect(item.hDC, &rect, GetSysColorBrush(COLOR_WINDOW));
    const auto width = static_cast<float>(rect.right - rect.left);
    const auto height = static_cast<float>(rect.bottom - rect.top);
    Gdiplus::Graphics graphics(item.hDC);
    graphics.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
    const float unit = width / 68.f;
    Gdiplus::GraphicsPath tile;
    wardrobe::RoundedPath(tile, 0, 0, width, height, 12 * unit);
    Gdiplus::LinearGradientBrush sky(Gdiplus::PointF(0,-1), Gdiplus::PointF(0,height+1),
                                    Gdiplus::Color(0xffe3dffd), Gdiplus::Color(0xffffe6d2));
    graphics.FillPath(&sky, &tile);
    graphics.SetClip(&tile);
    graphics.TranslateTransform(rect.left + width / 2, rect.top + height / 2);
    if (entry.crab) {
        const float scale = unit * 1.45f;
        graphics.ScaleTransform(scale, scale);
        graphics.TranslateTransform(-15, -9);
        encounters::DrawCrabIcon(graphics);
    } else if (entry.metadata.id == L"cardboard") {
        cardboard::Visit visit;
        visit.Advance(1);
        auto scene = visit.Frame();
        scene.box.x = 0;
        const float scale = unit * .58f;
        graphics.ScaleTransform(scale, scale);
        graphics.TranslateTransform(0, -54);
        cardboard::DrawBack(graphics, scene);
        cardboard::DrawFront(graphics, scene);
    } else if (const auto& asset = entry.scripted->asset) {
        const float scale = unit * std::min(2.f, 36.f / std::max(asset->width, asset->height));
        graphics.ScaleTransform(scale, scale);
        encounters::DrawVectorAsset(graphics, *asset, {0, 0, 1});
    } else {
        graphics.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
        Gdiplus::SolidBrush brush(Gdiplus::Color(160, 119, 106, 96));
        const auto diameter = std::min(width, height) / 3;
        graphics.FillEllipse(&brush, -diameter / 2, -diameter / 2, diameter, diameter);
    }
}

LRESULT CALLBACK SwitchProc(HWND, UINT, WPARAM, LPARAM, UINT_PTR, DWORD_PTR);

bool Confirm(HWND owner, const wchar_t* title, const std::wstring& prompt,
             const wchar_t* accept, const wchar_t* cancel) {
    const TASKDIALOG_BUTTON buttons[]{{IDOK, accept}, {IDCANCEL, cancel}};
    TASKDIALOGCONFIG dialog{};
    dialog.cbSize = sizeof(dialog);
    dialog.hwndParent = owner;
    dialog.dwFlags = TDF_ALLOW_DIALOG_CANCELLATION;
    dialog.pszWindowTitle = title;
    dialog.pszMainInstruction = prompt.c_str();
    dialog.cButtons = static_cast<UINT>(std::size(buttons));
    dialog.pButtons = buttons;
    dialog.nDefaultButton = IDCANCEL;
    int selected = IDCANCEL;
    return SUCCEEDED(TaskDialogIndirect(&dialog, &selected, nullptr, nullptr)) && selected == IDOK;
}

} // namespace

EncountersWindow::EncountersWindow(TrayMenu& menu, const encounters::Runtime& runtime, encounters::Library& library,
                                   std::function<void()> changed, std::function<void(std::wstring_view)> cancel,
                                   std::function<void(encounters::InstalledEncounter)> tryPlay)
    : menu_(menu), runtime_(runtime), library_(library), changed_(std::move(changed)), cancel_(std::move(cancel)),
      tryPlay_(std::move(tryPlay)) {}

EncountersWindow::~EncountersWindow() {
    if (window_) DestroyWindow(window_);
}

void EncountersWindow::Show(const std::filesystem::path& file) {
    if (confirming_) return;
    if (!window_) {
        returnTo_ = GetForegroundWindow();
        const auto instance = GetModuleHandleW(nullptr);
        const WNDCLASSW type{0, WindowProc, 0, 0, instance, nullptr, LoadCursorW(nullptr, IDC_ARROW),
                             nullptr, nullptr, windowClass};
        RegisterClassW(&type);
        const auto monitor = MonitorFromWindow(returnTo_, MONITOR_DEFAULTTONEAREST);
        MONITORINFO info{sizeof(info)};
        if (!GetMonitorInfoW(monitor, &info)) return;
        const auto& work = info.rcWork;
        UINT dpi = returnTo_ ? GetDpiForWindow(returnTo_) : GetDpiForSystem();
        if (!dpi) dpi = 96;
        const auto width = std::min(work.right - work.left, static_cast<LONG>(MulDiv(464, dpi, 96)));
        const auto height = std::min(work.bottom - work.top, static_cast<LONG>(MulDiv(460, dpi, 96)));
        CreateWindowExW(WS_EX_CONTROLPARENT, windowClass, menu_.EncountersLabels().title,
                        windowStyle,
                        work.left + (work.right - work.left - width) / 2,
                        work.top + (work.bottom - work.top - height) / 2, width, height,
                        nullptr, nullptr, instance, this);
        if (!window_) return;
        ole_ = SUCCEEDED(OleInitialize(nullptr));
        if (ole_) {
            dropRegistered_ = file_drop::Register(window_, encounters::IsEncounterFile, [this](std::filesystem::path path) {
                pendingDrop_ = std::move(path);
                PostMessageW(window_, importDropMessage, 0, 0);
            });
        }
        if (!dropRegistered_) DragAcceptFiles(window_, TRUE);
        Refresh();
    }
    ShowWindow(window_, SW_SHOW);
    SetForegroundWindow(window_);
    if (!file.empty()) ImportFile(file);
}

void EncountersWindow::Refresh() {
    if (!window_) return;
    SetWindowTextW(window_, menu_.EncountersLabels().title);
    SetWindowTextW(intro_, Text(menu_).intro);
    KillTimer(window_, messageTimer);
    error_ = false;
    SetWindowTextW(hint_, Text(menu_).dropHint);
    std::wstring choose = menu_.Text().chooseFile;
    if (!choose.empty() && choose.back() == L'…') choose.pop_back();
    SetWindowTextW(choose_, choose.c_str());
    SetWindowTextW(paste_, menu_.Text().paste);
    BuildRows();
}

void EncountersWindow::BuildRows() {
    while (const auto child = GetWindow(list_, GW_CHILD)) DestroyWindow(child);
    rows_.clear();
    const auto language = menu_.Language();
    const auto label = Text(menu_);
    auto entries = library_.Entries();
    std::stable_sort(entries.begin(), entries.end(), [&](const auto& a, const auto& b) {
        const auto rank = [](std::wstring_view id) { return id == L"crab" ? 0 : id == L"cardboard" ? 1 : id == L"paper-ball" ? 2 : 3; };
        const auto ar = rank(a->metadata.id), br = rank(b->metadata.id);
        if (ar != br) return ar < br;
        if (ar < 3) return false;
        const auto left = a->metadata.Name(language), right = b->metadata.Name(language);
        return CompareStringEx(language.c_str(), NORM_IGNORECASE, left.data(), static_cast<int>(left.size()),
                               right.data(), static_cast<int>(right.size()), nullptr, nullptr, 0) == CSTR_LESS_THAN;
    });
    const auto control = [&](const wchar_t* kind, std::wstring_view text, DWORD style = SS_OWNERDRAW) {
        return CreateWindowExW(0, kind, std::wstring(text).c_str(), WS_CHILD | WS_VISIBLE | WS_CLIPSIBLINGS | style,
                                    0, 0, 0, 0, list_, nullptr, nullptr, nullptr);
    };
    winrt::com_ptr<IAccPropServices> accessibility;
    CoCreateInstance(CLSID_AccPropServices, nullptr, CLSCTX_INPROC_SERVER,
                     IID_PPV_ARGS(accessibility.put()));
    for (const auto& entry : entries) {
        const auto& meta = entry->metadata;
        const bool crab = static_cast<bool>(entry->crab);
        const bool box = meta.id == L"cardboard";
        const bool builtIn = crab || box || meta.id == L"paper-ball";
        Row row{};
        row.entry = entry;
        row.title = control(L"STATIC", meta.Name(language), SS_OWNERDRAW);
        row.icon = control(L"STATIC", L"", SS_OWNERDRAW);
        row.toggle = control(L"BUTTON", L"", BS_AUTOCHECKBOX | WS_TABSTOP | BS_NOTIFY);
        SetWindowSubclass(row.toggle,SwitchProc,1,0);
        if (accessibility) {
            const std::wstring name(meta.Name(language));
            accessibility->SetHwndPropStr(row.toggle, static_cast<DWORD>(OBJID_CLIENT), CHILDID_SELF,
                                          PROPID_ACC_NAME, name.c_str());
        }
        row.by = control(L"STATIC", builtIn ? std::wstring(label.builtIn) : meta.author + L" · " + meta.version,
                         SS_OWNERDRAW);
        if (box) row.note = control(L"STATIC", language == L"zh-CN" ? L"仅限窗口" : L"Not on a perch");
        row.description = control(L"STATIC", meta.Description(language));
        if (crab) {
            row.status = control(L"STATIC", L"");
            row.guide = control(L"BUTTON", L"", WS_TABSTOP | BS_NOTIFY | BS_OWNERDRAW);
        } else {
            row.status = control(L"STATIC", box ? (language == L"zh-CN" ? L"小猫睡着时" : L"While the cat sleeps") : label.trash);
            row.attempt = control(L"BUTTON", label.tryPlay, WS_TABSTOP | BS_NOTIFY | BS_OWNERDRAW);
            EnableWindow(row.attempt, tryAvailable_ && (!box || boxFits_));
        }
        if (!builtIn) {
            row.update = control(L"BUTTON", label.update, WS_TABSTOP | BS_NOTIFY | BS_OWNERDRAW);
            row.remove = control(L"BUTTON", label.remove, WS_TABSTOP | BS_NOTIFY | BS_OWNERDRAW);
        }
        const bool on = crab ? menu_.EncountersEnabled() : library_.Enabled(meta.id);
        SendMessageW(row.toggle, BM_SETCHECK, on ? BST_CHECKED : BST_UNCHECKED, 0);
        rows_.push_back(std::move(row));
    }
    RefreshCopyLabel();
    RefreshStatus(false);
    Layout(true);
}

void EncountersWindow::SetTryAvailable(bool available, bool boxFits) {
    if (tryAvailable_ == available && boxFits_ == boxFits) return;
    boxFits_ = boxFits;
    tryAvailable_ = available;
    for (const auto& row : rows_) if (row.attempt)
        EnableWindow(row.attempt, available && (row.entry->metadata.id != L"cardboard" || boxFits));
}

void EncountersWindow::Layout(bool fit) {
    if (!list_ || fitting_ || rows_.empty()) return;
    const UINT dpi = GetDpiForWindow(window_);
    const auto px = [dpi](int v) { return MulDiv(v, dpi, 96); };
    RECT bounds{};
    GetClientRect(window_, &bounds);
    const int width = fit ? px(464) : bounds.right;
    RECT intro{0, 0, width - px(36), 0};
    const auto dc = GetDC(window_);
    {
        wardrobe::LabelFont font(dc, wardrobe::Typeface(menu_.Language()), px(13), FW_NORMAL);
        DrawTextW(dc, Text(menu_).intro, -1, &intro, wrap | DT_CALCRECT);
    }
    ReleaseDC(window_, dc);
    const int top = px(14) + intro.bottom + px(12);
    const int footer = px(12+49+10+36+16);
    const int listWidth = width - px(32);
    if (fit) {
        const int content = LayoutRows(listWidth, false);
        RECT frame{0, 0, width, top + std::min(content, px(520)) + footer};
        AdjustWindowRectExForDpi(&frame, windowStyle, FALSE, WS_EX_CONTROLPARENT, dpi);
        MONITORINFO monitor{sizeof(monitor)};
        GetMonitorInfoW(MonitorFromWindow(window_, MONITOR_DEFAULTTONEAREST), &monitor);
        const auto& work = monitor.rcWork;
        RECT current{};
        GetWindowRect(window_, &current);
        const LONG w = frame.right-frame.left, h = std::min(frame.bottom-frame.top, work.bottom-work.top);
        const bool center = !IsWindowVisible(window_);
        const LONG x = center ? (work.left+work.right-w)/2 : current.left;
        const LONG y = center ? (work.top+work.bottom-h)/2 : current.top;
        fitting_ = true;
        SetWindowPos(window_, nullptr, std::max(work.left, std::min(x, work.right-w)),
                     std::max(work.top, std::min(y, work.bottom-h)), w, h, SWP_NOZORDER | SWP_NOACTIVATE);
        fitting_ = false;
        GetClientRect(window_, &bounds);
    }
    const int view = std::max(px(60), static_cast<int>(bounds.bottom)-top-footer);
    const int drop = top + view + px(12), buttons = drop + px(59);
    const int half = (listWidth-px(8))/2;
    SetChildPositions({
        {intro_, px(18), px(14), intro.right, intro.bottom},
        {list_, px(16), top, listWidth, view},
        {hint_, px(16), drop, listWidth, px(49)},
        {choose_, px(16), buttons, half, px(36)},
        {paste_, width-px(16)-half, buttons, half, px(36)}
    });
    LayoutRows(listWidth, true);
    RedrawWindow(window_, nullptr, nullptr, RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN);
}

// Measure at the unobstructed width first. A scrollbar can change wrapping.
int EncountersWindow::LayoutRows(int width, bool place) {
    const UINT dpi = GetDpiForWindow(window_);
    const auto px = [dpi](int v) { return MulDiv(v, dpi, 96); };
    const auto dc = GetDC(list_);
    const auto face = wardrobe::Typeface(menu_.Language());
    auto measure = [&](HWND child, int size, int available = 0) {
        wardrobe::LabelFont font(dc, face, px(size), size == 14 ? FW_SEMIBOLD : FW_NORMAL);
        RECT r{0, 0, available, 0};
        DrawTextW(dc, Caption(child).c_str(), -1, &r, (available ? wrap : DT_SINGLELINE | DT_NOPREFIX) | DT_CALCRECT);
        return static_cast<int>(available ? r.bottom : r.right);
    };
    std::vector<ChildPlacement> controls;
    int top = 0;
    for (auto& row : rows_) {
        const int left = px(94), right = width - px(16);
        auto add = [&](HWND child, int x, int y, int w, int h) {
            controls.push_back({child, x, top+y, w, h});
        };
        row.top = top;
        add(row.icon, px(14), px(14), px(68), px(56));
        add(row.toggle, right-px(38), px(14), px(38), px(22));
        const int noteWidth = row.note ? measure(row.note,11)+px(14) : 0;
        const int space = right-px(46)-left-(row.note ? noteWidth+px(6) : 0);
        const int name = std::min(measure(row.title,14)+px(1), space*3/5);
        const int badge = std::min(measure(row.by,11)+px(14), space-name-px(8));
        add(row.title, left, px(15), name, px(20));
        add(row.by, left+name+px(8), px(16), badge, px(18));
        if (row.note) add(row.note, left+name+px(14)+badge, px(16), noteWidth, px(18));
        int y = px(38);
        const int description = measure(row.description,12,right-left);
        add(row.description, left, y, right-left, description);
        y += description;
        const int status = measure(row.status,11,right-left-px(12));
        if (status) y += px(6);
        row.statusY = status ? y + px(7) : 0;
        add(row.status, left+px(12), y, right-left-px(12), status);
        y += status + px(9);
        int x = left;
        for (const auto action : {row.guide, row.attempt, row.update, row.remove}) {
            if (!action) continue;
            const int w = std::min(right-left, measure(action,12) + px(action == row.update ? 22 : 46));
            if (x+w > right) { x = left; y += px(36); }
            add(action, x, y, w, px(28));
            x += w + px(8);
        }
        row.height = std::max(px(84), y+px(42));
        top += row.height + px(10);
    }
    ReleaseDC(list_,dc);
    const int content = std::max(0,top-px(10));
    if (!place) return content;
    RECT view{};
    GetClientRect(list_, &view);
    scroll_ = std::clamp(scroll_, 0, std::max(0, content - static_cast<int>(view.bottom)));
    SCROLLINFO state{sizeof(state), SIF_RANGE | SIF_PAGE | SIF_POS, 0, std::max(0,content-1),
                     static_cast<UINT>(view.bottom), scroll_, 0};
    SetScrollInfo(list_, SB_VERT, &state, TRUE);
    GetClientRect(list_, &view);
    if (view.right > 0 && width > view.right) return LayoutRows(view.right,true);
    for (auto& control : controls) control.y -= scroll_;
    SetChildPositions(controls);
    RedrawWindow(list_, nullptr, nullptr, RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN | RDW_FRAME);
    return content;
}

void EncountersWindow::Scroll(int position) {
    SCROLLINFO state{sizeof(state), SIF_RANGE | SIF_PAGE};
    if (GetScrollInfo(list_, SB_VERT, &state)) {
        const int last = state.nMax - std::max(0, static_cast<int>(state.nPage) - 1);
        position = std::clamp(position, state.nMin, std::max(state.nMin, last));
    }
    if (scroll_ == position) return;
    scroll_ = position;
    RECT view{};
    GetClientRect(list_, &view);
    LayoutRows(view.right, true);
}

LRESULT CALLBACK EncountersWindow::ListProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam,
                                           UINT_PTR, DWORD_PTR context) {
    const auto self = reinterpret_cast<EncountersWindow*>(context);
    switch (message) {
    case WM_ERASEBKGND:
        return TRUE;
    case WM_PAINT: {
        PAINTSTRUCT paint{};
        const auto dc = BeginPaint(window, &paint);
        self->PaintList(dc);
        EndPaint(window, &paint);
        return 0;
    }
    case WM_PRINTCLIENT:
        self->PaintList(reinterpret_cast<HDC>(wParam));
        return 0;
    case WM_COMMAND:
    case WM_DRAWITEM:
    case WM_CTLCOLORSTATIC:
    case WM_CTLCOLORBTN:
    case WM_VSCROLL:
    case WM_MOUSEWHEEL:
        return SendMessageW(GetParent(window), message, wParam, lParam);
    }
    return DefSubclassProc(window, message, wParam, lParam);
}

void EncountersWindow::PaintList(HDC dc) const {
    using namespace wardrobe;
    RECT bounds{};
    GetClientRect(list_, &bounds);
    const float scale = GetDpiForWindow(window_)/96.f;
    Graphics g(dc);
    g.SetSmoothingMode(SmoothingModeAntiAlias);
    g.ScaleTransform(scale,scale);
    SolidBrush background(Color{paper});
    g.FillRectangle(&background,0.f,0.f,bounds.right/scale,bounds.bottom/scale);
    for (const auto& row : rows_) {
        const int y = row.top-scroll_;
        if (y+row.height < 0 || y >= bounds.bottom) continue;
        Round(g,white,.5f,y/scale+.5f,bounds.right/scale-1,row.height/scale-1,14,0xffe6e1eb);
        if (row.statusY) Dot(g,0xff8164c7,97.5f,(y+row.statusY)/scale,2.5f);
    }
}

namespace {
// Keep the native checkbox for keyboard navigation, state and accessibility.
LRESULT CALLBACK SwitchProc(HWND button, UINT msg, WPARAM w, LPARAM l, UINT_PTR, DWORD_PTR) {
    if (msg != WM_PAINT && msg != WM_PRINTCLIENT) {
        const auto result = DefSubclassProc(button,msg,w,l);
        if (msg == BM_SETCHECK || msg == BM_SETSTATE || msg == WM_SETFOCUS || msg == WM_KILLFOCUS)
            InvalidateRect(button,nullptr,FALSE);
        return result;
    }
    using namespace wardrobe;
    PAINTSTRUCT paint{};
    auto dc = msg == WM_PAINT ? BeginPaint(button,&paint) : reinterpret_cast<HDC>(w);
    const bool on = SendMessageW(button,BM_GETCHECK,0,0) == BST_CHECKED;
    const bool focus = GetFocus() == button && !(SendMessageW(button,WM_QUERYUISTATE,0,0) & UISF_HIDEFOCUS);
    {
        Graphics g(dc);
        g.Clear(Color(white));
        const float scale = GetDpiForWindow(button)/96.f;
        g.ScaleTransform(scale,scale);
        g.SetSmoothingMode(SmoothingModeAntiAlias);
        Round(g,on ? yellow : lilac,.5f,.5f,37,21,10.5f,focus ? 0xff8164c7 : on ? 0xffedb72d : 0xffdad6e2);
        Dot(g,on ? ink : 0xff86799f,on ? 27.f : 11.f,11,7);
    }
    if (msg == WM_PAINT) EndPaint(button,&paint);
    return 0;
}

} // namespace

void EncountersWindow::DrawControl(const DRAWITEMSTRUCT& item) const {
    using namespace wardrobe;
    HWND child = item.hwndItem;
    const auto dc = item.hDC;
    const UINT dpi = GetDpiForWindow(window_);
    const float scale = dpi/96.f;
    const auto px = [dpi](int n) { return MulDiv(n,dpi,96); };
    const float w = item.rcItem.right/scale, h = item.rcItem.bottom/scale;
    auto label = Caption(child);
    const bool footer = child == choose_ || child == paste_;
    const bool drop = child == hint_;
    const bool button = item.CtlType == ODT_BUTTON;
    const bool disabled = button && (item.itemState & ODS_DISABLED);
    const bool pressed = button && (item.itemState & ODS_SELECTED);
    const bool focus = button && (item.itemState & ODS_FOCUS) && !(item.itemState & ODS_NOFOCUSRECT);
    bool badge = false;
    std::optional<Icon> icon;
    ARGB color = button ? ink : muted;
    int size = footer || child == intro_ ? 13 : 12;
    UINT flags = button ? single | DT_CENTER : wrap;
    if (child == choose_) icon = Icon::Folder;
    if (child == paste_) icon = Icon::Clipboard;
    if (GetParent(child) == list_) {
        for (const auto& row : rows_) {
            if (child == row.icon) return PaintIcon(item,*row.entry);
            if (child == row.title) { size = 14; flags = single; color = ink; }
            if (child == row.status) size = 11;
            if (child == row.by || child == row.note) { badge = true; size = 11; flags = single | DT_CENTER; }
            if (child == row.guide) icon = Icon::Sparkles;
            if (child == row.attempt) icon = Icon::Play;
            if (child == row.remove) { icon = Icon::Trash; color = 0xffa74350; }
        }
    }
    RECT rect = item.rcItem;
    SIZE extent{};
    LabelFont font(dc,Typeface(menu_.Language()),px(size),size == 14 || child == choose_ ? FW_SEMIBOLD : FW_NORMAL);
    if (icon) GetTextExtentPoint32W(dc,label.c_str(),static_cast<int>(label.size()),&extent);
    {
        Graphics g(dc);
        g.Clear(Color(GetParent(child) == list_ ? white : paper));
        g.SetSmoothingMode(SmoothingModeAntiAlias);
        g.ScaleTransform(scale,scale);
        if (badge) {
            Round(g,lilac,0,0,w,h,h/2);
            InflateRect(&rect,-px(7),0);
        } else if (button) {
            const bool primary = child == choose_;
            const ARGB fill = primary ? (pressed ? 0xffedb72d : yellow) : pressed ? lilac : white;
            Round(g,fill,.5f,.5f,w-1,h-1,(h-1)/2,primary ? 0 : 0xffdad6e2);
            if (focus) Round(g,0,2,2,w-4,h-4,h/2-2,0xff8164c7);
            if (icon) {
                const float x = std::max(2.f,(w-extent.cx/scale-26)/2);
                Symbol(g,*icon,color,x+10,h/2);
                rect.left = std::lround((x+26)*scale);
                flags = single;
            }
        } else if (drop) {
            GraphicsPath zone;
            RoundedPath(zone,1,1,w-2,h-2,12);
            SolidBrush fill(Color(dragOver_ ? 0xffeee8ff : 0xfffaf9ff));
            g.FillPath(&fill,&zone);
            Pen pen(Color(dragOver_ ? 0xff8164c7 : 0xffc7bfdb),dragOver_ ? 2.f : 1.f);
            pen.SetDashStyle(DashStyleDash);
            pen.SetDashCap(DashCapRound);
            g.DrawPath(&pen,&zone);
            const bool hint = dragOver_ || label == Text(menu_).dropHint;
            if (hint) {
                label = Text(menu_).dropHint;
                Symbol(g,Icon::Drop,dragOver_ ? 0xff6747b1 : 0xff86799f,23,h/2);
            }
            color = dragOver_ ? 0xff563997 : error_ ? 0xffb13141 : hint ? muted : ink;
            InflateRect(&rect,-px(hint ? 40 : 12),-px(2));
            flags = wrap | DT_CENTER | DT_END_ELLIPSIS;
        }
    }
    if (drop) {
        auto measured = rect;
        DrawTextW(dc,label.c_str(),-1,&measured,flags | DT_CALCRECT);
        rect.top += std::max(0L,(rect.bottom-measured.bottom)/2);
    }
    SetTextColor(dc,TextColor(color));
    DrawTextW(dc,label.c_str(),-1,&rect,flags);
    if (disabled) {
        Graphics g(dc);
        SolidBrush veil(Color(140,255,255,255));
        g.FillRectangle(&veil,0,0,int(item.rcItem.right),int(item.rcItem.bottom));
    }
}

void EncountersWindow::RefreshCopyLabel() {
    const auto& text = menu_.EncountersLabels();
    for (const auto& row : rows_) {
        if (row.guide) SetWindowTextW(row.guide, GetTickCount64() < copiedUntil_ ? text.copied : text.copyGuide);
    }
}

void EncountersWindow::CopyGuide() {
    const auto resource = FindResourceW(nullptr, MAKEINTRESOURCEW(ID_ENCOUNTERS_GUIDE), RT_RCDATA);
    if (!resource) return;
    const auto data = LoadResource(nullptr, resource);
    const auto bytes = data ? static_cast<const char*>(LockResource(data)) : nullptr;
    if (!bytes) return;
    const auto guide = winrt::to_hstring(std::string_view(bytes, SizeofResource(nullptr, resource)));
    if (CopyPlainText(window_, guide)) {
        copiedUntil_ = GetTickCount64() + copiedDurationMs;
        SetTimer(window_, copyTimer, copiedDurationMs, nullptr);
        RefreshCopyLabel();
    }
}

void EncountersWindow::RefreshStatus(bool resize) {
    const auto& text = menu_.EncountersLabels();
    const auto status = runtime_.Status(encounters::Clock::now());
    for (const auto& row : rows_) {
        if (!row.guide) continue;
        using Kind = encounters::VisitStatus::Kind;
        std::wstring message;
        if (status.kind != Kind::Off) {
            if (status.kind != Kind::On) message = GuestText(text,status) + L" · ";
            message += SignalText(text,status);
        }
        if (Caption(row.status) != message) {
            SetWindowTextW(row.status,message.c_str());
            if (resize) Layout(!IsZoomed(window_));
        }
    }
}

void EncountersWindow::ChooseFile(std::wstring_view updateId) {
    std::wstring path(32768, L'\0');
    const std::wstring target(updateId);
    OPENFILENAMEW dialog{sizeof(dialog)};
    dialog.hwndOwner = window_;
    dialog.lpstrFilter = L"meltycat encounter (*.meltyencounter)\0*.meltyencounter\0";
    dialog.lpstrFile = path.data();
    dialog.nMaxFile = static_cast<DWORD>(path.size());
    dialog.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
    if (GetOpenFileNameW(&dialog)) ImportFile(path.c_str(), target);
}

void EncountersWindow::ImportFile(const std::filesystem::path& file, std::wstring_view updateId) {
    std::wstring reason;
    if (const auto bytes = encounters::ReadEncounterFile(file, reason)) ImportText(*bytes, updateId);
    else Refused(reason);
}

void EncountersWindow::ImportText(std::string_view bytes, std::wstring_view updateId) {
    if (confirming_) return;
    std::wstring reason;
    const auto entry = encounters::ParseEncounter(bytes, reason);
    if (!entry) {
        Refused(reason);
        return;
    }
    const auto& id = entry->metadata.id;
    if (!updateId.empty() && updateId != id) {
        Refused(L"id: the file belongs to a different encounter");
        return;
    }
    const auto current = library_.Find(id);
    const auto language = menu_.Language();
    const auto& label = Text(menu_);
    if (current) {
        const auto prompt = Substitute(Substitute(label.updateConfirm, L"{name}", current->metadata.Name(language)),
                                       L"{version}", entry->metadata.version);
        confirming_ = true;
        const bool accepted = Confirm(window_, menu_.EncountersLabels().title, prompt, label.update, label.cancel);
        confirming_ = false;
        if (!accepted) return;
        cancel_(id);
    }
    const bool saved = library_.Save(*entry, bytes, static_cast<bool>(current), reason);
    changed_();
    BuildRows();
    if (saved) {
        const auto row = std::find_if(rows_.begin(), rows_.end(), [&](const Row& item) {
            return item.entry->metadata.id == id;
        });
        if (row != rows_.end()) Scroll(row->top - MulDiv(6, GetDpiForWindow(window_), 96));
        Status(Substitute(label.imported, L"{name}", entry->metadata.Name(language)));
    }
    else Refused(reason);
}

void EncountersWindow::Paste() {
    if (!OpenClipboard(window_)) return;
    std::wstring text;
    bool tooLarge = false;
    if (const auto data = GetClipboardData(CF_UNICODETEXT)) {
        if (const auto value = static_cast<const wchar_t*>(GlobalLock(data))) {
            const auto size = std::min(GlobalSize(data) / sizeof(wchar_t), encounters::maxEncounterBytes + 1);
            if (const auto end = std::wmemchr(value, L'\0', size)) text.assign(value, end);
            else tooLarge = true;
            GlobalUnlock(data);
        }
    }
    CloseClipboard();
    if (tooLarge) Refused(L"file too large: over 64 KB");
    else {
        try {
            ImportText(winrt::to_string(winrt::hstring(text)));
        } catch (const winrt::hresult_error&) {
            Refused(L"invalid clipboard text");
        }
    }
}

void EncountersWindow::Toggle(const Row& row) {
    const auto& id = row.entry->metadata.id;
    const bool on = SendMessageW(row.toggle, BM_GETCHECK, 0, 0) == BST_CHECKED;
    const bool saved = row.entry->crab ? menu_.SetEncountersEnabled(on) : library_.SetEnabled(id, on);
    if (!saved) {
        SendMessageW(row.toggle, BM_SETCHECK, on ? BST_UNCHECKED : BST_CHECKED, 0);
        Status(L"Couldn't save the encounter switch", true);
        return;
    }
    if (!on) cancel_(id);
    changed_();
    RefreshStatus();
}

void EncountersWindow::Remove(const Row& row) {
    const auto entry = row.entry;
    const auto& label = Text(menu_);
    const auto name = entry->metadata.Name(menu_.Language());
    confirming_ = true;
    const bool accepted = Confirm(window_, menu_.EncountersLabels().title,
                                  Substitute(label.removeConfirm, L"{name}", name), label.remove, label.cancel);
    confirming_ = false;
    if (!accepted) return;
    cancel_(entry->metadata.id);
    std::wstring error;
    const bool removed = library_.Remove(entry->metadata.id, error);
    changed_();
    BuildRows();
    Status(removed ? Substitute(label.removed, L"{name}", name) : error, !removed);
}

void EncountersWindow::Status(std::wstring_view message, bool error) {
    error_ = error;
    SetWindowTextW(hint_, std::wstring(message).c_str());
    SetTimer(window_, messageTimer, error ? 12000 : 7000, nullptr);
}

void EncountersWindow::Refused(std::wstring_view reason) {
    Status(std::wstring(Text(menu_).refused) + (menu_.Language() == L"zh-CN" ? L"：" : L": ") + std::wstring(reason), true);
}

bool EncountersWindow::HandleKey(MSG& message) const {
    if (!window_ || (message.hwnd != window_ && !IsChild(window_, message.hwnd))) return false;
    if (message.message == WM_KEYDOWN && message.wParam == 'V' && (GetKeyState(VK_CONTROL) & 0x8000)) {
        SendMessageW(window_, WM_COMMAND, pasteId, 0);
        return true;
    }
    return IsDialogMessageW(window_, &message) != FALSE;
}

LRESULT CALLBACK EncountersWindow::WindowProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam) {
    if (message == WM_NCCREATE) {
        const auto create = reinterpret_cast<const CREATESTRUCTW*>(lParam);
        const auto self = static_cast<EncountersWindow*>(create->lpCreateParams);
        self->window_ = window;
        SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    }
    const auto self = reinterpret_cast<EncountersWindow*>(GetWindowLongPtrW(window, GWLP_USERDATA));
    return self ? self->OnMessage(message, wParam, lParam) : DefWindowProcW(window, message, wParam, lParam);
}

LRESULT EncountersWindow::OnMessage(UINT message, WPARAM wParam, LPARAM lParam) {
    switch (message) {
    case WM_CREATE: {
        const auto control = [&](const wchar_t* kind, DWORD ex, DWORD style, int id = 0) {
            auto handle = CreateWindowExW(ex, kind, L"", WS_CHILD | WS_VISIBLE | WS_CLIPSIBLINGS | style,
                                          0, 0, 0, 0, window_, reinterpret_cast<HMENU>(static_cast<INT_PTR>(id)),
                                          nullptr, nullptr);
            return handle;
        };
        intro_ = control(L"STATIC", 0, SS_OWNERDRAW);
        // STATIC uses a parent DC, which is incompatible with WS_EX_COMPOSITED.
        // Composite the list and its native child controls together during scrolling.
        const WNDCLASSW container{0, DefWindowProcW, 0, 0, GetModuleHandleW(nullptr), nullptr,
                                  LoadCursorW(nullptr, IDC_ARROW), nullptr, nullptr, listClass};
        RegisterClassW(&container);
        constexpr DWORD edges = WS_EX_CONTROLPARENT;
        list_ = control(listClass, edges | WS_EX_COMPOSITED, WS_VSCROLL | WS_CLIPCHILDREN);
        if (!list_) list_ = control(L"STATIC", edges, WS_VSCROLL | WS_CLIPCHILDREN);
        if (!list_) return -1;
        SetWindowSubclass(list_, ListProc, 1, reinterpret_cast<DWORD_PTR>(this));
        hint_ = control(L"STATIC", 0, SS_OWNERDRAW);
        choose_ = control(L"BUTTON", 0, WS_TABSTOP | BS_OWNERDRAW, chooseId);
        paste_ = control(L"BUTTON", 0, WS_TABSTOP | BS_OWNERDRAW, pasteId);
        SetTimer(window_, statusTimer, 2000, nullptr);
        return 0;
    }
    case WM_SIZE:
        Layout();
        return 0;
    case WM_DPICHANGED: {
        const auto& rect = *reinterpret_cast<const RECT*>(lParam);
        SetWindowPos(window_, nullptr, rect.left, rect.top, rect.right - rect.left, rect.bottom - rect.top,
                     SWP_NOZORDER | SWP_NOACTIVATE);
        return 0;
    }
    case WM_GETMINMAXINFO: {
        const auto bounds = reinterpret_cast<MINMAXINFO*>(lParam);
        const auto dpi = GetDpiForWindow(window_);
        bounds->ptMinTrackSize = {MulDiv(440, dpi, 96), MulDiv(325, dpi, 96)};
        return 0;
    }
    case WM_ACTIVATE:
        if (LOWORD(wParam) == WA_INACTIVE) SetTryAvailable(false);
        break;
    case WM_VSCROLL: {
        SCROLLINFO state{};
        state.cbSize = sizeof(state);
        state.fMask = SIF_ALL;
        GetScrollInfo(list_, SB_VERT, &state);
        switch (LOWORD(wParam)) {
        case SB_LINEUP: Scroll(scroll_ - 30); break;
        case SB_LINEDOWN: Scroll(scroll_ + 30); break;
        case SB_PAGEUP: Scroll(scroll_ - static_cast<int>(state.nPage)); break;
        case SB_PAGEDOWN: Scroll(scroll_ + static_cast<int>(state.nPage)); break;
        case SB_THUMBTRACK: Scroll(state.nTrackPos); break;
        }
        return 0;
    }
    case WM_MOUSEWHEEL:
        Scroll(scroll_ - GET_WHEEL_DELTA_WPARAM(wParam) * 60 / WHEEL_DELTA);
        return 0;
    case WM_ERASEBKGND:
    case WM_PRINTCLIENT: {
        const auto dc = reinterpret_cast<HDC>(wParam);
        RECT bounds{};
        GetClientRect(window_, &bounds);
        SetDCBrushColor(dc,wardrobe::TextColor(wardrobe::paper));
        FillRect(dc,&bounds,static_cast<HBRUSH>(GetStockObject(DC_BRUSH)));
        return TRUE;
    }
    case WM_DRAWITEM:
        DrawControl(*reinterpret_cast<const DRAWITEMSTRUCT*>(lParam));
        return TRUE;
    case WM_TIMER:
        if (wParam == messageTimer) {
            KillTimer(window_, messageTimer);
            error_ = false;
            SetWindowTextW(hint_, Text(menu_).dropHint);
        }
        if (wParam == statusTimer) RefreshStatus();
        if (wParam == copyTimer) {
            KillTimer(window_, copyTimer);
            RefreshCopyLabel();
        }
        return 0;
    case overDropMessage: {
        const bool over = wParam != 0;
        if (dragOver_ == over) return 0;
        dragOver_ = over;
        RedrawWindow(hint_, nullptr, nullptr, RDW_INVALIDATE | RDW_UPDATENOW);
        return 0;
    }
    case importDropMessage: {
        auto path = std::exchange(pendingDrop_, {});
        if (!path.empty()) ImportFile(path);
        return 0;
    }
    case WM_DROPFILES: {
        const auto drop = reinterpret_cast<HDROP>(wParam);
        const auto path = file_drop::DroppedFile(drop);
        DragFinish(drop);
        if (encounters::IsEncounterFile(path)) ImportFile(path);
        else Refused(L"choose one .meltyencounter file");
        return 0;
    }
    case WM_COMMAND: {
        if (confirming_) return 0;
        const auto source = reinterpret_cast<HWND>(lParam);
        if (LOWORD(wParam) == IDCANCEL && !source) {
            SendMessageW(window_, WM_CLOSE, 0, 0);
            return 0;
        }
        if (LOWORD(wParam) == chooseId && source == choose_) ChooseFile();
        else if (LOWORD(wParam) == pasteId && (!source || source == paste_)) Paste();
        else if (source) {
            for (const auto& row : rows_) {
                if (HIWORD(wParam) == BN_SETFOCUS && GetParent(source) == list_) {
                    RECT view{}, item{};
                    GetWindowRect(list_, &view);
                    GetWindowRect(source, &item);
                    if (item.top < view.top) Scroll(scroll_ + item.top - view.top - 4);
                    else if (item.bottom > view.bottom) Scroll(scroll_ + item.bottom - view.bottom + 4);
                    break;
                }
                if (HIWORD(wParam) != BN_CLICKED) continue;
                if (source == row.toggle) { Toggle(row); break; }
                if (source == row.attempt && tryAvailable_ && IsWindowEnabled(source)) { tryPlay_(row.entry); break; }
                if (source == row.update) { ChooseFile(row.entry->metadata.id); break; }
                if (source == row.remove) { Remove(row); break; }
                if (source == row.guide) { CopyGuide(); break; }
            }
        }
        return 0;
    }
    case WM_CLOSE:
        if (GetForegroundWindow() == window_ && IsWindow(returnTo_)) SetForegroundWindow(returnTo_);
        DestroyWindow(window_);
        return 0;
    case WM_DESTROY:
        if (dropRegistered_) RevokeDragDrop(window_);
        if (ole_) OleUninitialize();
        dropRegistered_ = ole_ = false;
        return 0;
    case WM_NCDESTROY: {
        const auto window = window_;
        window_ = list_ = nullptr;
        rows_.clear();
        pendingDrop_.clear();
        error_ = false;
        scroll_ = 0;
        dragOver_ = false;
        copiedUntil_ = 0;
        return DefWindowProcW(window, message, wParam, lParam);
    }
    }
    return DefWindowProcW(window_, message, wParam, lParam);
}
