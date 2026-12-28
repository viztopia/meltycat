#pragma once

#include <windows.h>
#include <ole2.h>
#include <shellapi.h>
#include <filesystem>
#include <functional>
#include <utility>

namespace file_drop {

constexpr UINT overDropMessage = WM_APP + 1;
constexpr UINT importDropMessage = WM_APP + 2;

inline std::filesystem::path DroppedFile(HDROP drop) {
    if (DragQueryFileW(drop, 0xffffffff, nullptr, 0) != 1) return {};
    const auto length = DragQueryFileW(drop, 0, nullptr, 0);
    if (!length || length >= 32768) return {};
    std::wstring path(length + 1, L'\0');
    if (DragQueryFileW(drop, 0, path.data(), length + 1) != length) return {};
    path.resize(length);
    return path;
}

class FileDrop final : public IDropTarget {
public:
    using Accept = bool (*)(const std::filesystem::path&);
    FileDrop(HWND window, Accept accept, std::function<void(std::filesystem::path)> import)
        : window_(window), accept_(accept), import_(std::move(import)) {}

    HRESULT STDMETHODCALLTYPE QueryInterface(REFIID iid, void** result) override {
        if (!result) return E_POINTER;
        *result = nullptr;
        if (iid != __uuidof(IUnknown) && iid != __uuidof(IDropTarget)) return E_NOINTERFACE;
        *result = static_cast<IDropTarget*>(this);
        AddRef();
        return S_OK;
    }
    ULONG STDMETHODCALLTYPE AddRef() override { return ++refs_; }
    ULONG STDMETHODCALLTYPE Release() override {
        const auto refs = --refs_;
        if (!refs) delete this;
        return refs;
    }
    HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* object, DWORD keys, POINTL point, DWORD* effect) override {
        const auto drop = Read(object);
        acceptable_ = accept_(drop);
        return DragOver(keys, point, effect);
    }
    HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL, DWORD* effect) override {
        *effect = acceptable_ ? *effect & DROPEFFECT_COPY : DROPEFFECT_NONE;
        SendMessageW(window_, overDropMessage, *effect != DROPEFFECT_NONE, 0);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE DragLeave() override {
        SendMessageW(window_, overDropMessage, FALSE, 0);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE Drop(IDataObject* object, DWORD, POINTL, DWORD* effect) override {
        DragLeave();
        auto file = Read(object);
        *effect = accept_(file) ? *effect & DROPEFFECT_COPY : DROPEFFECT_NONE;
        if (*effect) import_(std::move(file));
        return S_OK;
    }

private:
    static std::filesystem::path Read(IDataObject* object) {
        FORMATETC format{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
        STGMEDIUM medium{};
        if (!object || FAILED(object->GetData(&format, &medium))) return {};
        const auto file = DroppedFile(static_cast<HDROP>(medium.hGlobal));
        ReleaseStgMedium(&medium);
        return file;
    }

    HWND window_;
    Accept accept_;
    std::function<void(std::filesystem::path)> import_;
    ULONG refs_ = 1;
    bool acceptable_ = false;
};

inline bool Register(HWND window, FileDrop::Accept accept, std::function<void(std::filesystem::path)> import) {
    auto target = new FileDrop(window, accept, std::move(import));
    const bool registered = SUCCEEDED(RegisterDragDrop(window, target));
    target->Release();
    return registered;
}

} // namespace file_drop
