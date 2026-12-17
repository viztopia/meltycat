#pragma once

#include <filesystem>
#include <map>
#include <string>
#include <string_view>

class Preferences {
public:
    static Preferences Open();
    Preferences(std::filesystem::path roaming, std::filesystem::path local,
                const std::filesystem::path& startup = {});
    std::string Read(const std::string& key) const;
    bool Save(const std::string& key, std::string_view value);

private:
    using Values = std::map<std::string, std::string>;
    std::filesystem::path file_, local_;
    Values values_;
    bool writable_ = false;
};
