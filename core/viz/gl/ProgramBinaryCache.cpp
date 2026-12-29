#include "viz/gl/ProgramBinaryCache.hpp"

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <cstdio>
#include <filesystem>
#include <fstream>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

#include "util/Log.hpp"
#include "viz/gl/CacheSentinels.hpp"
#include "viz/gl/CacheTouchPolicy.hpp"
#include "viz/gl/GlProber.hpp"
#include "util/Sha256.hpp"

namespace geode::viz {

namespace fs = std::filesystem;

namespace {

constexpr const char* kTag = "ProgramCache";
constexpr uint32_t kSchema = 1;
constexpr uint32_t kMagic = 0x47454F44;
constexpr const char* kRootDir = "gl-program-binaries";
constexpr const char* kProbationDir = "new";
constexpr const char* kProvenDir = "kept";
constexpr const char* kSentinelFile = "loading";
constexpr const char* kDisabledFile = "disabled";
constexpr const char* kTempPrefix = "tmp-";
constexpr size_t kHeaderBytes = 16;
constexpr size_t kKeyBytes = 16;
constexpr size_t kNamespaceBytes = 8;
constexpr uintmax_t kMaxTotalBytes = 24ull * 1024ull * 1024ull;
constexpr size_t kMaxEntries = 512;
constexpr GLint kMaxEntryBytes = 4 * 1024 * 1024;
constexpr size_t kWriteQueueLimit = 32;
constexpr int kSweepAfterWrites = 32;

uint32_t readBigEndian(const unsigned char* at) {
    return (static_cast<uint32_t>(at[0]) << 24) | (static_cast<uint32_t>(at[1]) << 16) | (static_cast<uint32_t>(at[2]) << 8) | at[3];
}

void writeBigEndian(std::ofstream& out, uint32_t value) {
    const unsigned char bytes[4] = {static_cast<unsigned char>(value >> 24), static_cast<unsigned char>(value >> 16),
                                    static_cast<unsigned char>(value >> 8), static_cast<unsigned char>(value)};
    out.write(reinterpret_cast<const char*>(bytes), 4);
}

bool isFile(const std::string& path) {
    std::error_code ec;
    return fs::is_regular_file(path, ec);
}

bool ensureDir(const std::string& dir) {
    std::error_code ec;
    fs::create_directories(dir, ec);
    return fs::is_directory(dir, ec);
}

// -1 unless `path` opens as a regular file; `size` is its length.
int openEntry(const std::string& path, uintmax_t* size) {
    const int fd = ::open(path.c_str(), O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -1;
    struct stat info {};
    if (::fstat(fd, &info) != 0 || !S_ISREG(info.st_mode) || info.st_size < 0) {
        ::close(fd);
        return -1;
    }
    *size = static_cast<uintmax_t>(info.st_size);
    return fd;
}

bool readAll(int fd, unsigned char* into, size_t count) {
    while (count > 0) {
        const ssize_t got = ::read(fd, into, count);
        if (got < 0 && errno == EINTR) continue;
        if (got <= 0) return false;
        into += got;
        count -= static_cast<size_t>(got);
    }
    return true;
}

std::vector<fs::directory_entry> filesIn(const std::string& dir) {
    std::vector<fs::directory_entry> out;
    // increment(ec), never a range-for: its ++ throws, and nothing on the writer thread catches.
    std::error_code ec;
    std::error_code entryEc;
    for (fs::directory_iterator it(dir, ec); !ec && it != fs::directory_iterator(); it.increment(ec)) {
        if (it->is_regular_file(entryEc)) out.push_back(*it);
    }
    return out;
}

}  // namespace

ProgramBinaryCache::ProgramBinaryCache() : writer_([this] { writerLoop(); }) {}

ProgramBinaryCache::~ProgramBinaryCache() {
    {
        std::lock_guard<std::mutex> lock(mutex_);
        stopping_ = true;
    }
    wake_.notify_all();
    if (writer_.joinable()) writer_.join();
}

void ProgramBinaryCache::install(const std::string& appCacheDir) {
    if (!root_.empty()) return;
    root_ = appCacheDir + "/" + kRootDir;
}

void ProgramBinaryCache::prime() {
    if (state_ != State::Unprimed || root_.empty()) return;
    openStore();
    // Once per process: a later renderer's prune would delete the first one's in-flight temp files.
    // Off as well as on: other drivers' folders are dead weight either way, and an off namespace keeps
    // its own folder (its disabled mark). A driver with no binary formats never opens a namespace, so
    // firstInProcess_ stays false and nothing is pruned for it.
    if (firstInProcess_) submit([this] { prune(); });
}

std::optional<ProgramKey> ProgramBinaryCache::keyFor(const std::string& vertexSrc, const std::string& fragmentSrc) {
    prime();
    if (state_ != State::On) return std::nullopt;
    Sha256 digest;
    digest.updateInt(kSchema);
    digest.updateFramed(vertexSrc);
    digest.updateFramed(fragmentSrc);
    return ProgramKey{Sha256::hex(digest.digest(), kKeyBytes)};
}

void ProgramBinaryCache::markRetrievable(GLuint program) {
    if (state_ != State::On) return;
    glProgramParameteri(program, GL_PROGRAM_BINARY_RETRIEVABLE_HINT, GL_TRUE);
}

GLuint ProgramBinaryCache::load(const ProgramKey& key) {
    if (state_ != State::On) return 0;
    std::string file = proven_ + "/" + key.hex;
    uintmax_t size = 0;
    int fd = openEntry(file, &size);
    const bool fromProbation = fd < 0;
    if (fromProbation) {
        file = probation_ + "/" + key.hex;
        fd = openEntry(file, &size);
    }
    if (fd < 0) return 0;

    const auto entry = readEntry(fd, size);
    ::close(fd);
    if (!entry) {
        submit([file] { std::remove(file.c_str()); });
        return 0;
    }
    const GLuint program = glCreateProgram();
    if (program == 0) return 0;
    loadGuarded(program, entry->format, entry->payload.get(), entry->size);
    prober::drainErrors();

    GLint status = 0;
    glGetProgramiv(program, GL_LINK_STATUS, &status);
    if (status == 0) {
        glDeleteProgram(program);
        GEODE_LOGW(kTag, "driver rejected its own program binary; recompiling from source");
        submit([file] { std::remove(file.c_str()); });
        return 0;
    }
    touch(file, fromProbation);
    return program;
}

void ProgramBinaryCache::store(const ProgramKey& key, GLuint program) {
    if (state_ != State::On) return;
    GLint size = 0;
    glGetProgramiv(program, GL_PROGRAM_BINARY_LENGTH, &size);
    if (size <= 0 || size > kMaxEntryBytes) return;
    std::vector<unsigned char> payload(static_cast<size_t>(size));
    GLsizei written = 0;
    GLenum format = 0;
    glGetProgramBinary(program, size, &written, &format, payload.data());
    prober::drainErrors();
    if (written <= 0 || written > size) return;
    payload.resize(static_cast<size_t>(written));
    submit([this, key, format, payload = std::move(payload)]() mutable { write(key, format, std::move(payload)); });
}

bool ProgramBinaryCache::has(const ProgramKey& key) const {
    return state_ == State::On && (isFile(proven_ + "/" + key.hex) || isFile(probation_ + "/" + key.hex));
}

GLuint ProgramBinaryCache::adopt(const ProgramBinary& binary) {
    if (state_ != State::On || binary.bytes.empty()) return 0;
    const GLuint program = glCreateProgram();
    if (program == 0) return 0;
    loadGuarded(program, binary.format, binary.bytes.data(), binary.bytes.size());
    prober::drainErrors();
    GLint status = 0;
    glGetProgramiv(program, GL_LINK_STATUS, &status);
    if (status != 0) return program;
    glDeleteProgram(program);
    GEODE_LOGW(kTag, "driver rejected a binary from its own second context");
    return 0;
}

void ProgramBinaryCache::keep(const ProgramKey& key, const ProgramBinary& binary) {
    if (state_ != State::On || binary.bytes.empty() || binary.bytes.size() > static_cast<size_t>(kMaxEntryBytes)) return;
    submit([this, key, binary]() mutable { write(key, binary.format, std::move(binary.bytes)); });
}

void ProgramBinaryCache::openStore() {
    const GlIdentity identity = prober::identity();
    GLint count = 0;
    glGetIntegerv(GL_NUM_PROGRAM_BINARY_FORMATS, &count);
    prober::drainErrors();
    if (count <= 0) {
        state_ = State::Off;
        GEODE_LOGI(kTag, "program binary cache off: driver exposes no program binary formats");
        return;
    }
    formats_.assign(static_cast<size_t>(count), 0);
    glGetIntegerv(GL_PROGRAM_BINARY_FORMATS, formats_.data());
    prober::drainErrors();

    Sha256 digest;
    digest.updateInt(kSchema);
    digest.updateFramed(identity.vendor);
    digest.updateFramed(identity.renderer);
    digest.updateFramed(identity.versionString);
    namespace_ = root_ + "/ns-" + Sha256::hex(digest.digest(), kNamespaceBytes);

    sentinel_ = namespace_ + "/" + kSentinelFile;
    // Only the first open in this process may read a sentinel as a crash: after that, a sentinel is
    // another live renderer's load in this process (#381). The check runs under the process lock,
    // so a renderer opening at the same moment waits for it and then sees its disabled file.
    bool crashed = false;
    firstInProcess_ = CacheSentinels::process().open(namespace_, [&] {
        if (isFile(namespace_ + "/" + kDisabledFile) || !isFile(sentinel_)) return;
        std::error_code ec;
        fs::remove_all(namespace_, ec);
        ensureDir(namespace_);
        std::ofstream(namespace_ + "/" + kDisabledFile).close();
        crashed = true;
    });
    if (crashed) {
        GEODE_LOGW(kTag, "a previous run died inside glProgramBinary; disabling the cache for this driver");
        state_ = State::Off;
        return;
    }
    if (isFile(namespace_ + "/" + kDisabledFile)) {
        state_ = State::Off;
        GEODE_LOGI(kTag, "program binary cache off: a previous run did not survive glProgramBinary on this driver");
        return;
    }
    probation_ = namespace_ + "/" + kProbationDir;
    proven_ = namespace_ + "/" + kProvenDir;
    if (!ensureDir(probation_) || !ensureDir(proven_)) {
        state_ = State::Off;
        GEODE_LOGI(kTag, "program binary cache off: could not create %s", namespace_.c_str());
        return;
    }
    state_ = State::On;
    GEODE_LOGI(kTag, "program binary cache at %s, %d format(s)", fs::path(namespace_).filename().c_str(), count);
}

std::optional<ProgramBinaryCache::Entry> ProgramBinaryCache::readEntry(int fd, uintmax_t size) const {
    if (size <= kHeaderBytes || size - kHeaderBytes > static_cast<uintmax_t>(kMaxEntryBytes)) return std::nullopt;
    unsigned char header[kHeaderBytes];
    if (!readAll(fd, header, kHeaderBytes)) return std::nullopt;
    const uint32_t magic = readBigEndian(header);
    const uint32_t schema = readBigEndian(header + 4);
    const uint32_t format = readBigEndian(header + 8);
    const uint32_t length = readBigEndian(header + 12);
    if (magic != kMagic || schema != kSchema) return std::nullopt;
    if (length == 0 || size - kHeaderBytes != length) return std::nullopt;
    if (std::find(formats_.begin(), formats_.end(), static_cast<GLint>(format)) == formats_.end()) return std::nullopt;
    Entry entry;
    entry.format = format;
    entry.size = length;
    entry.payload.reset(new unsigned char[length]);
    if (!readAll(fd, entry.payload.get(), length)) return std::nullopt;
    return entry;
}

void ProgramBinaryCache::loadGuarded(GLuint program, GLenum format, const unsigned char* bytes, size_t size) {
    // Counted across the process: renderers loading at once share one sentinel file, which exists
    // from the first one's start to the last one's end.
    const bool arming = !sentinelSpent_;
    if (arming) {
        sentinelSpent_ = true;
        CacheSentinels::process().arm(sentinel_, [this] { std::ofstream(sentinel_).close(); });
    }
    glProgramBinary(program, format, bytes, static_cast<GLsizei>(size));
    if (arming) CacheSentinels::process().disarm(sentinel_, [this] { std::remove(sentinel_.c_str()); });
}

void ProgramBinaryCache::submit(std::function<void()> work) {
    {
        std::lock_guard<std::mutex> lock(mutex_);
        if (stopping_ || queue_.size() >= kWriteQueueLimit) return;
        queue_.push_back(std::move(work));
    }
    wake_.notify_one();
}

void ProgramBinaryCache::writerLoop() {
    while (true) {
        std::function<void()> work;
        {
            std::unique_lock<std::mutex> lock(mutex_);
            wake_.wait(lock, [this] { return stopping_ || !queue_.empty(); });
            if (stopping_ && queue_.empty()) return;
            work = std::move(queue_.front());
            queue_.pop_front();
        }
        work();
    }
}

void ProgramBinaryCache::touch(const std::string& file, bool fromProbation) {
    const std::string proven = proven_;
    submit([file, fromProbation, proven] {
        std::error_code ec;
        std::string landed = file;
        if (!fromProbation) {
            const auto stamped = fs::last_write_time(file, ec);
            if (!ec && !touchDue(false, fs::file_time_type::clock::now() - stamped)) return;
            ec.clear();
        }
        if (fromProbation) {
            landed = proven + "/" + fs::path(file).filename().string();
            fs::rename(file, landed, ec);
        }
        fs::last_write_time(landed, fs::file_time_type::clock::now(), ec);
    });
}

void ProgramBinaryCache::write(const ProgramKey& key, GLenum format, std::vector<unsigned char> payload) {
    if (isFile(proven_ + "/" + key.hex)) return;
    const auto stamp = std::chrono::steady_clock::now().time_since_epoch().count();
    const std::string temp = namespace_ + "/" + kTempPrefix + key.hex + "-" + std::to_string(stamp);
    {
        std::ofstream out(temp, std::ios::binary | std::ios::trunc);
        if (!out) return;
        writeBigEndian(out, kMagic);
        writeBigEndian(out, kSchema);
        writeBigEndian(out, format);
        writeBigEndian(out, static_cast<uint32_t>(payload.size()));
        out.write(reinterpret_cast<const char*>(payload.data()), static_cast<std::streamsize>(payload.size()));
    }
    std::error_code ec;
    fs::rename(temp, probation_ + "/" + key.hex, ec);
    if (ec) {
        std::remove(temp.c_str());
        return;
    }
    writesSinceSweep_++;
    bool idle;
    {
        std::lock_guard<std::mutex> lock(mutex_);
        idle = queue_.empty();
    }
    if (idle || writesSinceSweep_ >= kSweepAfterWrites) {
        writesSinceSweep_ = 0;
        sweep();
    }
}

void ProgramBinaryCache::sweep() {
    struct Aged {
        fs::path path;
        uintmax_t size;
        fs::file_time_type time;
    };
    std::error_code ec;
    // file_size answers uintmax_t(-1) on an error; counted as is, one unreadable entry could make the
    // total look over the cap and the loop below delete every program.
    auto sizeOf = [&ec](const fs::directory_entry& f) {
        const uintmax_t size = f.file_size(ec);
        return ec ? uintmax_t{0} : size;
    };
    // Each file is read once, here: another renderer's writer may stamp, move or delete one at any moment, and a time
    // that changes while std::sort runs sends it past the end. An unreadable time is file_time_type::min(), the oldest.
    std::vector<Aged> order;
    uintmax_t bytes = 0;
    for (const auto& dir : {probation_, proven_}) {
        for (const auto& f : filesIn(dir)) {
            order.push_back({f.path(), sizeOf(f), f.last_write_time(ec)});
            bytes += order.back().size;
        }
    }
    size_t count = order.size();
    if (bytes <= kMaxTotalBytes && count <= kMaxEntries) return;
    // Oldest first across both folders. Emptying probation first would delete each new program as
    // soon as the kept folder alone filled the cache, so styles met late would never be cached.
    std::sort(order.begin(), order.end(), [](const Aged& a, const Aged& b) { return a.time < b.time; });
    for (const auto& file : order) {
        if (bytes <= kMaxTotalBytes && count <= kMaxEntries) return;
        if (fs::remove(file.path, ec)) {
            bytes -= file.size;
            count--;
        }
    }
}

void ProgramBinaryCache::prune() {
    std::error_code ec;
    std::error_code removeEc;
    const std::string live = fs::path(namespace_).filename().string();
    for (fs::directory_iterator it(root_, ec); !ec && it != fs::directory_iterator(); it.increment(ec)) {
        if (it->path().filename().string() == live) continue;
        fs::remove_all(it->path(), removeEc);
    }
    ec.clear();
    for (fs::directory_iterator it(namespace_, ec); !ec && it != fs::directory_iterator(); it.increment(ec)) {
        const std::string name = it->path().filename().string();
        if (name.rfind(kTempPrefix, 0) != 0) continue;
        fs::remove(it->path(), removeEc);
    }
}

}  // namespace geode::viz
