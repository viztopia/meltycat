#pragma once

#include "encounter_library.h"
#include "tray_menu.h"

#include <functional>

class EncountersWindow {
public:
    EncountersWindow(TrayMenu& menu, const encounters::Runtime& runtime, encounters::Library& library,
                     std::function<void()> changed, std::function<void(std::wstring_view)> cancel,
                     std::function<void(encounters::InstalledEncounter)> tryPlay);
    ~EncountersWindow();

    HWND Handle() const { return window_; }
    void Show(const std::filesystem::path& file = {});
    void Refresh();
    void SetTryAvailable(bool available, bool boxFits = true);
    bool HandleKey(MSG& message) const;

private:
    struct Row {
        encounters::InstalledEncounter entry;
        HWND icon, title, toggle, by, note, description, attempt, update, remove, status, guide;
        int top, height, statusY;
    };

    static LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam);
    static LRESULT CALLBACK ListProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam,
                                     UINT_PTR, DWORD_PTR context);
    LRESULT OnMessage(UINT message, WPARAM wParam, LPARAM lParam);
    void BuildRows();
    void Layout(bool fit = false);
    int LayoutRows(int width, bool place);
    void Scroll(int position);
    void DrawControl(const DRAWITEMSTRUCT& item) const;
    void PaintList(HDC dc) const;
    void RefreshStatus(bool resize = true);
    void RefreshCopyLabel();
    void CopyGuide();
    void ChooseFile(std::wstring_view updateId = {});
    void ImportFile(const std::filesystem::path& file, std::wstring_view updateId = {});
    void ImportText(std::string_view text, std::wstring_view updateId = {});
    void Paste();
    void Toggle(const Row& row);
    void Remove(const Row& row);
    void Status(std::wstring_view message, bool error = false);
    void Refused(std::wstring_view reason);

    TrayMenu& menu_;
    const encounters::Runtime& runtime_;
    encounters::Library& library_;
    std::function<void()> changed_;
    std::function<void(std::wstring_view)> cancel_;
    std::function<void(encounters::InstalledEncounter)> tryPlay_;
    HWND window_ = nullptr, returnTo_ = nullptr;
    HWND list_ = nullptr, intro_ = nullptr, hint_ = nullptr, choose_ = nullptr, paste_ = nullptr;
    bool error_ = false, fitting_ = false;
    std::vector<Row> rows_;
    std::filesystem::path pendingDrop_;
    int scroll_ = 0;
    bool dragOver_ = false, ole_ = false, dropRegistered_ = false, tryAvailable_ = false, boxFits_ = true, confirming_ = false;
    ULONGLONG copiedUntil_ = 0;
};
