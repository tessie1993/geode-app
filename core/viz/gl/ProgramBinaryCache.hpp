#pragma once
#include <GLES3/gl3.h>

#include <condition_variable>
#include <cstddef>
#include <cstdint>
#include <deque>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <thread>
#include <vector>

namespace geode::viz {

struct ProgramKey {
    std::string hex;
};

// A linked program as the driver hands it out (glGetProgramBinary).
struct ProgramBinary {
    GLenum format = 0;
    std::vector<unsigned char> bytes;
};

// Persistent glGetProgramBinary/glProgramBinary cache; same directory and entry layout as ProgramBinaryCache.kt.
class ProgramBinaryCache {
public:
    ProgramBinaryCache();
    ~ProgramBinaryCache();
    ProgramBinaryCache(const ProgramBinaryCache&) = delete;
    ProgramBinaryCache& operator=(const ProgramBinaryCache&) = delete;

    void install(const std::string& appCacheDir);
    void prime();
    std::optional<ProgramKey> keyFor(const std::string& vertexSrc, const std::string& fragmentSrc);
    void markRetrievable(GLuint program);
    GLuint load(const ProgramKey& key);
    void store(const ProgramKey& key, GLuint program);
    // Binaries may be loaded and stored on this driver: primed, with a folder, and no earlier crash in glProgramBinary.
    bool on() const { return state_ == State::On; }
    // `key` is on disk already.
    bool has(const ProgramKey& key) const;
    // A program from a binary another context of this process made (viz/gl/CompileHelper), under the same crash guard
    // as load(); 0 when the driver refuses it.
    GLuint adopt(const ProgramBinary& binary);
    // Writes such a binary to disk, as store() does a program's.
    void keep(const ProgramKey& key, const ProgramBinary& binary);

private:
    enum class State { Unprimed, Off, On };
    struct Entry {
        GLenum format = 0;
        size_t size = 0;
        std::unique_ptr<unsigned char[]> payload;
    };

    void openStore();
    std::optional<Entry> readEntry(int fd, uintmax_t size) const;
    void loadGuarded(GLuint program, GLenum format, const unsigned char* bytes, size_t size);
    void submit(std::function<void()> work);
    void writerLoop();
    void write(const ProgramKey& key, GLenum format, std::vector<unsigned char> payload);
    void sweep();
    void prune();
    void touch(const std::string& file, bool fromProbation);

    std::string root_;
    State state_ = State::Unprimed;
    std::string namespace_;
    std::string probation_;
    std::string proven_;
    std::string sentinel_;
    std::vector<GLint> formats_;
    bool sentinelSpent_ = false;
    bool firstInProcess_ = false;
    int writesSinceSweep_ = 0;

    std::mutex mutex_;
    std::condition_variable wake_;
    std::deque<std::function<void()>> queue_;
    bool stopping_ = false;
    std::thread writer_;
};

}  // namespace geode::viz
