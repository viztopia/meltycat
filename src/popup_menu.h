#pragma once

#include "skin_window_art.h"
#include <commctrl.h>
#include <shellscalingapi.h>

namespace wardrobe {

// Use the native popup loop for navigation, focus, monitor edges and submenu
// timing. Only the short-lived menu's rows are owner drawn.
class PopupMenu {
    struct Row {
        std::wstring label;
        bool separator = false, submenu = false;
        int width = 0;
    };

public:
    PopupMenu(HWND owner, HMENU menu, POINT point, std::wstring_view language)
        : owner_(owner), menu_(menu), point_(point) {
        HIGHCONTRASTW contrast{sizeof(contrast)};
        if (SystemParametersInfoW(SPI_GETHIGHCONTRAST, sizeof(contrast), &contrast, 0) &&
            (contrast.dwFlags & HCF_HIGHCONTRASTON)) return;
        UINT x = 96, y = 96;
        if (SUCCEEDED(GetDpiForMonitor(MonitorFromPoint(point, MONITOR_DEFAULTTONEAREST),
                                       MDT_EFFECTIVE_DPI, &x, &y))) dpi_ = x;
        brush_ = CreateSolidBrush(TextColor(paper));
        font_ = CreateFontW(-Px(14), 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
                            OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
                            DEFAULT_PITCH, Typeface(language));
        if (font_ && brush_)
            styled_ = SetWindowSubclass(owner_, Proc, 1, reinterpret_cast<DWORD_PTR>(this)) != FALSE;
    }
    PopupMenu(const PopupMenu&) = delete;
    PopupMenu& operator=(const PopupMenu&) = delete;
    ~PopupMenu() {
        if (styled_) RemoveWindowSubclass(owner_, Proc, 1);
        DestroyMenu(menu_);
        if (brush_) DeleteObject(brush_);
        if (font_) DeleteObject(font_);
    }

    UINT Track(UINT flags) {
        if (styled_) {
            HDC dc = GetDC(owner_);
            if (dc) {
                const auto old = SelectObject(dc, font_);
                Style(menu_, dc);
                SelectObject(dc, old);
                ReleaseDC(owner_, dc);
            }
        }
        return TrackPopupMenu(menu_, flags | TPM_RETURNCMD | TPM_NONOTIFY, point_.x, point_.y, 0, owner_, nullptr);
    }

private:
    int Px(int v) const { return MulDiv(v, dpi_, 96); }

    void Style(HMENU menu, HDC dc) {
        MENUINFO info{sizeof(info)};
        info.fMask = MIM_BACKGROUND | MIM_STYLE;
        info.hbrBack = brush_;
        info.dwStyle = MNS_NOCHECK;
        SetMenuInfo(menu, &info);
        const int count = GetMenuItemCount(menu);
        for (int i = 0; i < count; ++i) {
            MENUITEMINFOW item{sizeof(item)};
            item.fMask = MIIM_FTYPE | MIIM_SUBMENU | MIIM_STRING;
            if (!GetMenuItemInfoW(menu, i, TRUE, &item)) continue;
            Row row;
            row.submenu = item.hSubMenu != nullptr;
            row.separator = (item.fType & MFT_SEPARATOR) != 0;
            if (row.submenu) Style(item.hSubMenu, dc);
            if (!row.separator) {
                row.label.resize(++item.cch);
                item.dwTypeData = row.label.data();
                if (!GetMenuItemInfoW(menu, i, TRUE, &item)) continue;
                row.label.resize(item.cch);
                for (auto at = row.label.find(L"&&"); at != std::wstring::npos; at = row.label.find(L"&&", at + 1))
                    row.label.erase(at, 1);
                SIZE extent{};
                GetTextExtentPoint32W(dc, row.label.c_str(), static_cast<int>(row.label.size()), &extent);
                row.width = std::clamp<int>(extent.cx + Px(58), Px(174), Px(420));
            }
            rows_.push_back(std::move(row));
            item.fMask = MIIM_FTYPE | MIIM_DATA;
            item.fType |= MFT_OWNERDRAW;
            item.dwItemData = rows_.size();
            SetMenuItemInfoW(menu, i, TRUE, &item);
        }
    }

    void Draw(const DRAWITEMSTRUCT& item, const Row& row) const {
        const RECT r = item.rcItem;
        const auto dc = item.hDC;
        const auto saved = SaveDC(dc);
        IntersectClipRect(dc, r.left, r.top, r.right, r.bottom);
        FillRect(dc, &r, brush_);
        const bool disabled = (item.itemState & (ODS_DISABLED | ODS_GRAYED)) != 0;
        const bool active = !disabled && (item.itemState & ODS_SELECTED);
        const bool checked = (item.itemState & ODS_CHECKED) != 0;
        const float scale = dpi_ / 96.f;
        const float w = (r.right - r.left) / scale, h = (r.bottom - r.top) / scale;
        // Windows paints the active submenu arrow in white.
        const bool open = active && row.submenu;
        const ARGB color = disabled ? 0xff817b8d : open ? white : ink;
        {
            Graphics g(dc);
            g.SetSmoothingMode(SmoothingModeAntiAlias);
            g.TranslateTransform(static_cast<float>(r.left), static_cast<float>(r.top));
            g.ScaleTransform(scale, scale);
            if (row.separator) {
                Pen rule(Color(0xffe6e1eb), 1);
                g.DrawLine(&rule, 12.f, h/2, w-12, h/2);
            } else {
                if (active) Round(g, open ? ink : 0xffede7ff, 4, 1, w-8, h-2, 8);
                if (checked) {
                    Dot(g, yellow, w-21, h/2, 8);
                    Symbol(g, Icon::Check, ink, w-21, h/2);
                }
            }
        }
        if (!row.separator) {
            SelectObject(dc, font_);
            SetBkMode(dc, TRANSPARENT);
            SetTextColor(dc, TextColor(color));
            RECT label{r.left + Px(17), r.top, r.right - Px(checked || row.submenu ? 37 : 12), r.bottom};
            DrawTextW(dc, row.label.c_str(), -1, &label, DT_SINGLELINE | DT_VCENTER | DT_NOPREFIX | DT_END_ELLIPSIS);
        }
        RestoreDC(dc, saved);
    }

    static LRESULT CALLBACK Proc(HWND window, UINT message, WPARAM w, LPARAM l, UINT_PTR, DWORD_PTR data) {
        const auto& self = *reinterpret_cast<PopupMenu*>(data);
        if (message == WM_MEASUREITEM && l) {
            auto& item = *reinterpret_cast<MEASUREITEMSTRUCT*>(l);
            if (item.CtlType == ODT_MENU && item.itemData && item.itemData <= self.rows_.size()) {
                const auto& row = self.rows_[item.itemData-1];
                item.itemWidth = row.width;
                item.itemHeight = self.Px(row.separator ? 9 : 33);
                return TRUE;
            }
        }
        if (message == WM_DRAWITEM && l) {
            const auto& item = *reinterpret_cast<DRAWITEMSTRUCT*>(l);
            if (item.CtlType == ODT_MENU && item.itemData && item.itemData <= self.rows_.size()) {
                self.Draw(item, self.rows_[item.itemData-1]);
                return TRUE;
            }
        }
        return DefSubclassProc(window, message, w, l);
    }

    HWND owner_;
    HMENU menu_;
    POINT point_;
    UINT dpi_ = 96;
    HFONT font_ = nullptr;
    HBRUSH brush_ = nullptr;
    bool styled_ = false;
    std::vector<Row> rows_;
};
} // namespace wardrobe
