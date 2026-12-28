#pragma once

#include "tray_menu.h"

#include <functional>

class SkinWindow {
public:
    SkinWindow(SkinLibrary& library, TrayMenu& menu, std::function<void()> changed);
    ~SkinWindow();

    HWND Handle() const { return window_; }
    void Show(const std::filesystem::path& file = {}, bool perchTab = false);
    void Refresh();
    bool HandleKey(MSG& message);

private:
    static LRESULT CALLBACK WindowProc(HWND window, UINT message, WPARAM wParam, LPARAM lParam);
    LRESULT OnMessage(UINT message, WPARAM wParam, LPARAM lParam);
    void Layout();
    void Paint(HDC dc);
    void DrawControl(const DRAWITEMSTRUCT& item);
    void Select(size_t index);
    void Browse(int step);
    void ShowChoices();
    struct Choice {
        std::string id;
        std::wstring title;
        bool imported;
    };
    std::vector<Choice> choices_;
    size_t current_ = 0;
    void ChooseFile();
    void ImportFile(const std::filesystem::path& path);
    void ImportText(std::string_view text);
    void Paste();
    void CopyGuide();
    void DeleteSelected();
    void Status(std::wstring_view text, bool error = false);
    bool perchTab_ = false;
    HWND catTab_ = nullptr, shelfTab_ = nullptr;

    SkinLibrary& library_;
    TrayMenu& menu_;
    std::function<void()> changed_;
    HWND window_ = nullptr;
    HWND previous_ = nullptr, next_ = nullptr;
    HWND choose_ = nullptr, paste_ = nullptr, guide_ = nullptr;
    HWND skinsPage_ = nullptr, list_ = nullptr, remove_ = nullptr;
    std::wstring status_;
    bool error_ = false;
    bool ole_ = false, dropRegistered_ = false, dragOver_ = false;
    std::filesystem::path pendingDrop_;
};
