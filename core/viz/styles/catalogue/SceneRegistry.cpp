#include "viz/styles/catalogue/SceneRegistry.hpp"

#include "viz/styles/catalogue/Catalogue.hpp"
#include "viz/styles/acid/AcidScene.hpp"
#include "viz/sparks/SparkLayer.hpp"
#include "viz/styles/burst/BurstScene.hpp"
#include "viz/styles/fluid/CurlFlowScene.hpp"
#include "viz/styles/cymatics/CymaticsScene.hpp"
#include "viz/styles/fluid/FluidScene.hpp"
#include "viz/styles/life/LifeScene.hpp"
#include "viz/styles/mycelium/MycoScene.hpp"
#include "viz/styles/shader/ShaderScene.hpp"
#include "viz/styles/silk/SilkScene.hpp"
#include "viz/styles/catalogue/StyleCatalog.hpp"
#include "viz/styles/solids/TumbleScene.hpp"

namespace geode::viz {

// Which ids exist, which are fragment styles and how they turn is the catalogue's (viz/styles/catalogue/Catalogue);
// the registry only builds the scene an id names.

bool SceneRegistry::isShaderStyle(const std::string& id) { return catalogue::isShaderStyle(id); }

float SceneRegistry::spinRate(const std::string& id) { return catalogue::spinRate(id); }

bool SceneRegistry::knows(const std::string& id) const { return catalogue::knows(id); }

std::vector<std::string> SceneRegistry::availableIds() const { return catalogue::allIds(); }

std::unique_ptr<Scene> SceneRegistry::create(const std::string& id, const std::string& quadVert) const {
    if (catalogue::isShaderStyle(id)) {
        std::string error;
        const auto fragment = loader_.assets.load(id + "_frag.glsl", &error);
        if (!fragment) {
            host_.onShaderError(error);
            return nullptr;
        }
        std::string vertex = quadVert;
        if (const auto raw = loader_.assets.readAsset("shaders/" + id + "_vert.glsl")) {
            const auto own = loader_.assets.resolveIncludes(*raw, &error);
            if (!own) {
                host_.onShaderError(error);
                return nullptr;
            }
            vertex = *own;
        }
        auto scene = std::make_unique<ShaderScene>(id, vertex, *fragment, loader_.cache, host_);
        if (id == catalogue::kMorphWorld) {
            // Morph World's baked CC0 shapes and maps (core/viz/styles/shader/WorldAssets); without them the
            // style still draws, the mesh primitive as a sphere and no surface detail.
            const auto shapes = loader_.assets.readAsset("shaders/world_shapes.bin");
            const auto maps = loader_.assets.readAsset("shaders/world_textures.bin");
            if (shapes && maps) scene->setWorldAssets(*shapes, *maps);
        }
        if (SparkLayer::wantedBy(*fragment)) {
            if (const auto effect = loader_.assets.readAsset("effects/glass_sparks.efk")) {
                scene->setLayer(std::make_unique<SparkLayer>(loader_, host_, *effect));
            }
        }
        return scene;
    }
    if (const auto* style = styles::cymatics(id)) return std::make_unique<CymaticsScene>(*style, loader_, host_);
    if (const auto* style = styles::silk(id)) return std::make_unique<SilkScene>(*style, loader_, profile_, host_);
    if (const auto* style = styles::life(id)) return std::make_unique<LifeScene>(*style, loader_, host_);
    if (const auto* style = styles::acid(id)) return std::make_unique<AcidScene>(*style, loader_, host_);
    if (const auto* style = styles::myco(id)) return std::make_unique<MycoScene>(*style, loader_, host_);
    if (const auto* style = styles::fluid(id)) return std::make_unique<FluidScene>(*style, loader_, host_);
    switch (catalogue::kindOf(id)) {
        case catalogue::Kind::CurlFlow: return std::make_unique<CurlFlowScene>(loader_, host_);
        case catalogue::Kind::Burst: return std::make_unique<BurstScene>(loader_, host_);
        case catalogue::Kind::Solids: return std::make_unique<TumbleScene>(loader_, host_);
        default: return nullptr;
    }
}

}  // namespace geode::viz
