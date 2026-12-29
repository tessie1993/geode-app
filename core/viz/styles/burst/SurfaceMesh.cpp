#include "viz/styles/burst/SurfaceMesh.hpp"

#include <algorithm>
#include <cmath>
#include <iterator>
#include <queue>
#include <unordered_map>

namespace geode::viz::burst {

namespace {

using Triangle = std::array<uint32_t, 3>;

Vec3 sub(const Vec3& a, const Vec3& b) { return {a[0] - b[0], a[1] - b[1], a[2] - b[2]}; }
Vec3 along(const Vec3& a, const Vec3& b, float t) { return {a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t}; }
float dot(const Vec3& a, const Vec3& b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
Vec3 cross(const Vec3& a, const Vec3& b) { return {a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]}; }
float length(const Vec3& a) { return std::sqrt(dot(a, a)); }
Vec3 unit(const Vec3& a, const Vec3& otherwise) {
    const float l = length(a);
    return l > 1e-12f ? Vec3{a[0] / l, a[1] / l, a[2] / l} : otherwise;
}
float smooth(float lo, float hi, float x) {
    const float t = std::clamp((x - lo) / (hi - lo), 0.0f, 1.0f);
    return t * t * (3.0f - 2.0f * t);
}

// SplitMix32: a fixed sequence for a seed, on every machine.
class Random {
public:
    explicit Random(uint32_t seed) : state_(seed) {}
    uint32_t next() {
        uint32_t z = (state_ += 0x9E3779B9u);
        z = (z ^ (z >> 16)) * 0x21F0AAADu;
        z = (z ^ (z >> 15)) * 0x735A2D97u;
        return z ^ (z >> 15);
    }
    float unit() { return static_cast<float>(next() >> 8) / 16777216.0f; }

private:
    uint32_t state_;
};

uint64_t edgeKey(uint32_t a, uint32_t b) { return (static_cast<uint64_t>(std::min(a, b)) << 32) | std::max(a, b); }

struct Soup {
    std::vector<Vec3> points;
    std::vector<Triangle> triangles;
};

// Marching tetrahedra: each cube is six tetrahedra round its long diagonal, the same split in every cube, so two
// cubes always agree on the face between them.
Soup march(const MeshSpec& spec) {
    const Vec3 size = sub(spec.hi, spec.lo);
    const float cell = std::max({size[0], size[1], size[2]}) / static_cast<float>(std::max(spec.cells, 4));
    std::array<int, 3> n{};
    for (size_t a = 0; a < 3; ++a) n[a] = std::max(static_cast<int>(std::ceil(size[a] / cell - 1e-3f)), 1) + 1;
    const auto node = [&](int x, int y, int z) { return static_cast<size_t>((z * n[1] + y) * n[0] + x); };
    const auto place = [&](int x, int y, int z) {
        return Vec3{spec.lo[0] + cell * static_cast<float>(x), spec.lo[1] + cell * static_cast<float>(y), spec.lo[2] + cell * static_cast<float>(z)};
    };
    std::vector<float> field(static_cast<size_t>(n[0]) * static_cast<size_t>(n[1]) * static_cast<size_t>(n[2]));
    for (int z = 0; z < n[2]; ++z) {
        for (int y = 0; y < n[1]; ++y) {
            for (int x = 0; x < n[0]; ++x) {
                const Vec3 p = place(x, y, z);
                float d = spec.distance(p[0], p[1], p[2]);
                const bool side = x == 0 || y == 0 || z == 0 || x == n[0] - 1 || y == n[1] - 1 || z == n[2] - 1;
                if (!std::isfinite(d)) d = cell;
                if (side) d = std::max(d, 0.02f * cell);
                // No sample exactly on the surface: every crossing has an inside and an outside end.
                field[node(x, y, z)] = std::fabs(d) < 1e-6f ? 1e-6f : d;
            }
        }
    }

    Soup out;
    std::vector<int32_t> onEdge(field.size() * 8, -1);
    const auto cross = [&](const std::array<int, 3>& a, const std::array<int, 3>& b) {
        // Every edge runs up from its lower end, by a mask of the axes it crosses.
        const bool up = a[0] + a[1] + a[2] < b[0] + b[1] + b[2];
        const auto& lo = up ? a : b;
        const auto& hi = up ? b : a;
        const int mask = (hi[0] - lo[0]) | ((hi[1] - lo[1]) << 1) | ((hi[2] - lo[2]) << 2);
        int32_t& slot = onEdge[node(lo[0], lo[1], lo[2]) * 8 + static_cast<size_t>(mask)];
        if (slot < 0) {
            const float da = field[node(lo[0], lo[1], lo[2])];
            const float db = field[node(hi[0], hi[1], hi[2])];
            slot = static_cast<int32_t>(out.points.size());
            out.points.push_back(along(place(lo[0], lo[1], lo[2]), place(hi[0], hi[1], hi[2]), std::clamp(da / (da - db), 0.02f, 0.98f)));
        }
        return static_cast<uint32_t>(slot);
    };
    // Even orders of a tetrahedron's corners with one, or two, named first.
    static constexpr int kOne[4][4] = {{0, 1, 2, 3}, {1, 0, 3, 2}, {2, 0, 1, 3}, {3, 0, 2, 1}};
    static constexpr int kTwo[6][4] = {{0, 1, 2, 3}, {0, 2, 3, 1}, {0, 3, 1, 2}, {1, 2, 0, 3}, {1, 3, 2, 0}, {2, 3, 0, 1}};
    static constexpr int kAxes[6][4] = {{0, 1, 2, 1}, {1, 2, 0, 1}, {2, 0, 1, 1}, {0, 2, 1, 0}, {2, 1, 0, 0}, {1, 0, 2, 0}};
    for (int z = 0; z + 1 < n[2]; ++z) {
        for (int y = 0; y + 1 < n[1]; ++y) {
            for (int x = 0; x + 1 < n[0]; ++x) {
                for (const auto& axes : kAxes) {
                    std::array<std::array<int, 3>, 4> c{};
                    c[0] = {x, y, z};
                    for (size_t k = 0; k < 3; ++k) {
                        c[k + 1] = c[k];
                        c[k + 1][static_cast<size_t>(axes[k])] += 1;
                    }
                    if (axes[3] == 0) std::swap(c[1], c[2]);
                    int inside = 0;
                    for (size_t k = 0; k < 4; ++k) inside |= field[node(c[k][0], c[k][1], c[k][2])] < 0.0f ? 1 << k : 0;
                    if (inside == 0 || inside == 15) continue;
                    const auto at = [&](int a, int b) { return cross(c[static_cast<size_t>(a)], c[static_cast<size_t>(b)]); };
                    for (const auto& o : kOne) {
                        const int bit = 1 << o[0];
                        if (inside == bit) out.triangles.push_back({at(o[0], o[1]), at(o[0], o[2]), at(o[0], o[3])});
                        if (inside == 15 - bit) out.triangles.push_back({at(o[0], o[1]), at(o[0], o[3]), at(o[0], o[2])});
                    }
                    for (const auto& o : kTwo) {
                        if (inside != ((1 << o[0]) | (1 << o[1]))) continue;
                        const uint32_t ac = at(o[0], o[2]), ad = at(o[0], o[3]), bd = at(o[1], o[3]), bc = at(o[1], o[2]);
                        out.triangles.push_back({ac, ad, bd});
                        out.triangles.push_back({ac, bd, bc});
                    }
                }
            }
        }
    }
    return out;
}

// The sum of squared distances to a set of planes, as Garland and Heckbert keep it.
struct Quadric {
    double xx = 0, xy = 0, xz = 0, xw = 0, yy = 0, yz = 0, yw = 0, zz = 0, zw = 0, ww = 0;

    void add(const Quadric& q) {
        xx += q.xx, xy += q.xy, xz += q.xz, xw += q.xw, yy += q.yy;
        yz += q.yz, yw += q.yw, zz += q.zz, zw += q.zw, ww += q.ww;
    }
    void addPlane(const Vec3& n, float w, double weight) {
        const double a = n[0], b = n[1], c = n[2], d = w;
        add({a * a * weight, a * b * weight, a * c * weight, a * d * weight, b * b * weight, b * c * weight, b * d * weight, c * c * weight, c * d * weight, d * d * weight});
    }
    double at(const Vec3& p) const {
        const double x = p[0], y = p[1], z = p[2];
        return x * x * xx + 2 * x * y * xy + 2 * x * z * xz + 2 * x * xw + y * y * yy + 2 * y * z * yz + 2 * y * yw + z * z * zz + 2 * z * zw + ww;
    }
    // Where the sum is least; false on a set of planes that pins no point.
    bool best(Vec3& out) const {
        const double c0 = yy * zz - yz * yz, c1 = xz * yz - xy * zz, c2 = xy * yz - xz * yy;
        const double det = xx * c0 + xy * c1 + xz * c2;
        const double scale = xx + yy + zz;
        if (std::fabs(det) < 1e-4 * scale * scale * scale) return false;
        const double c3 = xx * zz - xz * xz, c4 = xy * xz - xx * yz, c5 = xx * yy - xy * xy;
        out = {static_cast<float>(-(c0 * xw + c1 * yw + c2 * zw) / det), static_cast<float>(-(c1 * xw + c3 * yw + c4 * zw) / det),
               static_cast<float>(-(c2 * xw + c4 * yw + c5 * zw) / det)};
        return true;
    }
};

// Quadric edge collapse: the cheapest edge goes first, never one that would pinch the surface or turn a facet over,
// so a closed mesh stays closed.
class Collapse {
public:
    Collapse(Soup& soup, const Distance& detail) : soup_(soup), quadrics_(soup.points.size()), around_(soup.points.size()), stamp_(soup.points.size(), 0) {
        for (uint32_t t = 0; t < soup_.triangles.size(); ++t) {
            const Triangle& tri = soup_.triangles[t];
            const Vec3 n = normalOf(tri);
            const Vec3& p = soup_.points[tri[0]];
            const double area = length(n) * (detail ? std::max(detail(p[0], p[1], p[2]), 0.01f) : 1.0f);
            const Vec3 u = unit(n, {0.0f, 0.0f, 0.0f});
            for (const uint32_t v : tri) {
                quadrics_[v].addPlane(u, -dot(u, p), area);
                around_[v].push_back(t);
            }
        }
        for (uint32_t t = 0; t < soup_.triangles.size(); ++t) {
            for (size_t k = 0; k < 3; ++k) {
                const uint32_t a = soup_.triangles[t][k], b = soup_.triangles[t][(k + 1) % 3];
                if (a < b) offer(a, b);
            }
        }
    }

    void to(size_t facets) {
        size_t alive = soup_.triangles.size();
        while (alive > facets && !queue_.empty()) {
            const Offer o = queue_.top();
            queue_.pop();
            if (o.stampA != stamp_[o.a] || o.stampB != stamp_[o.b] || around_[o.a].empty() || around_[o.b].empty()) continue;
            if (!allowed(o)) continue;
            merge(o);
            alive -= 2;
        }
        compact();
    }

private:
    struct Offer {
        double cost;
        uint32_t a, b, stampA, stampB;
        Vec3 to;
        // The lowest cost on top; equal costs by name, so every machine takes them in one order.
        bool operator<(const Offer& o) const { return cost != o.cost ? cost > o.cost : (a != o.a ? a > o.a : b > o.b); }
    };

    Vec3 normalOf(const Triangle& t) const {
        return cross(sub(soup_.points[t[1]], soup_.points[t[0]]), sub(soup_.points[t[2]], soup_.points[t[0]]));
    }

    void offer(uint32_t a, uint32_t b) {
        Quadric q = quadrics_[a];
        q.add(quadrics_[b]);
        const Vec3& pa = soup_.points[a];
        const Vec3& pb = soup_.points[b];
        const Vec3 middle = along(pa, pb, 0.5f);
        const float span = length(sub(pb, pa));
        Vec3 to = middle;
        if (!q.best(to) || length(sub(to, middle)) > 1.5f * span) {
            to = middle;
            for (const Vec3& p : {pa, pb}) {
                if (q.at(p) < q.at(to)) to = p;
            }
        }
        // A little of the edge's own length: flat places give up their short edges first, so facets stay even.
        queue_.push({std::max(q.at(to), 0.0) + 3e-6 * span * span, a, b, stamp_[a], stamp_[b], to});
    }

    void neighbours(uint32_t v, std::vector<uint32_t>& out) const {
        out.clear();
        for (const uint32_t t : around_[v]) {
            for (const uint32_t w : soup_.triangles[t]) {
                if (w != v) out.push_back(w);
            }
        }
        std::sort(out.begin(), out.end());
        out.erase(std::unique(out.begin(), out.end()), out.end());
    }

    bool allowed(const Offer& o) {
        neighbours(o.a, nearA_);
        neighbours(o.b, nearB_);
        shared_.clear();
        std::set_intersection(nearA_.begin(), nearA_.end(), nearB_.begin(), nearB_.end(), std::back_inserter(shared_));
        // Exactly the two corners across the edge, and more than a tetrahedron left.
        if (shared_.size() != 2 || nearA_.size() + nearB_.size() < 8) return false;
        for (const uint32_t v : shared_) {
            if (around_[v].size() <= 3) return false;
        }
        for (const uint32_t v : {o.a, o.b}) {
            const uint32_t other = v == o.a ? o.b : o.a;
            for (const uint32_t t : around_[v]) {
                const Triangle& tri = soup_.triangles[t];
                if (tri[0] == other || tri[1] == other || tri[2] == other) continue;
                const Vec3 before = normalOf(tri);
                std::array<Vec3, 3> p{};
                for (size_t k = 0; k < 3; ++k) p[k] = tri[k] == v ? o.to : soup_.points[tri[k]];
                const Vec3 after = cross(sub(p[1], p[0]), sub(p[2], p[0]));
                const float la = length(after);
                if (dot(before, after) < 0.25f * length(before) * la) return false;
                // No needles: a facet keeps some width for its length.
                const float longest = std::max({length(sub(p[1], p[0])), length(sub(p[2], p[1])), length(sub(p[0], p[2]))});
                if (la < 0.12f * longest * longest && la < 0.9f * length(before)) return false;
            }
        }
        return true;
    }

    void merge(const Offer& o) {
        soup_.points[o.a] = o.to;
        quadrics_[o.a].add(quadrics_[o.b]);
        for (const uint32_t t : around_[o.b]) {
            Triangle& tri = soup_.triangles[t];
            const bool gone = tri[0] == o.a || tri[1] == o.a || tri[2] == o.a;
            if (gone) {
                for (const uint32_t v : tri) {
                    if (v != o.b) std::erase(around_[v], t);
                }
                tri = {0, 0, 0};
            } else {
                for (uint32_t& v : tri) {
                    if (v == o.b) v = o.a;
                }
                around_[o.a].push_back(t);
            }
        }
        around_[o.b].clear();
        ++stamp_[o.a];
        neighbours(o.a, nearA_);
        // The collapse moved `a`: what its ring offered is stale too, where the edge touches it.
        const std::vector<uint32_t> ring = nearA_;
        for (const uint32_t v : ring) offer(std::min(o.a, v), std::max(o.a, v));
    }

    void compact() {
        std::vector<uint32_t> name(soup_.points.size(), UINT32_MAX);
        Soup out;
        for (const Triangle& tri : soup_.triangles) {
            if (tri[0] == tri[1]) continue;
            Triangle t{};
            for (size_t k = 0; k < 3; ++k) {
                uint32_t& id = name[tri[k]];
                if (id == UINT32_MAX) {
                    id = static_cast<uint32_t>(out.points.size());
                    out.points.push_back(soup_.points[tri[k]]);
                }
                t[k] = id;
            }
            out.triangles.push_back(t);
        }
        soup_ = std::move(out);
    }

    Soup& soup_;
    std::vector<Quadric> quadrics_;
    std::vector<std::vector<uint32_t>> around_;
    std::vector<uint32_t> stamp_;
    std::priority_queue<Offer> queue_;
    std::vector<uint32_t> nearA_, nearB_, shared_;
};

// Splits every edge longer than `longest` at its middle until none is left. An edge is split for both its triangles
// or for neither, so the mesh stays closed; every new point lies in its facet's plane.
void split(SurfaceMesh& m, float longest) {
    for (int round = 0; round < 6; ++round) {
        std::unordered_map<uint64_t, uint32_t> middles;
        const auto middle = [&](uint32_t a, uint32_t b) -> uint32_t {
            if (length(sub(m.vertices[a].pos, m.vertices[b].pos)) <= longest) return UINT32_MAX;
            const auto [it, fresh] = middles.try_emplace(edgeKey(a, b), static_cast<uint32_t>(m.vertices.size()));
            if (fresh) {
                SurfaceMesh::Vertex v;
                v.pos = along(m.vertices[a].pos, m.vertices[b].pos, 0.5f);
                v.normal = unit(along(m.vertices[a].normal, m.vertices[b].normal, 0.5f), m.vertices[a].normal);
                m.vertices.push_back(v);
            }
            return it->second;
        };
        std::vector<uint32_t> indices;
        std::vector<SurfaceMesh::Corner> corners;
        for (size_t t = 0; t < m.indices.size(); t += 3) {
            // The triangle's three corners, then the middles of the edges after each.
            std::array<uint32_t, 6> v{};
            std::array<SurfaceMesh::Corner, 6> c{};
            int cuts = 0;
            for (size_t k = 0; k < 3; ++k) {
                v[k] = m.indices[t + k];
                c[k] = m.corners[t + k];
            }
            for (size_t k = 0; k < 3; ++k) {
                v[k + 3] = middle(v[k], v[(k + 1) % 3]);
                c[k + 3] = {along(c[k].facet, c[(k + 1) % 3].facet, 0.5f), c[k].tone};
                cuts += v[k + 3] != UINT32_MAX ? 1 : 0;
            }
            const auto emit = [&](size_t i, size_t j, size_t k) {
                for (const size_t at : {i, j, k}) {
                    indices.push_back(v[at]);
                    corners.push_back(c[at]);
                }
            };
            if (cuts == 0) {
                emit(0, 1, 2);
            } else if (cuts == 3) {
                emit(0, 3, 5);
                emit(3, 1, 4);
                emit(5, 4, 2);
                emit(3, 4, 5);
            } else {
                for (size_t k = 0; k < 3; ++k) {
                    const size_t i = k, j = (k + 1) % 3, l = (k + 2) % 3;
                    const bool ij = v[i + 3] != UINT32_MAX, jl = v[j + 3] != UINT32_MAX;
                    if (cuts == 1 && ij) {
                        emit(i, i + 3, l);
                        emit(i + 3, j, l);
                    } else if (cuts == 2 && ij && jl) {
                        emit(i + 3, j, j + 3);
                        // The four corners left, cut along the shorter way.
                        const float da = length(sub(m.vertices[v[i]].pos, m.vertices[v[j + 3]].pos));
                        const float db = length(sub(m.vertices[v[i + 3]].pos, m.vertices[v[l]].pos));
                        if (da < db) {
                            emit(i, i + 3, j + 3);
                            emit(i, j + 3, l);
                        } else {
                            emit(i, i + 3, l);
                            emit(i + 3, j + 3, l);
                        }
                    }
                }
            }
        }
        m.indices = std::move(indices);
        m.corners = std::move(corners);
        if (middles.empty()) return;
    }
}

// Regions: sites spread as far apart as they go, each vertex with its nearest one. Every run of kBands sites holds
// each band once, and the first run already spans the whole shape, so no band is left to one side of it.
void deal(SurfaceMesh& m, const MeshSpec& spec, Random& random, float area) {
    const size_t sites = static_cast<size_t>(std::max(spec.sites, kBands));
    std::vector<uint32_t> site;
    std::vector<float> near(m.vertices.size(), 1e9f), second(m.vertices.size(), 1e9f);
    std::vector<int> owner(m.vertices.size(), 0);
    uint32_t next = random.next() % static_cast<uint32_t>(m.vertices.size());
    std::vector<int> bands;
    for (size_t s = 0; s < sites; ++s) {
        if (s % kBands == 0) {
            std::array<int, kBands> deck{};
            for (size_t i = 0; i < kBands; ++i) deck[i] = static_cast<int>(i);
            for (size_t i = kBands - 1; i > 0; --i) std::swap(deck[i], deck[random.next() % (i + 1)]);
            bands.insert(bands.end(), deck.begin(), deck.end());
        }
        site.push_back(next);
        float farthest = -1.0f;
        for (uint32_t v = 0; v < m.vertices.size(); ++v) {
            const float d = length(sub(m.vertices[v].pos, m.vertices[site.back()].pos));
            if (d < near[v]) {
                second[v] = near[v];
                near[v] = d;
                owner[v] = static_cast<int>(s);
            } else if (d < second[v]) {
                second[v] = d;
            }
            if (near[v] > farthest) {
                farthest = near[v];
                next = v;
            }
        }
    }
    const float radius = 1.35f * std::sqrt(area / (3.14159265f * static_cast<float>(sites)));
    for (size_t i = 0; i < m.vertices.size(); ++i) {
        SurfaceMesh::Vertex& v = m.vertices[i];
        v.band = bands[static_cast<size_t>(owner[i])];
        const float reach = spec.reach ? std::clamp(spec.reach(v.pos[0], v.pos[1], v.pos[2]), 0.0f, 1.0f) : 1.0f;
        v.weight = reach * smooth(0.0f, 0.6f * radius, second[i] - near[i]) * (1.0f - smooth(0.55f * radius, radius, near[i]));
    }

    // Spikes: never two on one edge, so each stands alone against the ring round it.
    std::vector<std::vector<uint32_t>> ring(m.vertices.size());
    for (size_t t = 0; t < m.indices.size(); t += 3) {
        for (size_t k = 0; k < 3; ++k) ring[m.indices[t + k]].push_back(m.indices[t + (k + 1) % 3]);
    }
    std::vector<uint32_t> order(m.vertices.size());
    for (uint32_t i = 0; i < order.size(); ++i) order[i] = i;
    for (size_t i = order.size() - 1; i > 0; --i) std::swap(order[i], order[random.next() % (i + 1)]);
    std::vector<char> tall(m.vertices.size(), 0);
    for (const uint32_t v : order) {
        const float roll = random.unit();
        const bool alone = std::none_of(ring[v].begin(), ring[v].end(), [&](uint32_t w) { return tall[w] != 0; });
        tall[v] = alone ? 1 : 0;
        m.vertices[v].spike = alone ? 0.35f + 0.65f * roll * roll : 0.12f * roll;
    }
}

void scatter(SurfaceMesh& m, int count, Random& random) {
    std::vector<double> upTo;
    double total = 0.0;
    for (size_t t = 0; t < m.indices.size(); t += 3) {
        const Vec3& a = m.vertices[m.indices[t]].pos;
        total += length(cross(sub(m.vertices[m.indices[t + 1]].pos, a), sub(m.vertices[m.indices[t + 2]].pos, a)));
        upTo.push_back(total);
    }
    size_t t = 0;
    for (int i = 0; i < count; ++i) {
        // One point in each equal share of the area.
        const double want = (static_cast<double>(i) + random.unit()) / count * total;
        while (t + 1 < upTo.size() && upTo[t] < want) ++t;
        float u = random.unit(), w = random.unit();
        if (u + w > 1.0f) {
            u = 1.0f - u;
            w = 1.0f - w;
        }
        const float share[3] = {1.0f - u - w, u, w};
        SurfaceMesh::Birth b;
        b.pos = b.normal = {0.0f, 0.0f, 0.0f};
        float strongest = -1.0f;
        for (size_t k = 0; k < 3; ++k) {
            const SurfaceMesh::Vertex& v = m.vertices[m.indices[3 * t + k]];
            for (size_t a = 0; a < 3; ++a) {
                b.pos[a] += share[k] * v.pos[a];
                b.normal[a] += share[k] * v.normal[a];
            }
            b.weight += share[k] * v.weight;
            b.spike += share[k] * v.spike;
            if (share[k] * v.weight > strongest) {
                strongest = share[k] * v.weight;
                b.band = v.band;
            }
        }
        b.normal = unit(b.normal, m.vertices[m.indices[3 * t]].normal);
        m.births.push_back(b);
    }
}

// How open the sky over each vertex is: how much of the way out along its normal the solid leaves free.
void openness(SurfaceMesh& m, const Distance& distance) {
    for (SurfaceMesh::Vertex& v : m.vertices) {
        float shut = 0.0f, weight = 0.5f;
        for (const float h : {0.03f, 0.07f, 0.14f, 0.24f}) {
            const float d = distance(v.pos[0] + v.normal[0] * h, v.pos[1] + v.normal[1] * h, v.pos[2] + v.normal[2] * h);
            shut += weight * std::clamp((h - d) / h, 0.0f, 1.0f);
            weight *= 0.75f;
        }
        v.open = std::clamp(1.0f - shut / 1.37f, 0.0f, 1.0f);
    }
}

}  // namespace

SurfaceMesh SurfaceMesh::build(const MeshSpec& spec) {
    SurfaceMesh m;
    Soup soup = march(spec);
    if (soup.triangles.empty()) return m;
    Collapse(soup, spec.detail).to(static_cast<size_t>(std::max(spec.facets, 16)));
    Random random(spec.seed);

    m.facetCount = static_cast<int>(soup.triangles.size());
    std::vector<Vec3> normals(soup.points.size(), Vec3{0.0f, 0.0f, 0.0f});
    float area = 0.0f;
    for (const Triangle& t : soup.triangles) {
        // Weighted by area: the large facets decide which way a corner leans.
        const Vec3 n = cross(sub(soup.points[t[1]], soup.points[t[0]]), sub(soup.points[t[2]], soup.points[t[0]]));
        area += 0.5f * length(n);
        const float tone = random.unit();
        for (size_t k = 0; k < 3; ++k) {
            for (size_t a = 0; a < 3; ++a) normals[t[k]][a] += n[a];
            m.indices.push_back(t[k]);
            Corner c;
            c.facet = {k == 0 ? 1.0f : 0.0f, k == 1 ? 1.0f : 0.0f, k == 2 ? 1.0f : 0.0f};
            c.tone = tone;
            m.corners.push_back(c);
        }
    }
    for (size_t i = 0; i < soup.points.size(); ++i) {
        Vertex v;
        v.pos = soup.points[i];
        v.normal = unit(normals[i], {0.0f, 1.0f, 0.0f});
        m.vertices.push_back(v);
    }
    split(m, std::max(spec.edge, 0.01f));
    deal(m, spec, random, area);
    openness(m, spec.distance);
    scatter(m, spec.births, random);
    return m;
}

DotSurface DotSurface::bake(const SurfaceMesh& mesh, const Distance& body) {
    DotSurface out;
    if (mesh.births.empty()) return out;
    const size_t cells = static_cast<size_t>(kBirthSide) * kBirthSide;
    out.births.resize(cells * 8);
    for (size_t i = 0; i < cells; ++i) {
        const SurfaceMesh::Birth& b = mesh.births[i % mesh.births.size()];
        std::copy(b.pos.begin(), b.pos.end(), out.births.begin() + static_cast<std::ptrdiff_t>(4 * i));
        out.births[4 * i + 3] = static_cast<float>(b.band);
        std::copy(b.normal.begin(), b.normal.end(), out.births.begin() + static_cast<std::ptrdiff_t>(4 * (cells + i)));
        out.births[4 * (cells + i) + 3] = SurfaceMesh::push(b.weight, b.spike);
    }
    out.body.reserve(static_cast<size_t>(kBodyRes) * kBodyRes * kBodyRes);
    const auto at = [](int i) { return (static_cast<float>(i) + 0.5f) / kBodyRes * 2.0f - 1.0f; };
    for (int z = 0; z < kBodyRes; ++z) {
        for (int y = 0; y < kBodyRes; ++y) {
            for (int x = 0; x < kBodyRes; ++x) {
                const float d = (body(at(x), at(y), at(z)) - kBodyLo) / (kBodyHi - kBodyLo);
                out.body.push_back(static_cast<uint8_t>(std::lround(std::clamp(d, 0.0f, 1.0f) * 255.0f)));
            }
        }
    }
    return out;
}

}  // namespace geode::viz::burst
