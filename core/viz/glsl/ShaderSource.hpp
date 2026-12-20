#pragma once
#include <android/asset_manager.h>

#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <vector>

namespace geode::viz {

class ShaderSource {
public:
    explicit ShaderSource(AAssetManager* assets) : assets_(assets), libraries_(std::make_shared<Libraries>()) {}

    // Reads shaders/<name> from the APK and resolves its //#include lines; nullopt when the asset is missing.
    std::optional<std::string> load(const std::string& name, std::string* error) const;
    std::optional<std::string> readAsset(const std::string& path) const;
    std::optional<std::string> resolveIncludes(const std::string& source, std::string* error) const;

private:
    static bool isIncludeName(const std::string& name);
    // Recurses into an included lib's own //#include lines; `visited` guards
    // against a cycle between lib_* files.
    std::optional<std::string> resolveIncludes(const std::string& source, std::string* error,
                                                std::vector<std::string>& visited) const;

    // The include libraries read so far: every style includes the same few, and a scene's sources are resolved once
    // per build attempt, so each is read from the APK once. Shared by copies; an APK asset never changes.
    struct Libraries {
        std::mutex lock;
        std::map<std::string, std::string> text;
    };
    std::optional<std::string> library(const std::string& name) const;

    AAssetManager* assets_;
    std::shared_ptr<Libraries> libraries_;
};

}  // namespace geode::viz
