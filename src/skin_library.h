#pragma once

#include "skin_spec.h"

#include <filesystem>
#include <memory>

using Skin = std::shared_ptr<const cat::SkinSpec>;
using Perch = std::shared_ptr<const cat::PerchSpec>;

template<class Spec>
struct LibraryEntry {
    std::string id;
    std::shared_ptr<const Spec> skin;
};

template<class Spec>
class ArtLibrary {
public:
    using Entry = LibraryEntry<Spec>;
    ArtLibrary();
    explicit ArtLibrary(std::filesystem::path directory);
    std::shared_ptr<const Spec> Find(std::string_view id) const;
    const std::vector<Entry>& Builtins() const { return builtin_; }
    const std::vector<Entry>& CustomSkins() const { return custom_; }
    std::optional<Entry> Import(std::string_view text, std::wstring& error);
    bool Delete(std::string_view id);
    static std::wstring Guide();

private:
    std::filesystem::path directory_;
    std::vector<Entry> builtin_, custom_;
};

using SkinLibrary = ArtLibrary<cat::SkinSpec>;
using SkinEntry = SkinLibrary::Entry;
using PerchLibrary = ArtLibrary<cat::PerchSpec>;

std::optional<std::string> ReadSkinFile(const std::filesystem::path& path, std::wstring& error);
bool IsSkinFile(const std::filesystem::path& path);
std::filesystem::path ExecutablePath();
void RegisterSkinAssociation();
void RegisterDocumentAssociation(std::wstring_view extension, std::wstring_view fileType, const wchar_t* name);
