#include "encounter_library.h"
#include "atomic_write.h"
#include <sstream>
#include "skin_resources.h"

#include <shlobj.h>
#include <winrt/base.h>

#include <algorithm>
#include <array>
#include <fstream>

namespace encounters {
namespace {

std::filesystem::path RoamingEncounters() {
    PWSTR path = nullptr;
    if (FAILED(SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr, &path))) return {};
    const std::unique_ptr<wchar_t, decltype(&CoTaskMemFree)> folder(path, CoTaskMemFree);
    return std::filesystem::path(folder.get()) / L"meltycat" / L"encounters";
}

// The id grammar also permits names like "con". Use verbatim absolute paths for library files.
std::filesystem::path LiteralPath(const std::filesystem::path& path) {
    if (!path.is_absolute() || path.native().compare(0, 4, L"\\\\?\\") == 0) return path;
    const auto native = std::filesystem::path(path).make_preferred().native();
    if (native.compare(0, 2, L"\\\\") == 0) return L"\\\\?\\UNC\\" + native.substr(2);
    return L"\\\\?\\" + native;
}

bool BuiltInId(std::wstring_view id) {
    return id == L"cardboard" || id == L"crab" || id == L"paper-ball";
}

// Guests in this list are on until switched off, which is saved as their id after a '-'.
constexpr std::array<std::wstring_view, 2> startOn{L"cardboard", L"paper-ball"};

} // namespace

bool IsEncounterFile(const std::filesystem::path& path) {
    return CompareStringOrdinal(path.extension().c_str(), -1, encounterExtension, -1, TRUE) == CSTR_EQUAL;
}

std::optional<std::string> ReadEncounterFile(const std::filesystem::path& path, std::wstring& error) {
    const auto file = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_DELETE, nullptr,
                                  OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
    if (file == INVALID_HANDLE_VALUE) {
        error = L"couldn't open the file";
        return std::nullopt;
    }
    const winrt::handle handle(file);
    BY_HANDLE_FILE_INFORMATION info{};
    if (GetFileType(file) != FILE_TYPE_DISK || !GetFileInformationByHandle(file, &info) ||
        (info.dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT))) {
        error = L"expected a regular file";
        return std::nullopt;
    }
    if (info.nFileSizeHigh || info.nFileSizeLow > maxEncounterBytes) {
        error = L"file too large: over 64 KB";
        return std::nullopt;
    }
    std::string bytes(info.nFileSizeLow, '\0');
    DWORD length = 0;
    if (!ReadFile(file, bytes.data(), info.nFileSizeLow, &length, nullptr) || length != bytes.size()) {
        error = L"couldn't read the file";
        return std::nullopt;
    }
    return bytes;
}

Library::Library(Preferences& settings) : Library(RoamingEncounters(), settings) {}

Library::Library(std::filesystem::path directory, Preferences& settings)
    : directory_(LiteralPath(directory)), settings_(settings) {
    for (const auto resource : {ID_CRAB_ENCOUNTER, ID_PAPER_BALL}) {
        if (auto encounter = LoadBuiltInEncounter(resource)) {
            builtIns_.push_back(std::make_shared<EncounterFile>(std::move(*encounter)));
        }
    }
    auto box = std::make_shared<EncounterFile>();
    box->metadata.id = L"cardboard";
    box->metadata.names = {
        {L"en", L"Box"}, {L"zh-CN", L"纸箱"}, {L"zh-TW", L"紙箱"}, {L"ja", L"段ボール"},
        {L"ko", L"상자"}, {L"es", L"Caja"}, {L"fr", L"Carton"}, {L"ru", L"Коробка"},
        {L"th", L"กล่อง"}, {L"vi", L"Hộp giấy"}, {L"de", L"Karton"}, {L"id", L"Kardus"},
        {L"pt", L"Caixa"}, {L"tr", L"Kutu"}, {L"it", L"Scatola"}};
    box->metadata.descriptions = {
        {L"en", L"A box turns up and the cat bites it. Grab the box while it bites and feed it to its mouth."},
        {L"zh-CN", L"有个纸箱送上门，小猫会咬上几口。趁它咬的时候抓住纸箱，左右喂到它嘴边。"}};
    builtIns_.push_back(box);
    for (const auto id : startOn) enabled_.emplace(id);
    std::istringstream input(settings_.Read("encounters-enabled"));
    for (std::string line; std::getline(input, line, ',');) {
        if (!line.empty() && line.back() == '\r') line.pop_back();
        const std::wstring id(line.begin(), line.end());
        // No imported id can start with a '-'.
        if (!id.empty() && id.front() == L'-') enabled_.erase(id.substr(1));
        else if (id != L"crab" && IsEncounterId(id)) enabled_.insert(id);
    }
    Reload();
}

std::filesystem::path Library::Path(std::wstring_view id) const {
    return directory_ / (std::wstring(id) + encounterExtension);
}

void Library::Reload() {
    entries_ = builtIns_;
    if (directory_.empty()) {
        RefreshTrashListener();
        return;
    }
    std::error_code ec;
    for (std::filesystem::directory_iterator it(directory_, ec), end; !ec && it != end; it.increment(ec)) {
        const auto& path = it->path();
        if (path.extension() != encounterExtension) continue;
        const auto id = path.stem().native();
        if (!IsEncounterId(id) || BuiltInId(id)) continue;
        std::wstring error;
        const auto bytes = ReadEncounterFile(path, error);
        auto encounter = bytes ? ParseEncounter(*bytes, error) : std::nullopt;
        if (encounter && encounter->metadata.id == id) {
            entries_.push_back(std::make_shared<EncounterFile>(std::move(*encounter)));
        }
    }
    std::sort(entries_.begin() + builtIns_.size(), entries_.end(), [](const auto& a, const auto& b) {
        return a->metadata.id < b->metadata.id;
    });
    RefreshTrashListener();
}

InstalledEncounter Library::Find(std::wstring_view id) const {
    const auto it = std::find_if(entries_.begin(), entries_.end(), [id](const auto& entry) {
        return entry->metadata.id == id;
    });
    return it == entries_.end() ? nullptr : *it;
}

void Library::RefreshTrashListener() {
    const auto first = [&](auto from, auto to) {
        const auto it = std::find_if(from, to, [&](const auto& entry) {
            return entry->scripted && Enabled(entry->metadata.id);
        });
        return it == to ? InstalledEncounter{} : *it;
    };
    // Imported ones by id, then the built-in ones (CONTRACT.md 5.5).
    const auto imported = entries_.begin() + builtIns_.size();
    trashListener_ = first(imported, entries_.end());
    if (!trashListener_) trashListener_ = first(entries_.begin(), imported);
}

bool Library::WriteEnabled(const EnabledIds& ids) const {
    std::string bytes;
    const auto add = [&](const std::wstring& id) {
        if (!bytes.empty()) bytes.push_back(',');
        bytes += winrt::to_string(winrt::hstring(id));
    };
    for (const auto id : startOn) if (!ids.count(id)) add(L"-" + std::wstring(id));
    for (const auto& id : ids) add(id);
    return settings_.Save("encounters-enabled", bytes);
}

bool Library::SetEnabled(std::wstring_view id, bool on) {
    if (id == L"crab" || !Find(id)) return false;
    if (Enabled(id) == on) return true;
    auto ids = enabled_;
    if (on) ids.emplace(id);
    else ids.erase(std::wstring(id));
    if (!WriteEnabled(ids)) return false;
    enabled_ = std::move(ids);
    RefreshTrashListener();
    return true;
}

bool Library::Save(const EncounterFile& encounter, std::string_view bytes, bool update, std::wstring& error) {
    const auto& id = encounter.metadata.id;
    if (!IsEncounterId(id) || BuiltInId(id) || !encounter.scripted || update != static_cast<bool>(Find(id))) {
        error = L"id: the library changed";
        return false;
    }
    std::error_code folderError;
    if (!directory_.empty()) std::filesystem::create_directories(directory_, folderError);
    if (directory_.empty() || folderError) {
        error = L"couldn't create the encounters folder";
        return false;
    }
    const auto path = Path(id);
    if (!AtomicWrite(path, bytes, update)) {
        error = L"couldn't save the encounter file";
        return false;
    }
    if (!update && !Enabled(id)) {
        auto ids = enabled_;
        ids.insert(id);
        if (!WriteEnabled(ids)) {
            const bool rolledBack = DeleteFileW(path.c_str()) != FALSE;
            error = rolledBack ? L"couldn't save the encounter switch"
                               : L"couldn't save the switch or roll back the new file";
            Reload();
            return false;
        }
        enabled_ = std::move(ids);
    }
    Reload();
    return true;
}

bool Library::Remove(std::wstring_view id, std::wstring& error) {
    if (!IsEncounterId(id) || BuiltInId(id) || !Find(id)) {
        error = L"id: no imported encounter";
        return false;
    }
    const auto path = Path(id);
    auto staged = path;
    staged += L".remove.tmp";
    if (!MoveFileExW(path.c_str(), staged.c_str(), MOVEFILE_WRITE_THROUGH)) {
        error = L"couldn't remove the encounter file";
        return false;
    }
    auto ids = enabled_;
    ids.erase(std::wstring(id));
    if (Enabled(id) && !WriteEnabled(ids)) {
        const bool restored = MoveFileExW(staged.c_str(), path.c_str(), MOVEFILE_WRITE_THROUGH) != FALSE;
        error = restored ? L"couldn't save the encounter switch"
                         : L"couldn't save the switch or restore the file from .remove.tmp";
        Reload();
        return false;
    }
    if (!DeleteFileW(staged.c_str())) {
        const bool restored = MoveFileExW(staged.c_str(), path.c_str(), MOVEFILE_WRITE_THROUGH) != FALSE;
        const bool settingsRestored = !Enabled(id) || WriteEnabled(enabled_);
        error = restored && settingsRestored ? L"couldn't delete the encounter file"
                                             : L"couldn't delete the encounter file or fully restore the library";
        if (!settingsRestored) enabled_ = std::move(ids);
        Reload();
        return false;
    }
    enabled_ = std::move(ids);
    Reload();
    return true;
}

} // namespace encounters
