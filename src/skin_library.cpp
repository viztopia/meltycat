#include "skin_library.h"
#include "skin_resources.h"

#include <shlobj.h>
#include <winrt/base.h>

#include <algorithm>
#include <chrono>
#include <fstream>
#include <stdexcept>

namespace {

constexpr char customPrefix[] = "custom:";
constexpr wchar_t skinExtension[] = L".meltycat";

struct Builtin { const char* id; WORD resource; };

template<class Spec> struct Art;
template<> struct Art<cat::SkinSpec> {
    static constexpr auto parse = cat::ParseSkin;
    static constexpr auto extension = skinExtension;
    static constexpr auto folder = L"skins";
    static constexpr Builtin builtins[]{
        {"ragdoll", ID_SKIN_RAGDOLL}, {"ragdoll-mix", ID_SKIN_RAGDOLL_MIX}, {"maine-coon", ID_SKIN_MAINE_COON},
        {"siberian", ID_SKIN_SIBERIAN}, {"orange-tabby", ID_SKIN_ORANGE_TABBY}, {"black", ID_SKIN_BLACK},
        {"li-hua", ID_SKIN_LI_HUA}, {"classic-tuxedo", ID_SKIN_CLASSIC_TUXEDO}, {"tuxedo", ID_SKIN_TUXEDO}
    };
};

template<> struct Art<cat::PerchSpec> {
    static constexpr auto parse = cat::ParsePerch;
    static constexpr auto extension = L".meltyperch";
    static constexpr auto folder = L"perches";
    static constexpr Builtin builtins[]{
        {"maple", ID_PERCH_MAPLE}, {"honey", ID_PERCH_HONEY}, {"dipped", ID_PERCH_DIPPED},
        {"branch", ID_PERCH_BRANCH}, {"sisal", ID_PERCH_SISAL}, {"bark", ID_PERCH_BARK}
    };
};

std::string_view Resource(WORD id) {
    const auto resource = FindResourceW(nullptr, MAKEINTRESOURCEW(id), RT_RCDATA);
    if (!resource) return {};
    const auto data = LoadResource(nullptr, resource);
    if (!data) return {};
    const auto bytes = static_cast<const char*>(LockResource(data));
    return bytes ? std::string_view(bytes, SizeofResource(nullptr, resource)) : std::string_view();
}

std::filesystem::path CustomDirectory() {
    PWSTR path = nullptr;
    if (FAILED(SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr, &path))) return {};
    const std::filesystem::path result(path);
    CoTaskMemFree(path);
    return result / L"meltycat";
}

std::optional<std::string> CustomId(const std::filesystem::path& path, const wchar_t* extension) {
    if (CompareStringOrdinal(path.extension().c_str(), -1, extension, -1, TRUE) != CSTR_EQUAL) return std::nullopt;
    const auto name = path.stem().native();
    if (name.size() <= 5 || name.compare(0, 5, L"skin-") != 0 ||
        name.find_first_not_of(L"0123456789", 5) != std::wstring::npos) return std::nullopt;
    return customPrefix + winrt::to_string(name);
}

} // namespace

bool IsSkinFile(const std::filesystem::path& path) {
    for (const auto ext : {L".meltycat", L".meltyperch", L".json"})
        if (CompareStringOrdinal(path.extension().c_str(), -1, ext, -1, TRUE) == CSTR_EQUAL) return true;
    return false;
}

std::filesystem::path ExecutablePath() {
    std::wstring executable(32768, L'\0');
    const DWORD size = GetModuleFileNameW(nullptr, executable.data(), static_cast<DWORD>(executable.size()));
    if (size == 0 || size >= executable.size()) return {};
    executable.resize(size);
    return executable;
}

void RegisterDocumentAssociation(std::wstring_view extension, std::wstring_view fileType, const wchar_t* name) {
    const auto executable = ExecutablePath();
    if (executable.empty()) return;
    const std::wstring type(fileType);
    const std::wstring extensionName(extension);
    const std::wstring typeKey = L"Software\\Classes\\" + type;
    const std::wstring commandKey = typeKey + L"\\shell\\open\\command";
    const std::wstring extensionKey = L"Software\\Classes\\" + extensionName;
    const std::wstring openWithKey = extensionKey + L"\\OpenWithProgids";
    const std::wstring command = L"\"" + executable.native() + L"\" \"%1\"";
    const auto setText = [](const std::wstring& key, const std::wstring& text) {
        return RegSetKeyValueW(HKEY_CURRENT_USER, key.c_str(), nullptr, REG_SZ,
                              text.c_str(), static_cast<DWORD>((text.size() + 1) * sizeof(wchar_t))) == ERROR_SUCCESS;
    };
    if (!setText(typeKey, name) || !setText(commandKey, command)) return;
    RegSetKeyValueW(HKEY_CURRENT_USER, openWithKey.c_str(), type.c_str(), REG_NONE, nullptr, 0);

    // Register an initial handler only when the extension has no existing default.
    DWORD existingBytes = 0;
    const auto existing = RegGetValueW(HKEY_CLASSES_ROOT, extensionName.c_str(), nullptr, RRF_RT_ANY,
                                       nullptr, nullptr, &existingBytes);
    if (existing == ERROR_FILE_NOT_FOUND || (existing == ERROR_SUCCESS && existingBytes <= sizeof(wchar_t))) {
        setText(extensionKey, type);
    }
    SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nullptr, nullptr);
}

void RegisterSkinAssociation() {
    RegisterDocumentAssociation(skinExtension, L"meltycat.skin", L"meltycat skin");
}

std::optional<std::string> ReadSkinFile(const std::filesystem::path& path, std::wstring& error) {
    std::ifstream file(path, std::ios::binary | std::ios::ate);
    if (!file) {
        error = L"couldn't open the file";
        return std::nullopt;
    }
    const auto size = static_cast<std::streamoff>(file.tellg());
    if (size < 0 || size > cat::maxSkinBytes) {
        error = size < 0 ? L"couldn't read the file" : L"file is larger than 512 KB";
        return std::nullopt;
    }
    std::string bytes(static_cast<std::size_t>(size), '\0');
    if (!file.seekg(0).read(bytes.data(), size) || file.peek() != EOF) {
        error = L"couldn't read the file";
        return std::nullopt;
    }
    return bytes;
}

template<class Spec>
ArtLibrary<Spec>::ArtLibrary() : ArtLibrary([] {
    auto path = CustomDirectory();
    if (!path.empty()) path /= Art<Spec>::folder;
    return path;
}()) {}

template<class Spec>
ArtLibrary<Spec>::ArtLibrary(std::filesystem::path directory) : directory_(std::move(directory)) {
    std::wstring error;
    for (const auto& builtin : Art<Spec>::builtins) {
        auto skin = Art<Spec>::parse(Resource(builtin.resource), error);
        if (!skin) throw std::runtime_error("Invalid built-in resource: " + std::string(builtin.id));
        builtin_.push_back({builtin.id, std::make_shared<Spec>(std::move(*skin))});
    }

    if (directory_.empty()) return;
    std::error_code ec;
    for (std::filesystem::directory_iterator it(directory_, ec), end; !ec && it != end; it.increment(ec)) {
        const auto id = CustomId(it->path(), Art<Spec>::extension);
        if (!id) continue;
        const auto text = ReadSkinFile(it->path(), error);
        if (!text) continue;
        auto skin = Art<Spec>::parse(*text, error);
        if (skin) custom_.push_back({*id, std::make_shared<Spec>(std::move(*skin))});
    }
    std::sort(custom_.begin(), custom_.end(), [](const Entry& a, const Entry& b) { return a.id < b.id; });
}

template<class Spec>
std::shared_ptr<const Spec> ArtLibrary<Spec>::Find(std::string_view id) const {
    const auto& entries = id.substr(0, sizeof(customPrefix) - 1) == customPrefix ? custom_ : builtin_;
    const auto entry = std::find_if(entries.begin(), entries.end(), [id](const Entry& item) {
        return item.id == id;
    });
    return entry == entries.end() ? nullptr : entry->skin;
}

template<class Spec>
std::optional<LibraryEntry<Spec>> ArtLibrary<Spec>::Import(std::string_view text, std::wstring& error) {
    auto skin = Art<Spec>::parse(text, error);
    if (!skin) return std::nullopt;
    std::error_code ec;
    if (!directory_.empty()) std::filesystem::create_directories(directory_, ec);
    if (directory_.empty() || ec) {
        error = L"couldn't create the import folder";
        return std::nullopt;
    }

    using namespace std::chrono;
    auto millis = duration_cast<milliseconds>(system_clock::now().time_since_epoch()).count();
    for (;;) {
        const auto name = L"skin-" + std::to_wstring(millis++);
        const auto path = directory_ / (name + Art<Spec>::extension);
        const auto temporary = directory_ / (name + L".tmp");
        HANDLE file = CreateFileW(temporary.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW,
                                  FILE_ATTRIBUTE_NORMAL, nullptr);
        if (file == INVALID_HANDLE_VALUE) {
            if (GetLastError() == ERROR_FILE_EXISTS) continue;
            break;
        }
        DWORD written = 0;
        const bool saved = WriteFile(file, text.data(), static_cast<DWORD>(text.size()), &written, nullptr) &&
                           written == text.size();
        CloseHandle(file);
        if (saved && MoveFileExW(temporary.c_str(), path.c_str(), MOVEFILE_WRITE_THROUGH)) {
            Entry entry{customPrefix + winrt::to_string(name), std::make_shared<Spec>(std::move(*skin))};
            custom_.push_back(entry);
            return entry;
        }
        const DWORD failure = GetLastError();
        DeleteFileW(temporary.c_str());
        if (!saved || (failure != ERROR_FILE_EXISTS && failure != ERROR_ALREADY_EXISTS)) break;
    }
    error = L"couldn't save the file";
    return std::nullopt;
}

template<class Spec>
bool ArtLibrary<Spec>::Delete(std::string_view id) {
    const auto entry = std::find_if(custom_.begin(), custom_.end(), [id](const Entry& item) {
        return item.id == id;
    });
    if (entry == custom_.end()) return false;
    const auto name = winrt::to_hstring(id.substr(sizeof(customPrefix) - 1));
    const auto path = directory_ / (std::wstring(name) + Art<Spec>::extension);
    if (!DeleteFileW(path.c_str()) && GetLastError() != ERROR_FILE_NOT_FOUND) return false;
    custom_.erase(entry);
    return true;
}

template<class Spec>
std::wstring ArtLibrary<Spec>::Guide() {
    if constexpr (std::is_same_v<Spec, cat::PerchSpec>)
        return std::wstring(winrt::to_hstring(Resource(ID_PERCH_GUIDE)));
    std::string text(Resource(ID_SKIN_GUIDE));
    const auto append = [&](const char* title, WORD id) {
        text += "\n\n## Appendix: ";
        text += title;
        text += "\n\n```json\n";
        text += Resource(id);
        if (text.back() != '\n') text += '\n';
        text += "```\n";
    };
    append("shorthair template (li-hua)", ID_SKIN_LI_HUA);
    append("longhair template (ragdoll)", ID_SKIN_RAGDOLL);
    return std::wstring(winrt::to_hstring(text));
}


template class ArtLibrary<cat::SkinSpec>;
template class ArtLibrary<cat::PerchSpec>;
