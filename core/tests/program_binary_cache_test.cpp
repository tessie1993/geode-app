// Host-side checks for ProgramBinaryCache (core/viz/gl/ProgramBinaryCache.hpp) over a faked GL and a real directory:
// a stored binary comes back byte for byte in a later run, from the probation folder and from the kept one, and an
// entry that is cut short, padded, mislabelled or in a format the driver no longer lists is refused and deleted. A full
// cache drops its oldest entries, whichever folder they are in, on one reading of each.
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <map>
#include <memory>
#include <set>
#include <string>
#include <vector>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include "viz/gl/GlProber.hpp"
#include "viz/gl/ProgramBinaryCache.hpp"

using namespace geode::viz;
namespace fs = std::filesystem;

namespace fake {

constexpr GLenum kFormat = 0x9130;

struct Context {
    GLuint next = 1;
    std::set<GLuint> programs;
    std::map<GLuint, std::vector<unsigned char>> binary;
    std::map<GLuint, GLenum> format;
    int binaryLoads = 0;
};
Context gl;

std::atomic<int> agedReads{0};  // times an "aged-" entry's metadata was read, on the cache's writer thread

}  // namespace fake

extern "C" {
// Stands in front of libc's for the filesystem library, to count its reads.
int stat(const char* path, struct stat* info) noexcept {
    if (std::string(path).find("/aged-") != std::string::npos) ++fake::agedReads;
    return ::fstatat(AT_FDCWD, path, info, 0);
}
int __android_log_print(int, const char*, const char*, ...) { return 0; }
GLuint glCreateProgram(void) {
    const GLuint name = fake::gl.next++;
    fake::gl.programs.insert(name);
    return name;
}
void glDeleteProgram(GLuint program) { fake::gl.programs.erase(program); }
void glGetIntegerv(GLenum pname, GLint* data) {
    if (pname == GL_NUM_PROGRAM_BINARY_FORMATS) *data = 1;
    if (pname == GL_PROGRAM_BINARY_FORMATS) *data = static_cast<GLint>(fake::kFormat);
}
void glProgramParameteri(GLuint, GLenum, GLint) {}
void glGetProgramiv(GLuint program, GLenum pname, GLint* params) {
    const auto it = fake::gl.binary.find(program);
    if (pname == GL_PROGRAM_BINARY_LENGTH) {
        *params = it == fake::gl.binary.end() ? 0 : static_cast<GLint>(it->second.size());
    } else {
        *params = it == fake::gl.binary.end() ? 0 : 1;
    }
}
void glGetProgramBinary(GLuint program, GLsizei bufSize, GLsizei* length, GLenum* binaryFormat, void* binary) {
    const auto& bytes = fake::gl.binary[program];
    const size_t n = std::min(bytes.size(), static_cast<size_t>(bufSize));
    std::copy(bytes.begin(), bytes.begin() + static_cast<std::ptrdiff_t>(n), static_cast<unsigned char*>(binary));
    *length = static_cast<GLsizei>(n);
    *binaryFormat = fake::kFormat;
}
void glProgramBinary(GLuint program, GLenum binaryFormat, const void* binary, GLsizei length) {
    ++fake::gl.binaryLoads;
    const auto* bytes = static_cast<const unsigned char*>(binary);
    fake::gl.binary[program].assign(bytes, bytes + length);
    fake::gl.format[program] = binaryFormat;
}
}

void geode::viz::prober::drainErrors() {}
GlIdentity geode::viz::prober::identity() { return {"vendor", "renderer", "version"}; }

namespace {

int failures = 0;

void check(bool ok, const char* what) {
    if (ok) return;
    ++failures;
    std::printf("FAIL: %s\n", what);
}

std::vector<unsigned char> pattern(size_t size) {
    std::vector<unsigned char> bytes(size);
    for (size_t i = 0; i < size; ++i) bytes[i] = static_cast<unsigned char>((i * 131 + (i >> 8)) & 0xFF);
    return bytes;
}

// One process run's cache over `dir`; destroying it finishes the writer's queue.
struct Run {
    explicit Run(const std::string& dir) {
        cache = std::make_unique<ProgramBinaryCache>();
        cache->install(dir);
    }
    void finish() { cache.reset(); }
    std::unique_ptr<ProgramBinaryCache> cache;
};

std::string entryPath(const std::string& dir, const std::string& folder, const ProgramKey& key) {
    for (const auto& ns : fs::directory_iterator(dir + "/gl-program-binaries")) {
        const fs::path candidate = ns.path() / folder / key.hex;
        if (fs::exists(candidate)) return candidate.string();
    }
    return {};
}

ProgramKey storeOne(const std::string& dir, const std::string& name, const std::vector<unsigned char>& bytes) {
    Run run(dir);
    const auto key = run.cache->keyFor("vert", name);
    check(key.has_value(), "the cache is on");
    const GLuint program = glCreateProgram();
    fake::gl.binary[program] = bytes;
    run.cache->store(*key, program);
    glDeleteProgram(program);
    run.finish();
    return *key;
}

GLuint loadOne(const std::string& dir, const std::string& name) {
    Run run(dir);
    const auto key = run.cache->keyFor("vert", name);
    const GLuint program = key ? run.cache->load(*key) : 0;
    run.finish();
    return program;
}

void aStoredBinaryComesBackWhole(const std::string& dir) {
    for (const size_t size : {size_t{1}, size_t{4096}, size_t{1500000}}) {
        const std::string name = "whole " + std::to_string(size);
        const auto bytes = pattern(size);
        const ProgramKey key = storeOne(dir, name, bytes);
        check(!entryPath(dir, "new", key).empty(), "a stored entry lands in probation");
        const GLuint first = loadOne(dir, name);
        check(first != 0 && fake::gl.binary[first] == bytes && fake::gl.format[first] == fake::kFormat, "it loads byte for byte from probation");
        check(!entryPath(dir, "kept", key).empty() && entryPath(dir, "new", key).empty(), "a load that linked promotes it");
        const GLuint second = loadOne(dir, name);
        check(second != 0 && second != first && fake::gl.binary[second] == bytes, "and loads byte for byte from the kept folder");
    }
}

void aMissLoadsNothing(const std::string& dir) {
    const int before = fake::gl.binaryLoads;
    check(loadOne(dir, "never stored") == 0, "a key with no entry loads nothing");
    check(fake::gl.binaryLoads == before, "and hands the driver nothing");
}

void aDamagedEntryIsRefusedAndDeleted(const std::string& dir) {
    struct Case {
        const char* name;
        void (*damage)(std::vector<unsigned char>&);
    };
    const Case cases[] = {
        {"cut short", [](std::vector<unsigned char>& file) { file.resize(file.size() - 7); }},
        {"cut inside the header", [](std::vector<unsigned char>& file) { file.resize(9); }},
        {"header only", [](std::vector<unsigned char>& file) { file.resize(16); }},
        {"empty", [](std::vector<unsigned char>& file) { file.clear(); }},
        {"padded", [](std::vector<unsigned char>& file) { file.push_back(0); }},
        {"wrong magic", [](std::vector<unsigned char>& file) { file[0] ^= 0xFF; }},
        {"wrong schema", [](std::vector<unsigned char>& file) { file[7] ^= 0x01; }},
        {"unlisted format", [](std::vector<unsigned char>& file) { file[11] ^= 0x01; }},
        {"length past the file", [](std::vector<unsigned char>& file) { file[12] = 0x7F; }},
        {"length zero", [](std::vector<unsigned char>& file) { file[12] = file[13] = file[14] = file[15] = 0; }},
    };
    for (const Case& c : cases) {
        const std::string name = std::string("damaged ") + c.name;
        const ProgramKey key = storeOne(dir, name, pattern(3000));
        const std::string path = entryPath(dir, "new", key);
        check(!path.empty(), "the entry to damage exists");
        std::vector<unsigned char> file;
        {
            std::ifstream in(path, std::ios::binary);
            file.assign(std::istreambuf_iterator<char>(in), std::istreambuf_iterator<char>());
        }
        check(file.size() == 3016, "an entry is a 16 byte header and the payload");
        c.damage(file);
        {
            std::ofstream out(path, std::ios::binary | std::ios::trunc);
            out.write(reinterpret_cast<const char*>(file.data()), static_cast<std::streamsize>(file.size()));
        }
        const int before = fake::gl.binaryLoads;
        if (loadOne(dir, name) != 0 || fake::gl.binaryLoads != before) {
            ++failures;
            std::printf("FAIL: an entry %s was handed to the driver\n", c.name);
        }
        if (fs::exists(path)) {
            ++failures;
            std::printf("FAIL: an entry %s was left on disk\n", c.name);
        }
    }
}

void aBinaryFromAnotherContextIsKeptAndAdopted(const std::string& dir) {
    const ProgramBinary binary{fake::kFormat, pattern(777)};
    ProgramKey key;
    {
        Run run(dir);
        check(!run.cache->on() && run.cache->adopt(binary) == 0, "nothing is adopted before the cache is primed");
        key = *run.cache->keyFor("vert", "helper");
        check(run.cache->on() && !run.cache->has(key), "not on disk yet");
        const GLuint program = run.cache->adopt(binary);
        check(program != 0 && fake::gl.binary[program] == binary.bytes, "the binary is a program here");
        check(run.cache->adopt({}) == 0, "an empty one is not");
        glDeleteProgram(program);
        run.cache->keep(key, binary);
    }
    {
        Run run(dir);
        run.cache->prime();
        check(run.cache->has(key), "it is on disk");
    }
    const GLuint loaded = loadOne(dir, "helper");
    check(loaded != 0 && fake::gl.binary[loaded] == binary.bytes, "a later run loads it whole");
}

void aFolderUnderAKeyIsNotAnEntry(const std::string& dir) {
    const ProgramKey key = storeOne(dir, "folder", pattern(64));
    const std::string path = entryPath(dir, "new", key);
    fs::remove(path);
    fs::create_directory(path);
    const int before = fake::gl.binaryLoads;
    check(loadOne(dir, "folder") == 0 && fake::gl.binaryLoads == before, "a directory named as a key loads nothing");
}

// Red against: a sort that reads the times from disk as it compares. Another renderer's writer stamps, moves and deletes
// entries meanwhile, and std::sort over answers that change runs past its end. The race itself has no fixed outcome, so
// what is pinned is its cause: each entry is read a set number of times, however many comparisons the sort makes.
void aFullCacheDropsItsOldestOnOneReading(const std::string& parent) {
    constexpr int kEntries = 512;  // the cache's cap
    const std::string dir = parent + "/full";
    const ProgramKey first = storeOne(dir, "first", pattern(64));
    const fs::path ns = fs::path(entryPath(dir, "new", first)).parent_path().parent_path();
    const auto now = fs::file_time_type::clock::now();
    // Ages scattered over the names and both folders, so neither the listing's order nor a folder's is the age's.
    const auto entry = [&ns](int age) { return ns / (age % 2 != 0 ? "new" : "kept") / ("aged-" + std::to_string((age * 197) % kEntries)); };
    for (int age = 1; age <= kEntries; ++age) {
        std::ofstream(entry(age)) << "x";
        fs::last_write_time(entry(age), now - std::chrono::hours(age));
    }
    fake::agedReads = 0;
    const ProgramKey last = storeOne(dir, "last", pattern(64));  // two over the cap
    const int reads = fake::agedReads;
    check(!fs::exists(entry(kEntries)) && !fs::exists(entry(kEntries - 1)), "a full cache drops its two oldest, one from each folder");
    int left = 0;
    for (int age = 1; age <= kEntries; ++age) left += fs::exists(entry(age)) ? 1 : 0;
    check(left == kEntries - 2, "and nothing younger");
    check(!entryPath(dir, "new", first).empty() && !entryPath(dir, "new", last).empty(), "nor the entries just stored");
    check(reads >= kEntries, "the test sees the sweep's reads");
    check(reads <= 4 * kEntries, "a sweep reads each entry's size and time once, not at every comparison");
}

}  // namespace

int main() {
    const std::string dir = (fs::temp_directory_path() / ("geode-pbc-test-" + std::to_string(std::rand()) + "-" + std::to_string(static_cast<long>(::getpid())))).string();
    fs::remove_all(dir);
    fs::create_directories(dir);
    aStoredBinaryComesBackWhole(dir);
    aMissLoadsNothing(dir);
    aDamagedEntryIsRefusedAndDeleted(dir);
    aBinaryFromAnotherContextIsKeptAndAdopted(dir);
    aFolderUnderAKeyIsNotAnEntry(dir);
    aFullCacheDropsItsOldestOnOneReading(dir);
    fs::remove_all(dir);
    if (failures != 0) {
        std::printf("program_binary_cache_test: %d failure(s)\n", failures);
        return 1;
    }
    std::printf("program_binary_cache_test: ok\n");
    return 0;
}
