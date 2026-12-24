#include "scene/object/GltfImport.hpp"

#include <algorithm>
#include <cstddef>
#include <cstdlib>
#include <cstring>
#include <iterator>
#include <memory>
#include <new>
#include <stdexcept>
#include <string_view>
#include <unordered_map>
#include <unordered_set>

#include "meshoptimizer.h"

// cgltf is header-only; this is the one translation unit that compiles its implementation.
#define CGLTF_IMPLEMENTATION
#include "cgltf.h"

namespace geode::scene::object {
namespace {

constexpr uint32_t kGlbMagic = 0x46546C67u;  // "glTF", little-endian

// EXT_meshopt_compression can expand a small file a long way; past this the file is treated as an
// attack on memory, not a model, whatever its size on disk. The decoded views are charged to the
// import's Ledger as well, where they share one budget with everything else the import holds.
constexpr std::size_t kMaxDecodedBytes = 256u * 1024u * 1024u;

// What meshopt_simplify and meshopt_simplifySloppy allocate while they run, as an upper estimate per
// vertex and per index (their remap, adjacency, quadric and collapse tables). The simplifier takes its
// memory from operator new, so this is charged before it runs rather than counted as it goes.
constexpr std::size_t kSimplifyBytesPerVertex = 128;
constexpr std::size_t kSimplifyBytesPerIndex = 32;

// #455's accept list: extensions the engine reads (meshopt, quantization, basisu textures, texture
// transform, handed on in each TextureSlot), plus two material ones that only simplify the
// shading the Scene's overlay pass already does.
constexpr std::string_view kAccepted[] = {
    "KHR_texture_basisu",    "EXT_meshopt_compression",         "KHR_mesh_quantization",
    "KHR_texture_transform", "KHR_materials_unlit",             "KHR_materials_emissive_strength",
};
constexpr std::string_view kDraco = "KHR_draco_mesh_compression";

bool isAccepted(std::string_view name) {
    return std::find(std::begin(kAccepted), std::end(kAccepted), name) != std::end(kAccepted);
}

// #455's ignore-with-warning list: the heavy KHR_materials_* (clearcoat, transmission, volume,
// sheen, iridescence, ...) and punctual lights. Each degrades to the core metal-rough material or to
// no light, which still draws the model recognisably, so even a file that marks one required is
// imported (with the warning) rather than refused: refusing would cost the user the whole model for
// a shading nuance the overlay pass would not draw anyway.
bool isIgnorable(std::string_view name) {
    return name.starts_with("KHR_materials_") || name == "KHR_lights_punctual";
}

struct DataFree {
    void operator()(cgltf_data* d) const { cgltf_free(d); }
};
using DataPtr = std::unique_ptr<cgltf_data, DataFree>;

// Every byte the import holds at once is charged here, so the budget is one number and not one per
// stage. cgltf allocates through alloc and free (cgltf_options.memory, which cgltf_free uses again);
// its free hands back only the pointer, so each block keeps its size in a header in front of it.
class Ledger {
public:
    explicit Ledger(std::size_t limit) : limit_(limit) {}

    bool charge(std::size_t bytes) {
        if (bytes > limit_ - used_) {
            exhausted_ = true;
            return false;
        }
        used_ += bytes;
        peak_ = std::max(peak_, used_);
        return true;
    }
    // `count` things of `each` bytes: the counts come from the file, so the product may not fit.
    bool charge(std::size_t count, std::size_t each) {
        if (each != 0 && count > SIZE_MAX / each) {
            exhausted_ = true;
            return false;
        }
        return charge(count * each);
    }
    void release(std::size_t bytes) { used_ -= std::min(bytes, used_); }
    // A charge was turned down, or the system had no memory for one that was let through.
    bool exhausted() const { return exhausted_; }
    std::size_t peak() const { return peak_; }

    static void* alloc(void* user, cgltf_size size) {
        auto* self = static_cast<Ledger*>(user);
        if (size > SIZE_MAX - kHeader || !self->charge(size + kHeader)) {
            self->exhausted_ = true;
            return nullptr;
        }
        void* block = std::malloc(size + kHeader);
        if (block == nullptr) {
            self->release(size + kHeader);
            self->exhausted_ = true;
            return nullptr;
        }
        std::memcpy(block, &size, sizeof(size));
        return static_cast<unsigned char*>(block) + kHeader;
    }

    static void free(void* user, void* ptr) {
        if (ptr == nullptr) return;
        void* block = static_cast<unsigned char*>(ptr) - kHeader;
        std::size_t size = 0;
        std::memcpy(&size, block, sizeof(size));
        static_cast<Ledger*>(user)->release(size + kHeader);
        std::free(block);
    }

private:
    static constexpr std::size_t kHeader = alignof(std::max_align_t);
    static_assert(kHeader >= sizeof(std::size_t));

    std::size_t limit_;
    std::size_t used_ = 0;
    std::size_t peak_ = 0;
    bool exhausted_ = false;
};

void refuse(ImportResult& r, Refusal code, std::string detail = {}) {
    r.refusals.push_back({code, std::move(detail)});
}

void warn(ImportResult& r, Warning code, std::string detail = {}) {
    r.warnings.push_back({code, std::move(detail)});
}

std::string countOf(uint64_t n, const char* what) { return std::to_string(n) + " " + what; }

// Decodes every EXT_meshopt_compression view into memory the view owns (cgltf_free releases it with
// the allocator the file was parsed with, hence the ledger's). After this every accessor reads plain
// data through cgltf_buffer_view_data, compressed or not. False with the ledger exhausted when the
// views are more than the import may hold; false without when the file is wrong.
bool decodeMeshopt(cgltf_data* data, Ledger& ledger) {
    std::size_t total = 0;
    for (cgltf_size i = 0; i < data->buffer_views_count; ++i) {
        cgltf_buffer_view& view = data->buffer_views[i];
        if (!view.has_meshopt_compression) continue;
        const cgltf_meshopt_compression& mc = view.meshopt_compression;
        if (mc.buffer == nullptr || mc.buffer->data == nullptr || mc.stride == 0) return false;
        if (mc.count > kMaxDecodedBytes / mc.stride) return false;
        const std::size_t bytes = mc.count * mc.stride;
        // The decoders trust their arguments: the compressed range must lie in its buffer, the view must be the
        // size it decodes to, and the stride and count must be what the mode and the filter ask for.
        if (mc.offset > mc.buffer->size || mc.size > mc.buffer->size - mc.offset) return false;
        if (view.size != bytes) return false;
        if (mc.mode == cgltf_meshopt_compression_mode_attributes && (mc.stride % 4 != 0 || mc.stride > 256)) return false;
        if (mc.mode != cgltf_meshopt_compression_mode_attributes && mc.stride != 2 && mc.stride != 4) return false;
        if (mc.mode == cgltf_meshopt_compression_mode_triangles && mc.count % 3 != 0) return false;
        if (mc.filter == cgltf_meshopt_compression_filter_octahedral && mc.stride != 4 && mc.stride != 8) return false;
        if (mc.filter == cgltf_meshopt_compression_filter_quaternion && mc.stride != 8) return false;
        if (mc.filter == cgltf_meshopt_compression_filter_exponential && mc.stride % 4 != 0) return false;
        total += bytes;
        if (total > kMaxDecodedBytes) return false;
        void* out = Ledger::alloc(&ledger, bytes > 0 ? bytes : 1);
        if (out == nullptr) return false;
        view.data = out;
        const auto* source = static_cast<const unsigned char*>(mc.buffer->data) + mc.offset;
        int rc = -1;
        switch (mc.mode) {
            case cgltf_meshopt_compression_mode_attributes:
                rc = meshopt_decodeVertexBuffer(out, mc.count, mc.stride, source, mc.size);
                break;
            case cgltf_meshopt_compression_mode_triangles:
                rc = meshopt_decodeIndexBuffer(out, mc.count, mc.stride, source, mc.size);
                break;
            case cgltf_meshopt_compression_mode_indices:
                rc = meshopt_decodeIndexSequence(out, mc.count, mc.stride, source, mc.size);
                break;
            default:
                return false;
        }
        if (rc != 0) return false;
        switch (mc.filter) {
            case cgltf_meshopt_compression_filter_octahedral: meshopt_decodeFilterOct(out, mc.count, mc.stride); break;
            case cgltf_meshopt_compression_filter_quaternion: meshopt_decodeFilterQuat(out, mc.count, mc.stride); break;
            case cgltf_meshopt_compression_filter_exponential: meshopt_decodeFilterExp(out, mc.count, mc.stride); break;
            default: break;
        }
    }
    return true;
}

bool readable(const cgltf_accessor* a) {
    // Sparse is not read: cgltf checks its indices against the stored bytes, not the ones meshopt unpacks,
    // and steps through its values by the base's stride, so either can lead outside the memory it was given.
    if (a == nullptr || a->is_sparse) return false;
    if (a->buffer_view == nullptr) return true;  // all zeros by the spec
    return a->buffer_view->data != nullptr || (a->buffer_view->buffer != nullptr && a->buffer_view->buffer->data != nullptr);
}

const cgltf_accessor* attribute(const cgltf_primitive& p, cgltf_attribute_type type, int index) {
    for (cgltf_size i = 0; i < p.attributes_count; ++i) {
        if (p.attributes[i].type == type && p.attributes[i].index == index) return p.attributes[i].data;
    }
    return nullptr;
}

bool drawsTriangles(const cgltf_primitive& p) {
    return p.type == cgltf_primitive_type_triangles || p.type == cgltf_primitive_type_triangle_strip ||
           p.type == cgltf_primitive_type_triangle_fan;
}

uint64_t primitiveTriangles(const cgltf_primitive& p) {
    const cgltf_accessor* pos = attribute(p, cgltf_attribute_type_position, 0);
    const uint64_t n = p.indices != nullptr ? p.indices->count : (pos != nullptr ? pos->count : 0);
    if (p.type == cgltf_primitive_type_triangles) return n / 3;
    return n >= 3 ? n - 2 : 0;
}

// `count` elements of `element` bytes, `stride` apart from `offset`, inside `size` bytes; nothing here overflows.
bool spans(cgltf_size size, cgltf_size offset, cgltf_size count, cgltf_size stride, cgltf_size element) {
    if (offset > size) return false;
    if (count == 0) return true;
    if (element > size - offset) return false;
    return stride == 0 || count - 1 <= (size - offset - element) / stride;
}

// Every view inside its buffer and every accessor inside its views. cgltf_validate sums the same numbers, which
// come from the file, without looking for overflow, and reads sparse indices before it has checked their view.
bool checkExtents(const cgltf_data* data) {
    for (cgltf_size i = 0; i < data->buffer_views_count; ++i) {
        const cgltf_buffer_view& v = data->buffer_views[i];
        if (v.buffer != nullptr && !spans(v.buffer->size, v.offset, v.size, 1, 1)) return false;
    }
    for (cgltf_size i = 0; i < data->accessors_count; ++i) {
        const cgltf_accessor& a = data->accessors[i];
        const cgltf_size element = cgltf_calc_size(a.type, a.component_type);
        if (a.buffer_view != nullptr && !spans(a.buffer_view->size, a.offset, a.count, a.stride, element)) return false;
        if (!a.is_sparse) continue;
        const cgltf_accessor_sparse& s = a.sparse;
        const cgltf_size index = cgltf_component_size(s.indices_component_type);
        if (s.indices_buffer_view == nullptr || s.values_buffer_view == nullptr ||
            !spans(s.indices_buffer_view->size, s.indices_byte_offset, s.count, index, index) ||
            !spans(s.values_buffer_view->size, s.values_byte_offset, s.count, element, element)) {
            return false;
        }
    }
    return true;
}

// Node counts, mesh and primitive counts and the depth of every parent chain, before anything walks them:
// cgltf_validate's own cycle check and cgltf_node_transform_world both climb a node's whole chain, so an
// unchecked chain of n nodes costs n² steps. cgltf has already given every node at most one parent, so the
// children over all nodes are no more than the nodes. False with the refusal added.
bool checkStructure(const cgltf_data* data, const ImportLimits& limits, ImportResult& r) {
    if (data->nodes_count > limits.maxNodes) {
        refuse(r, Refusal::TooComplex, countOf(data->nodes_count, "nodes"));
        return false;
    }
    uint64_t primitives = 0;
    for (cgltf_size i = 0; i < data->meshes_count && primitives <= limits.maxPrimitives; ++i) {
        primitives += data->meshes[i].primitives_count;
    }
    if (data->meshes_count > limits.maxPrimitives || primitives > limits.maxPrimitives) {
        refuse(r, Refusal::TooComplex, countOf(std::max<uint64_t>(data->meshes_count, primitives), "meshes or primitives"));
        return false;
    }
    for (cgltf_size i = 0; i < data->scenes_count; ++i) {
        if (data->scenes[i].nodes_count > limits.maxNodes) {
            refuse(r, Refusal::TooComplex, countOf(data->scenes[i].nodes_count, "scene nodes"));
            return false;
        }
    }

    // Per node, the nodes on its chain up to the root, itself included; 0 while unknown. Each climb stops
    // at the first node already known and then fills in what it passed, so all of them together touch
    // every node a constant number of times.
    std::vector<uint32_t> depth(data->nodes_count, 0);
    for (cgltf_size i = 0; i < data->nodes_count; ++i) {
        const cgltf_node* top = &data->nodes[i];
        uint32_t climbed = 0;
        while (top != nullptr && depth[static_cast<std::size_t>(top - data->nodes)] == 0 && climbed <= limits.maxNodeDepth) {
            ++climbed;
            top = top->parent;
        }
        const uint32_t above = top != nullptr ? depth[static_cast<std::size_t>(top - data->nodes)] : 0;
        if (climbed > limits.maxNodeDepth || above + climbed > limits.maxNodeDepth) {
            // Too deep, or a cycle, which has no root to reach: a chain longer than the file has nodes is one.
            cgltf_size chain = 0;
            for (const cgltf_node* n = &data->nodes[i]; n != nullptr && chain <= data->nodes_count; n = n->parent) ++chain;
            if (chain > data->nodes_count) {
                refuse(r, Refusal::Malformed, "node cycle");
            } else {
                refuse(r, Refusal::TooComplex, countOf(chain, "nodes deep"));
            }
            return false;
        }
        uint32_t at = above + climbed;
        for (const cgltf_node* n = &data->nodes[i]; climbed > 0; --climbed, n = n->parent) {
            depth[static_cast<std::size_t>(n - data->nodes)] = at--;
        }
    }
    return true;
}

// The primitives the default scene draws (every root when the file names no scene), each stored once,
// and one instance per node that places one. Every placement is counted (placed, and uses per primitive), but
// only the first `keep` are stored: the counts come from the file (a node per primitive per placement), and a
// model placed more often than that is refused, so nothing is allocated for the rest.
struct Gathered {
    std::vector<const cgltf_primitive*> prims;
    std::vector<uint64_t> uses;  // placements of each of prims
    std::vector<ModelInstance> instances;
    uint64_t placed = 0;
    uint64_t skippedNonTriangle = 0;
    bool overBudget = false;  // the walk was given up: more nodes, steps or pending work than the limits allow
};

// The walk holds its own limits, whatever checkStructure found: nodes visited, steps taken (a node or a
// primitive looked at is one) and nodes waiting on the stack. Past any of them it stops at once.
Gathered gather(const cgltf_data* data, uint64_t keep, const ImportLimits& limits) {
    Gathered g;
    // A primitive's index in prims, or why it is not there; judged once however many nodes place it.
    constexpr uint32_t kNotTriangles = UINT32_MAX;
    constexpr uint32_t kNoPositions = UINT32_MAX - 1;
    std::unordered_map<const cgltf_primitive*, uint32_t> meshOf;
    std::vector<const cgltf_node*> stack;
    const std::size_t maxPending = 2 * static_cast<std::size_t>(limits.maxNodes);
    const cgltf_scene* scene = data->scene != nullptr ? data->scene : (data->scenes_count > 0 ? &data->scenes[0] : nullptr);
    if ((scene != nullptr ? scene->nodes_count : data->nodes_count) > limits.maxNodes) {
        g.overBudget = true;
        return g;
    }
    // Everything goes on the stack in reverse, so it comes off in the file's order: instances are a
    // pre-order walk of the scene (roots in the scene's order, each node before its children, children
    // in their listed order). A plain push would hand them back reversed, and a caller that pairs an
    // instance with its node by position would read the wrong world matrix.
    if (scene != nullptr) {
        for (cgltf_size i = scene->nodes_count; i-- > 0;) stack.push_back(scene->nodes[i]);
    } else {
        for (cgltf_size i = data->nodes_count; i-- > 0;) {
            if (data->nodes[i].parent == nullptr) stack.push_back(&data->nodes[i]);
        }
    }
    // A node is walked once: a scene that lists a root twice (the schema forbids it) would otherwise walk
    // the whole subtree again for every two bytes of JSON.
    std::vector<uint8_t> seen(data->nodes_count, 0);
    uint64_t visited = 0;
    uint64_t steps = 0;
    // Iterative, so a hostile chain of nested nodes cannot overflow the stack.
    while (!stack.empty()) {
        const cgltf_node* node = stack.back();
        stack.pop_back();
        if (node == nullptr) continue;
        uint8_t& mark = seen[static_cast<std::size_t>(node - data->nodes)];
        if (mark != 0) continue;
        mark = 1;
        if (++visited > limits.maxNodes || ++steps > limits.maxTraversalSteps ||
            node->children_count > maxPending - std::min(stack.size(), maxPending)) {
            g.overBudget = true;
            return g;
        }
        for (cgltf_size i = node->children_count; i-- > 0;) stack.push_back(node->children[i]);
        if (node->mesh == nullptr) continue;
        // Worked out only for a node whose placement is stored: it climbs the node's whole parent chain.
        float world[16];
        bool haveWorld = false;
        for (cgltf_size p = 0; p < node->mesh->primitives_count; ++p) {
            if (++steps > limits.maxTraversalSteps) {
                g.overBudget = true;
                return g;
            }
            const cgltf_primitive* prim = &node->mesh->primitives[p];
            auto [it, added] = meshOf.try_emplace(prim, kNotTriangles);
            if (added && drawsTriangles(*prim)) {
                if (attribute(*prim, cgltf_attribute_type_position, 0) == nullptr) {
                    it->second = kNoPositions;
                } else {
                    it->second = static_cast<uint32_t>(g.prims.size());
                    g.prims.push_back(prim);
                    g.uses.push_back(0);
                }
            }
            if (it->second == kNotTriangles) ++g.skippedNonTriangle;
            if (it->second == kNotTriangles || it->second == kNoPositions) continue;
            ++g.uses[it->second];
            if (++g.placed > keep) continue;
            if (!haveWorld) {
                cgltf_node_transform_world(node, world);
                haveWorld = true;
            }
            ModelInstance inst;
            inst.mesh = it->second;
            std::memcpy(inst.world, world, sizeof(world));
            g.instances.push_back(inst);
        }
    }
    return g;
}

// Reads one primitive into a triangle list over its own vertices. False when the data is not what
// its accessors claim (unreadable, short, or an index past the last vertex: meshoptimizer trusts
// indices, so an unchecked one would read out of bounds), or with the ledger exhausted when it is more than
// the import may hold: the counts come from the file, so they are charged before anything is allocated
// for them.
bool readMesh(const cgltf_data* data, const cgltf_primitive& p, ModelMesh& m, Ledger& ledger) {
    const cgltf_accessor* pos = attribute(p, cgltf_attribute_type_position, 0);
    if (!readable(pos) || pos->type != cgltf_type_vec3) return false;
    const std::size_t vertices = pos->count;
    // Positions, normals and UVs: 8 floats a vertex. Then the index list, 4 bytes an entry.
    constexpr std::size_t kVertexBytes = 8 * sizeof(float);
    if (!ledger.charge(vertices, kVertexBytes)) return false;
    const std::size_t entries = p.indices != nullptr ? p.indices->count : vertices;
    if (!ledger.charge(entries, sizeof(uint32_t))) return false;
    // A strip or a fan is unrolled into three indices a triangle, beside the list it was read from.
    if (p.type != cgltf_primitive_type_triangles && entries >= 3 && !ledger.charge(entries - 2, 3 * sizeof(uint32_t))) return false;
    m.positions.resize(vertices * 3);
    if (cgltf_accessor_unpack_floats(pos, m.positions.data(), m.positions.size()) != m.positions.size()) return false;

    const cgltf_accessor* nrm = attribute(p, cgltf_attribute_type_normal, 0);
    if (readable(nrm) && nrm->type == cgltf_type_vec3 && nrm->count == vertices) {
        m.normals.resize(vertices * 3);
        if (cgltf_accessor_unpack_floats(nrm, m.normals.data(), m.normals.size()) != m.normals.size()) m.normals.clear();
    }
    const cgltf_accessor* uv = attribute(p, cgltf_attribute_type_texcoord, 0);
    if (readable(uv) && uv->type == cgltf_type_vec2 && uv->count == vertices) {
        m.uvs.resize(vertices * 2);
        if (cgltf_accessor_unpack_floats(uv, m.uvs.data(), m.uvs.size()) != m.uvs.size()) m.uvs.clear();
    }

    std::vector<uint32_t> raw;
    if (p.indices != nullptr) {
        if (!readable(p.indices) || p.indices->type != cgltf_type_scalar) return false;
        raw.resize(p.indices->count);
        if (cgltf_accessor_unpack_indices(p.indices, raw.data(), sizeof(uint32_t), raw.size()) != raw.size()) return false;
    } else {
        raw.resize(vertices);
        for (std::size_t i = 0; i < vertices; ++i) raw[i] = static_cast<uint32_t>(i);
    }
    for (uint32_t index : raw) {
        if (index >= vertices) return false;
    }

    // Strips and fans become plain lists, the one topology the simplifier and the Scene take.
    if (p.type == cgltf_primitive_type_triangles) {
        raw.resize(raw.size() - raw.size() % 3);
        m.indices = std::move(raw);
    } else if (raw.size() >= 3) {
        m.indices.reserve((raw.size() - 2) * 3);
        for (std::size_t i = 0; i + 2 < raw.size(); ++i) {
            if (p.type == cgltf_primitive_type_triangle_fan) {
                m.indices.insert(m.indices.end(), {raw[0], raw[i + 1], raw[i + 2]});
            } else if (i % 2 == 0) {
                m.indices.insert(m.indices.end(), {raw[i], raw[i + 1], raw[i + 2]});
            } else {
                m.indices.insert(m.indices.end(), {raw[i + 1], raw[i], raw[i + 2]});  // keep the winding
            }
        }
    }
    m.material = p.material != nullptr ? static_cast<int>(cgltf_material_index(data, p.material)) : -1;
    return true;
}

enum class Pass { KeepSeams, Permissive, Sloppy };

std::vector<uint32_t> simplifyOne(const ModelMesh& m, const std::vector<uint32_t>& src, std::size_t target, Pass pass) {
    if (target >= src.size()) return src;
    std::vector<uint32_t> out(src.size());
    // The error bound is relative to the mesh's extent; 1 lets the collapse run until the triangle
    // target, which is what the cap asks for. Collapses still go cheapest first, so the shape holds as
    // long as it can.
    constexpr float kAnyError = 1.0f;
    std::size_t n = 0;
    switch (pass) {
        case Pass::KeepSeams:
            n = meshopt_simplify(out.data(), src.data(), src.size(), m.positions.data(), m.vertexCount(),
                                 sizeof(float) * 3, target, kAnyError, 0, nullptr);
            break;
        case Pass::Permissive:
            n = meshopt_simplify(out.data(), src.data(), src.size(), m.positions.data(), m.vertexCount(),
                                 sizeof(float) * 3, target, kAnyError, meshopt_SimplifyPermissive, nullptr);
            break;
        case Pass::Sloppy:
            n = meshopt_simplifySloppy(out.data(), src.data(), src.size(), m.positions.data(), m.vertexCount(),
                                       sizeof(float) * 3, nullptr, target, kAnyError, nullptr);
            break;
    }
    out.resize(n);
    return out;
}

uint64_t drawn(const std::vector<std::vector<uint32_t>>& lists, const std::vector<uint64_t>& uses) {
    uint64_t total = 0;
    for (std::size_t i = 0; i < lists.size(); ++i) total += lists[i].size() / 3 * uses[i];
    return total;
}

// Index lists, one per mesh, that together draw at most `cap` triangles with every instance counted.
// Every mesh keeps the same share of its triangles, so a small part is thinned as much as a large
// one instead of vanishing. Passes get rougher only while still over: collapses that keep attribute
// seams (UV and normal splits stay clean), then collapses across them, then, for the low-detail copy
// only, sloppy clustering that ignores topology. Each pass aims a little lower, since the simplifier
// can stop a few triangles short of its target.
std::vector<std::vector<uint32_t>> fitToCap(const std::vector<ModelMesh>& meshes,
                                            const std::vector<std::vector<uint32_t>>& sources,
                                            const std::vector<uint64_t>& uses, uint64_t cap, bool allowSloppy) {
    const uint64_t total = drawn(sources, uses);
    std::vector<std::vector<uint32_t>> out = sources;
    if (total <= cap) return out;
    double aim = static_cast<double>(cap) / static_cast<double>(total);
    for (Pass pass : {Pass::KeepSeams, Pass::Permissive, Pass::Sloppy}) {
        if (pass == Pass::Sloppy && !allowSloppy) break;
        for (std::size_t i = 0; i < meshes.size(); ++i) {
            const std::size_t tris = sources[i].size() / 3;
            std::size_t keep = static_cast<std::size_t>(static_cast<double>(tris) * aim);
            // A part never disappears in the careful passes; clustering may drop it.
            if (pass != Pass::Sloppy && tris > 0) keep = std::max<std::size_t>(keep, 1);
            out[i] = simplifyOne(meshes[i], sources[i], keep * 3, pass);
        }
        if (drawn(out, uses) <= cap) return out;
        aim *= 0.95;
    }
    return out;
}

void checkExtensions(const cgltf_data* data, ImportResult& r) {
    std::unordered_set<std::string_view> required;
    for (cgltf_size i = 0; i < data->extensions_required_count; ++i) {
        const std::string_view name = data->extensions_required[i];
        required.insert(name);
        if (isAccepted(name)) continue;
        if (name == kDraco) {
            refuse(r, Refusal::DracoUnsupported, std::string(name));
        } else if (isIgnorable(name)) {
            warn(r, Warning::IgnoredExtension, std::string(name) + " (required)");
        } else {
            refuse(r, Refusal::UnknownRequiredExtension, std::string(name));
        }
    }
    for (cgltf_size i = 0; i < data->extensions_used_count; ++i) {
        const std::string_view name = data->extensions_used[i];
        if (required.contains(name) || isAccepted(name)) continue;
        if (name == kDraco) {
            warn(r, Warning::DracoFallback, std::string(name));
        } else if (isIgnorable(name)) {
            warn(r, Warning::IgnoredExtension, std::string(name));
        } else {
            warn(r, Warning::UnknownOptionalExtension, std::string(name));
        }
    }
}

// The image a texture reads: its KHR_texture_basisu KTX2 when it has one (the core source is then a
// fallback for viewers without Basis, or absent), else the core PNG or JPEG.
const cgltf_image* imageOf(const cgltf_texture* t) {
    if (t == nullptr) return nullptr;
    if (t->has_basisu && t->basisu_image != nullptr) return t->basisu_image;
    return t->image;
}

// The images the kept materials read, each once however many slots share it.
struct TextureGather {
    std::vector<TextureSource> sources;
    std::vector<std::size_t> imageIndex;                   // per source, its glTF image index
    std::unordered_map<const cgltf_image*, int> sourceOf;  // -1: the image is not in the file
};

// One texture info into a slot whose `texture` is a source index for now. An image used in several
// roles is made for the most demanding (TextureRole's order: base colour's cap and colour space win).
TextureSlot slotFrom(const cgltf_data* data, const cgltf_texture_view& view, TextureRole role, TextureGather& tg,
                     ImportResult& r, bool& otherUv) {
    TextureSlot slot;
    slot.texCoord = view.texcoord;
    slot.scale = view.scale;
    if (view.has_transform) {
        const cgltf_texture_transform& t = view.transform;
        slot.hasTransform = true;
        slot.offset[0] = t.offset[0];
        slot.offset[1] = t.offset[1];
        slot.rotation = t.rotation;
        slot.transformScale[0] = t.scale[0];
        slot.transformScale[1] = t.scale[1];
        if (t.has_texcoord) slot.texCoord = t.texcoord;
    }
    const cgltf_texture* tex = view.texture;
    if (tex == nullptr) return slot;
    if (slot.texCoord != 0) otherUv = true;
    if (tex->sampler != nullptr) {
        slot.wrapS = static_cast<int>(tex->sampler->wrap_s);
        slot.wrapT = static_cast<int>(tex->sampler->wrap_t);
        slot.minFilter = static_cast<int>(tex->sampler->min_filter);
        slot.magFilter = static_cast<int>(tex->sampler->mag_filter);
    }
    const cgltf_image* image = imageOf(tex);
    if (image == nullptr) return slot;
    auto [it, added] = tg.sourceOf.try_emplace(image, -1);
    if (added) {
        // A .glb's images live in buffer views; a uri is a file beside it (which the import never
        // has) or a data: URI, which no exporter writes into a .glb.
        const cgltf_buffer_view* bufferView = image->buffer_view;
        const uint8_t* bytes = bufferView != nullptr ? cgltf_buffer_view_data(bufferView) : nullptr;
        const std::size_t index = cgltf_image_index(data, image);
        if (bytes == nullptr) {
            warn(r, Warning::TextureDropped, "image " + std::to_string(index) + ": not embedded in the file");
        } else {
            it->second = static_cast<int>(tg.sources.size());
            tg.sources.push_back({bytes, bufferView->size, role});
            tg.imageIndex.push_back(index);
        }
    }
    if (it->second >= 0) {
        TextureSource& source = tg.sources[static_cast<std::size_t>(it->second)];
        source.role = std::min(source.role, role);
        slot.texture = it->second;
    }
    return slot;
}

ModelMaterial materialFrom(const cgltf_data* data, const cgltf_material& m, TextureGather& tg, ImportResult& r, bool& otherUv) {
    ModelMaterial out;
    // cgltf fills the metal-rough defaults even when the material has no pbrMetallicRoughness.
    const cgltf_pbr_metallic_roughness& pbr = m.pbr_metallic_roughness;
    std::copy(std::begin(pbr.base_color_factor), std::end(pbr.base_color_factor), out.baseColour);
    out.metallic = pbr.metallic_factor;
    out.roughness = pbr.roughness_factor;
    std::copy(std::begin(m.emissive_factor), std::end(m.emissive_factor), out.emissive);
    if (m.has_emissive_strength) out.emissiveStrength = m.emissive_strength.emissive_strength;
    out.alphaMode = m.alpha_mode == cgltf_alpha_mode_mask    ? AlphaMode::Mask
                    : m.alpha_mode == cgltf_alpha_mode_blend ? AlphaMode::Blend
                                                             : AlphaMode::Opaque;
    out.alphaCutoff = m.alpha_cutoff;
    out.doubleSided = m.double_sided != 0;
    out.unlit = m.unlit != 0;
    out.baseColourTexture = slotFrom(data, pbr.base_color_texture, TextureRole::BaseColour, tg, r, otherUv);
    out.metallicRoughnessTexture = slotFrom(data, pbr.metallic_roughness_texture, TextureRole::MetallicRoughness, tg, r, otherUv);
    out.normalTexture = slotFrom(data, m.normal_texture, TextureRole::Normal, tg, r, otherUv);
    out.occlusionTexture = slotFrom(data, m.occlusion_texture, TextureRole::Occlusion, tg, r, otherUv);
    out.emissiveTexture = slotFrom(data, m.emissive_texture, TextureRole::Emissive, tg, r, otherUv);
    return out;
}

}  // namespace

bool ImportResult::refusedFor(Refusal code) const {
    return std::any_of(refusals.begin(), refusals.end(), [code](const RefusalNote& n) { return n.code == code; });
}

bool ImportResult::warned(Warning code) const {
    return std::any_of(warnings.begin(), warnings.end(), [code](const WarningNote& n) { return n.code == code; });
}

uint32_t triangleCount(const ImportResult& model, bool lowDetail) {
    uint64_t total = 0;
    for (const ModelInstance& inst : model.instances) {
        if (inst.mesh >= model.meshes.size()) continue;
        const ModelMesh& m = model.meshes[inst.mesh];
        total += (lowDetail ? m.lowDetailIndices : m.indices).size() / 3;
    }
    return static_cast<uint32_t>(std::min<uint64_t>(total, UINT32_MAX));
}

namespace {

// The ledger is the caller's so that what it peaked at is reported however the import ends.
void importInto(ImportResult& r, Ledger& ledger, const uint8_t* bytes, std::size_t size, const ImportLimits& limits);

}  // namespace

ImportResult importGlb(const uint8_t* bytes, std::size_t size, const ImportLimits& limits) {
    ImportResult r;
    r.counts.fileBytes = size;
    Ledger ledger(limits.memoryBudgetBytes);
    // The ledger counts what the import asks for; the device may still have less. The vectors here and
    // meshoptimizer's simplifier allocate with operator new, and the import is promised not to throw.
    try {
        importInto(r, ledger, bytes, size, limits);
    } catch (const std::bad_alloc&) {
        refuse(r, Refusal::TooComplex, "out of memory");
    } catch (const std::length_error&) {
        refuse(r, Refusal::TooComplex, "out of memory");
    }
    if (!r.refusals.empty()) {
        r.ok = false;
        r.meshes.clear();
        r.instances.clear();
        r.materials.clear();
        r.textures.clear();
    }
    r.counts.memoryPeakBytes = ledger.peak();
    return r;
}

namespace {

void importInto(ImportResult& r, Ledger& ledger, const uint8_t* bytes, std::size_t size, const ImportLimits& limits) {
    // Over the ledger is the file asking for too much; anything else that fails is the file being wrong.
    const auto refuseFailed = [&r, &ledger](const char* what) {
        refuse(r, ledger.exhausted() ? Refusal::TooComplex : Refusal::Malformed, what);
    };

    // Size first: a 2 GB file is refused without reading a byte of it.
    if (size > limits.fileRefuseBytes) {
        refuse(r, Refusal::TooLarge, countOf(size, "bytes"));
        return;
    }
    uint32_t magic = 0;
    if (bytes != nullptr && size >= 12) std::memcpy(&magic, bytes, sizeof(magic));
    if (magic != kGlbMagic) {
        refuse(r, Refusal::NotGlb);
        return;
    }
    if (size > limits.fileBudgetBytes) warn(r, Warning::OverFileBudget, countOf(size, "bytes"));

    // Parsed through the ledger: cgltf sizes its token and node arrays from the JSON, which a 50 MB file
    // can make several gigabytes of.
    cgltf_options options{};
    options.type = cgltf_file_type_glb;
    options.memory.alloc_func = &Ledger::alloc;
    options.memory.free_func = &Ledger::free;
    options.memory.user_data = &ledger;
    cgltf_data* raw = nullptr;
    const cgltf_result parsed = cgltf_parse(&options, bytes, size, &raw);
    DataPtr data(raw);
    if (parsed == cgltf_result_unknown_format || parsed == cgltf_result_legacy_gltf) {
        refuse(r, Refusal::NotGlb);
        return;
    }
    if (parsed != cgltf_result_success) {
        refuseFailed("parse");
        return;
    }
    // A .glb arrives as bytes with no folder around it, so a buffer may only be the BIN chunk or a
    // data: URI. Checked before cgltf_load_buffers, which would otherwise go looking for the file.
    for (cgltf_size i = 0; i < data->buffers_count; ++i) {
        const char* uri = data->buffers[i].uri;
        if (uri != nullptr && std::strncmp(uri, "data:", 5) != 0) {
            refuse(r, Refusal::ExternalBuffer, uri);
            return;
        }
    }
    if (!checkStructure(data.get(), limits, r)) return;
    if (!checkExtents(data.get())) {
        refuse(r, Refusal::Malformed, "accessors");
        return;
    }
    if (cgltf_load_buffers(&options, data.get(), nullptr) != cgltf_result_success ||
        cgltf_validate(data.get()) != cgltf_result_success) {
        refuseFailed("buffers");
        return;
    }

    checkExtensions(data.get(), r);
    if (!r.refusals.empty()) return;
    if (!decodeMeshopt(data.get(), ledger)) {
        refuseFailed("EXT_meshopt_compression");
        return;
    }

    // The most triangles the fit tries, and the most placements kept: a model placed more often is refused.
    const double triangleCap = static_cast<double>(limits.flagship.maxTriangles) * limits.maxFitRatio;
    Gathered g = gather(data.get(), static_cast<uint64_t>(triangleCap), limits);
    if (g.overBudget) {
        refuse(r, Refusal::TooComplex, "scene walk");
        return;
    }
    if (g.skippedNonTriangle > 0) {
        warn(r, Warning::NonTrianglePrimitiveSkipped, countOf(g.skippedNonTriangle, "primitives"));
    }
    const std::vector<uint64_t>& uses = g.uses;

    // Every count the limits judge comes from the accessors alone, before any vertex is read, so a
    // model far over the cap is refused cheaply.
    uint64_t triangles = 0;
    std::unordered_set<const cgltf_material*> materials;
    uint32_t maxTargets = 0;
    bool extraWeights = false;
    for (std::size_t i = 0; i < g.prims.size(); ++i) {
        const cgltf_primitive& p = *g.prims[i];
        triangles += primitiveTriangles(p) * uses[i];
        materials.insert(p.material);  // nullptr is the default material, which counts as one
        maxTargets = std::max<uint32_t>(maxTargets, static_cast<uint32_t>(p.targets_count));
        extraWeights = extraWeights || attribute(p, cgltf_attribute_type_joints, 1) != nullptr;
    }
    uint32_t maxJoints = 0;
    for (cgltf_size i = 0; i < data->skins_count; ++i) {
        maxJoints = std::max<uint32_t>(maxJoints, static_cast<uint32_t>(data->skins[i].joints_count));
    }
    ImportCounts& c = r.counts;
    c.trianglesSource = static_cast<uint32_t>(std::min<uint64_t>(triangles, UINT32_MAX));
    c.meshes = static_cast<uint32_t>(g.prims.size());
    c.instances = static_cast<uint32_t>(std::min<uint64_t>(g.placed, UINT32_MAX));
    c.materials = static_cast<uint32_t>(materials.size());
    c.maxJoints = maxJoints;
    c.maxMorphTargets = maxTargets;
    c.animations = static_cast<uint32_t>(data->animations_count);

    const ModelLimits& top = limits.flagship;
    const ModelLimits& low = limits.simplified;
    if (triangles == 0) refuse(r, Refusal::NoGeometry);
    if (static_cast<double>(triangles) > triangleCap) {
        refuse(r, Refusal::TooManyTriangles, countOf(triangles, "triangles"));
    } else if (static_cast<double>(g.placed) > triangleCap) {
        refuse(r, Refusal::TooManyTriangles, countOf(g.placed, "placements"));
    }
    if (c.materials > top.maxMaterials) refuse(r, Refusal::TooManyMaterials, countOf(c.materials, "materials"));
    if (maxJoints > top.maxJoints) refuse(r, Refusal::TooManyJoints, countOf(maxJoints, "joints"));
    if (maxTargets > top.maxMorphTargets) refuse(r, Refusal::TooManyMorphTargets, countOf(maxTargets, "morph targets"));
    if (!r.refusals.empty()) return;

    if (extraWeights) warn(r, Warning::ExtraSkinWeightsDropped);
    if (c.materials > low.maxMaterials) warn(r, Warning::SimplifiedMaterials, countOf(c.materials, "materials"));
    if (maxJoints > low.maxJoints) warn(r, Warning::SimplifiedJoints, countOf(maxJoints, "joints"));
    if (maxTargets > low.maxMorphTargets) warn(r, Warning::SimplifiedMorphTargetsOff, countOf(maxTargets, "morph targets"));

    std::vector<ModelMesh> meshes(g.prims.size());
    for (std::size_t i = 0; i < g.prims.size(); ++i) {
        if (!readMesh(data.get(), *g.prims[i], meshes[i], ledger)) {
            refuseFailed(("mesh " + std::to_string(i)).c_str());
            return;
        }
    }

    // The fit holds three more copies of every index list (the source, the flagship fit and the low-detail
    // one) and, while a mesh is simplified, a fourth of that mesh and the simplifier's working memory.
    std::size_t indexBytes = 0;
    std::size_t simplifyBytes = 0;
    uint64_t sourceTriangles = 0;
    for (std::size_t i = 0; i < meshes.size(); ++i) {
        const ModelMesh& m = meshes[i];
        indexBytes += m.indices.size() * sizeof(uint32_t);
        simplifyBytes = std::max(simplifyBytes, m.vertexCount() * kSimplifyBytesPerVertex +
                                                    m.indices.size() * (kSimplifyBytesPerIndex + sizeof(uint32_t)));
        sourceTriangles += m.indices.size() / 3 * uses[i];
    }
    if (sourceTriangles <= std::min(top.maxTriangles, low.maxTriangles)) simplifyBytes = 0;  // nothing is simplified
    if (!ledger.charge(indexBytes, 3) || !ledger.charge(simplifyBytes)) {
        refuse(r, Refusal::TooComplex, "memory");
        return;
    }

    std::vector<std::vector<uint32_t>> source(meshes.size());
    for (std::size_t i = 0; i < meshes.size(); ++i) source[i] = meshes[i].indices;
    std::vector<std::vector<uint32_t>> flagship = fitToCap(meshes, source, uses, top.maxTriangles, false);
    const uint64_t flagshipTris = drawn(flagship, uses);
    if (flagshipTris > top.maxTriangles) {
        refuse(r, Refusal::StillOverAfterFit, countOf(flagshipTris, "triangles"));
        return;
    }
    std::vector<std::vector<uint32_t>> lowDetail = fitToCap(meshes, flagship, uses, low.maxTriangles, true);
    const uint64_t lowTris = drawn(lowDetail, uses);
    if (lowTris > low.maxTriangles) {
        refuse(r, Refusal::LowDetailOverCap, countOf(lowTris, "triangles"));
        return;
    }
    ledger.release(simplifyBytes);
    for (std::size_t i = 0; i < meshes.size(); ++i) {
        meshes[i].indices = std::move(flagship[i]);
        meshes[i].lowDetailIndices = std::move(lowDetail[i]);
    }

    r.fitted = flagshipTris < triangles;
    c.trianglesFlagship = static_cast<uint32_t>(flagshipTris);
    c.trianglesLowDetail = static_cast<uint32_t>(lowTris);

    // Materials and their textures, only those the kept meshes use, so a file's unused materials
    // and images cost nothing. Last, because making textures is the slow part of an import and
    // every cheaper refusal has had its say.
    TextureGather tg;
    std::unordered_map<const cgltf_material*, int> materialOf;
    bool otherUv = false;
    for (std::size_t i = 0; i < meshes.size(); ++i) {
        const cgltf_material* m = g.prims[i]->material;
        if (m == nullptr) {
            meshes[i].material = -1;
            continue;
        }
        auto [it, added] = materialOf.try_emplace(m, static_cast<int>(r.materials.size()));
        if (added) r.materials.push_back(materialFrom(data.get(), *m, tg, r, otherUv));
        meshes[i].material = it->second;
    }
    if (otherUv) warn(r, Warning::TexCoordUnsupported);
    TextureBuild built = buildTextures(tg.sources, limits.textures);
    for (const TextureDrop& d : built.drops) {
        warn(r, Warning::TextureDropped, "image " + std::to_string(tg.imageIndex[d.source]) + ": " + d.why);
    }
    c.textureBytesSource = built.bytesBeforeFit;
    if (built.overBudget) {
        refuse(r, Refusal::TextureMemoryOverBudget, countOf(built.bytesBeforeFit, "bytes"));
        r.materials.clear();
        return;
    }
    if (built.fittedToBudget) {
        warn(r, Warning::TexturesFitToBudget,
             countOf(built.bytesBeforeFit, "bytes") + " to " + countOf(built.bytesFlagship, "bytes"));
    }
    // Slots were filled with source indices; point them at the made textures (or none, if dropped).
    for (ModelMaterial& m : r.materials) {
        for (TextureSlot* slot : {&m.baseColourTexture, &m.metallicRoughnessTexture, &m.normalTexture,
                                  &m.occlusionTexture, &m.emissiveTexture}) {
            if (slot->texture >= 0) slot->texture = built.textureOfSource[static_cast<std::size_t>(slot->texture)];
        }
    }
    c.textures = static_cast<uint32_t>(built.textures.size());
    c.texturesDropped = static_cast<uint32_t>(
        std::count_if(r.warnings.begin(), r.warnings.end(), [](const WarningNote& w) { return w.code == Warning::TextureDropped; }));
    c.texturesDownscaled = static_cast<uint32_t>(
        std::count_if(built.textures.begin(), built.textures.end(), [](const ModelTexture& t) { return t.downscaled(); }));
    c.textureBytesFlagship = built.bytesFlagship;
    c.textureBytesLowDetail = built.bytesLowDetail;
    r.textures = std::move(built.textures);

    r.meshes = std::move(meshes);
    r.instances = std::move(g.instances);
    r.ok = true;
}

}  // namespace

}  // namespace geode::scene::object
