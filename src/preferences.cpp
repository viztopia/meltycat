#include "preferences.h"
#include "atomic_write.h"
#include "skin_library.h"

#include <shlobj.h>
#include <algorithm>
#include <fstream>
#include <memory>

namespace fs = std::filesystem;

namespace {

fs::path StartupDirectory() {
    wchar_t command[32768]{};
    DWORD bytes = sizeof(command);
    if (RegGetValueW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Run",
                     L"meltycat", RRF_RT_REG_SZ | RRF_RT_REG_EXPAND_SZ, nullptr, command, &bytes)
        != ERROR_SUCCESS) return {};
    std::wstring path(command);
    if (!path.empty() && path.front() == L'"') path = path.substr(1, path.find(L'"', 1) - 1);
    const fs::path exe(path);
    return exe.is_absolute() ? exe.parent_path() : fs::path{};
}

fs::path Legacy(const fs::path& folder, const std::string& key) {
    return folder / ("meltycat-" + key + ".txt");
}

bool LoadLegacy(const fs::path& folder, std::map<std::string, std::string>& values) {
    if (folder.empty()) return true;
    for (const std::string key : {"skin", "size", "language", "poof", "encounters", "music", "atmosphere",
                                  "update-check", "last-update-check", "encounters-enabled",
                                  "perch", "perch-mode", "perch-spot"}) {
        const auto path = Legacy(folder, key);
        std::error_code error;
        if (!fs::exists(path, error)) {
            if (error) return false;
            continue;
        }
        std::ifstream input(path);
        if (!input) return false;
        auto& value = values[key];
        input >> value;
        if (key == "encounters-enabled") {
            for (std::string id; input >> id;) value += "," + id;
        }
        if (input.bad()) return false;
    }
    return true;
}

bool Write(const fs::path& file, const std::map<std::string, std::string>& values, bool replace) {
    std::string bytes;
    for (const auto& [key, value] : values) bytes += key + "=" + value + "\n";
    return AtomicWrite(file, bytes, replace);
}

} // namespace

Preferences Preferences::Open() {
    PWSTR raw = nullptr;
    SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr, &raw);
    const std::unique_ptr<wchar_t, decltype(&CoTaskMemFree)> folder(raw, CoTaskMemFree);
    // App construction precedes RefreshStartupRegistration, which changes the Run target.
    return Preferences(raw ? fs::path(raw) : fs::path{}, ExecutablePath().parent_path(), StartupDirectory());
}

Preferences::Preferences(fs::path roaming, fs::path local, const fs::path& startup)
    : local_(std::move(local)) {
    if (roaming.empty()) {
        writable_ = !local_.empty() && LoadLegacy(local_, values_);
        return;
    }
    file_ = roaming / L"meltycat" / L"settings.txt";
    std::error_code error;
    if (fs::exists(file_, error)) {
        std::ifstream input(file_, std::ios::binary);
        for (std::string line; std::getline(input, line);) {
            if (!line.empty() && line.back() == '\r') line.pop_back();
            if (line.empty()) continue;
            const auto equal = line.find('=');
            if (!equal || equal == std::string::npos) return; // Never overwrite a malformed file.
            values_[line.substr(0, equal)] = line.substr(equal + 1);
        }
        writable_ = input.eof() && !input.bad();
        return;
    }
    if (error || !LoadLegacy(local_, values_)) return;
    if (values_.empty() && startup != local_ && !LoadLegacy(startup, values_)) return;
    fs::create_directories(file_.parent_path(), error);
    // Even an empty file records that migration has completed.
    writable_ = !error && Write(file_, values_, false);
}

std::string Preferences::Read(const std::string& key) const {
    const auto it = values_.find(key);
    return it == values_.end() ? std::string{} : it->second;
}

bool Preferences::Save(const std::string& key, std::string_view value) {
    if (!writable_ || value.find_first_of("\r\n") != std::string_view::npos) return false;
    auto next = values_;
    next[key] = value;
    if (file_.empty()) {
        auto bytes = next[key];
        if (key == "encounters-enabled") std::replace(bytes.begin(), bytes.end(), ',', '\n');
        if (!bytes.empty()) bytes += '\n';
        if (!AtomicWrite(Legacy(local_, key), bytes, true)) return false;
    } else if (!Write(file_, next, true)) return false;
    values_.swap(next);
    return true;
}
