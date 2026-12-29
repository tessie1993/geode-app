#include <jni.h>

#include <algorithm>
#include <array>
#include <cstdint>
#include <iterator>
#include <memory>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

#include "api/geode_api.h"
#include "jni_util.hpp"

namespace {

using geode::jni::guarded;
using geode::jni::utf8String;
using TagsHandle = std::unique_ptr<geode_tags, decltype(&geode_tags_destroy)>;

jbyteArray utf8Bytes(JNIEnv* env, const char* text) {
    const std::string_view view(text);
    jbyteArray out = env->NewByteArray(static_cast<jsize>(view.size()));
    if (out && !view.empty()) {
        env->SetByteArrayRegion(out, 0, static_cast<jsize>(view.size()), reinterpret_cast<const jbyte*>(view.data()));
    }
    return out;
}

// One element of a byte[][] as a std::string; a null element (the caller means "leave unchanged") reads
// as std::nullopt rather than "".
std::optional<std::string> stringAt(JNIEnv* env, jobjectArray texts, jsize index) {
    if (env->ExceptionCheck()) return std::nullopt;
    auto bytes = static_cast<jbyteArray>(env->GetObjectArrayElement(texts, index));
    if (!bytes) return std::nullopt;
    const jsize n = env->GetArrayLength(bytes);
    std::string out(static_cast<size_t>(n), '\0');
    if (n > 0) env->GetByteArrayRegion(bytes, 0, n, reinterpret_cast<jbyte*>(out.data()));
    env->DeleteLocalRef(bytes);
    return out;
}

// A long[] as the C ABI's long long, `count` values; a null or short array reads as zeros.
std::vector<long long> longsOf(JNIEnv* env, jlongArray values, jsize count) {
    std::vector<long long> out(static_cast<size_t>(count), 0);
    if (!values) return out;
    const jsize n = std::min(count, env->GetArrayLength(values));
    std::vector<jlong> raw(static_cast<size_t>(n));
    if (n > 0) env->GetLongArrayRegion(values, 0, n, raw.data());
    std::copy(raw.begin(), raw.end(), out.begin());
    return out;
}

geode_library_index* libraryIndexOf(jlong handle) { return reinterpret_cast<geode_library_index*>(handle); }

// A byte[][] of UTF-8 as C strings: `pointers` point into `owned`. A null array is no cells; a null
// element reads as "".
struct Cells {
    std::vector<std::string> owned;
    std::vector<const char*> pointers;
};

Cells cellsOf(JNIEnv* env, jobjectArray texts) {
    Cells cells;
    const jsize n = texts ? env->GetArrayLength(texts) : 0;
    cells.owned.reserve(static_cast<size_t>(n));
    for (jsize i = 0; i < n; ++i) cells.owned.push_back(stringAt(env, texts, i).value_or(std::string()));
    cells.pointers.reserve(cells.owned.size());
    for (const std::string& s : cells.owned) cells.pointers.push_back(s.c_str());
    return cells;
}

std::string textOf(JNIEnv* env, jbyteArray bytes) {
    std::string text;
    if (!bytes) return text;
    const jsize n = env->GetArrayLength(bytes);
    text.resize(static_cast<size_t>(n));
    if (n > 0) env->GetByteArrayRegion(bytes, 0, n, reinterpret_cast<jbyte*>(text.data()));
    return text;
}

jintArray intsOf(JNIEnv* env, const std::vector<jint>& values) {
    jintArray out = env->NewIntArray(static_cast<jsize>(values.size()));
    if (out && !values.empty()) env->SetIntArrayRegion(out, 0, static_cast<jsize>(values.size()), values.data());
    return out;
}

}  // namespace

extern "C" {

JNIEXPORT jint JNICALL
Java_dev_geode_engine_bridge_TagsNative_tagsRead(JNIEnv* env, jobject, jint fd, jobjectArray texts, jintArray ints,
                                                  jfloatArray gains) {
    return guarded(env, jint{}, [&]() -> jint {
        TagsHandle tags(geode_tags_read(fd), &geode_tags_destroy);
        if (!tags || !texts || !ints || !gains) return -1;
        if (env->GetArrayLength(texts) < GEODE_TAG_TEXT_COUNT || env->GetArrayLength(ints) < 4 ||
            env->GetArrayLength(gains) < 4) {
            return -1;
        }
        for (int i = 0; i < GEODE_TAG_TEXT_COUNT; ++i) {
            jbyteArray bytes = utf8Bytes(env, geode_tags_text(tags.get(), static_cast<GeodeTagText>(i)));
            env->SetObjectArrayElement(texts, i, bytes);
            env->DeleteLocalRef(bytes);
        }
        const size_t art = std::min<size_t>(geode_tags_art_bytes(tags.get()), static_cast<size_t>(INT32_MAX));
        const std::array<jint, 4> numbers{geode_tags_year(tags.get()), geode_tags_track(tags.get()),
                                          geode_tags_duration_ms(tags.get()), static_cast<jint>(art)};
        env->SetIntArrayRegion(ints, 0, 4, numbers.data());
        std::array<jfloat, 4> replayGain{};
        const int mask = geode_tags_replaygain(tags.get(), &replayGain[0], &replayGain[1], &replayGain[2], &replayGain[3]);
        env->SetFloatArrayRegion(gains, 0, 4, replayGain.data());
        return mask;
    });
}

JNIEXPORT jbyteArray JNICALL
Java_dev_geode_engine_bridge_TagsNative_tagsLyrics(JNIEnv* env, jobject, jint fd) {
    return guarded(env, jbyteArray{}, [&]() -> jbyteArray {
        TagsHandle tags(geode_tags_read(fd), &geode_tags_destroy);
        return utf8Bytes(env, geode_tags_lyrics(tags.get()));
    });
}

JNIEXPORT jboolean JNICALL
Java_dev_geode_engine_bridge_TagsNative_tagsWrite(JNIEnv* env, jobject, jint fd, jobjectArray texts, jint year,
                                                   jint track) {
    return guarded(env, jboolean{}, [&]() -> jboolean {
        // A slot beyond the caller's array, or a null element within it, means "leave this field unchanged":
        // both must reach geode_tags_write as a null pointer, not "".
        std::array<std::optional<std::string>, GEODE_TAG_TEXT_COUNT> owned;
        std::array<const char*, GEODE_TAG_TEXT_COUNT> pointers{};
        const jsize count = texts ? env->GetArrayLength(texts) : 0;
        for (int i = 0; i < GEODE_TAG_TEXT_COUNT; ++i) {
            if (i < count) owned[static_cast<size_t>(i)] = stringAt(env, texts, i);
            const std::optional<std::string>& value = owned[static_cast<size_t>(i)];
            pointers[static_cast<size_t>(i)] = value ? value->c_str() : nullptr;
        }
        return geode_tags_write(fd, pointers.data(), year, track) ? JNI_TRUE : JNI_FALSE;
    });
}

JNIEXPORT jint JNICALL
Java_dev_geode_engine_bridge_TagsNative_librarySearch(JNIEnv* env, jobject, jobjectArray rows, jobjectArray request,
                                                       jintArray out) {
    return guarded(env, jint{}, [&]() -> jint {
        // rows: 3 UTF-8 byte arrays per track (title, artist, album); request: query, focus, artist, album, title,
        // a null element meaning absent. Only marshalling here; the matching is core/library/Search.
        if (!rows || !request || !out) return 0;
        const jsize cells = env->GetArrayLength(rows);
        std::vector<std::string> owned(static_cast<size_t>(cells));
        std::vector<const char*> pointers(static_cast<size_t>(cells));
        for (jsize i = 0; i < cells; ++i) {
            owned[static_cast<size_t>(i)] = stringAt(env, rows, i).value_or(std::string());
            pointers[static_cast<size_t>(i)] = owned[static_cast<size_t>(i)].c_str();
        }
        std::array<std::optional<std::string>, 5> asked;
        std::array<const char*, 5> askedPointers{};
        const jsize askedCount = env->GetArrayLength(request);
        for (jsize i = 0; i < 5 && i < askedCount; ++i) {
            asked[static_cast<size_t>(i)] = stringAt(env, request, i);
            const std::optional<std::string>& value = asked[static_cast<size_t>(i)];
            askedPointers[static_cast<size_t>(i)] = value ? value->c_str() : nullptr;
        }
        const jsize capacity = env->GetArrayLength(out);
        std::vector<jint> hits(static_cast<size_t>(capacity));
        const int total = geode_library_search(pointers.data(), static_cast<int>(cells / 3), askedPointers[0],
                                               askedPointers[1], askedPointers[2], askedPointers[3], askedPointers[4],
                                               hits.data(), static_cast<int>(capacity));
        const jsize written = std::min<jsize>(capacity, static_cast<jsize>(total));
        if (written > 0) env->SetIntArrayRegion(out, 0, written, hits.data());
        return total;
    });
}

// The Library screen's index (core/library/Search): rows as in librarySearch, a duration and an added time
// per track. Only marshalling here; folding, order and search are native.
JNIEXPORT jlong JNICALL
Java_dev_geode_engine_bridge_TagsNative_libraryIndexCreate(JNIEnv* env, jobject, jobjectArray rows,
                                                            jlongArray durationsMs, jlongArray addedSec) {
    return guarded(env, jlong{}, [&]() -> jlong {
        if (!rows) return 0;
        const jsize cells = env->GetArrayLength(rows);
        std::vector<std::string> owned(static_cast<size_t>(cells));
        std::vector<const char*> pointers(static_cast<size_t>(cells));
        for (jsize i = 0; i < cells; ++i) {
            owned[static_cast<size_t>(i)] = stringAt(env, rows, i).value_or(std::string());
            pointers[static_cast<size_t>(i)] = owned[static_cast<size_t>(i)].c_str();
        }
        const jsize count = cells / 3;
        const std::vector<long long> durations = longsOf(env, durationsMs, count);
        const std::vector<long long> added = longsOf(env, addedSec, count);
        return reinterpret_cast<jlong>(
            geode_library_index_create(pointers.data(), durations.data(), added.data(), static_cast<int>(count)));
    });
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_TagsNative_libraryIndexDestroy(JNIEnv*, jobject, jlong handle) {
    geode_library_index_destroy(libraryIndexOf(handle));
}

JNIEXPORT jintArray JNICALL
Java_dev_geode_engine_bridge_TagsNative_libraryIndexOrder(JNIEnv* env, jobject, jlong handle, jint sort) {
    return guarded(env, jintArray{}, [&]() -> jintArray {
        const geode_library_index* index = libraryIndexOf(handle);
        std::vector<jint> rows(static_cast<size_t>(geode_library_index_order(index, sort, nullptr, 0)));
        geode_library_index_order(index, sort, rows.data(), static_cast<int>(rows.size()));
        return intsOf(env, rows);
    });
}

JNIEXPORT jintArray JNICALL
Java_dev_geode_engine_bridge_TagsNative_libraryIndexSearch(JNIEnv* env, jobject, jlong handle, jbyteArray query) {
    return guarded(env, jintArray{}, [&]() -> jintArray {
        std::string text;
        if (query) {
            const jsize n = env->GetArrayLength(query);
            text.resize(static_cast<size_t>(n));
            if (n > 0) env->GetByteArrayRegion(query, 0, n, reinterpret_cast<jbyte*>(text.data()));
        }
        const geode_library_index* index = libraryIndexOf(handle);
        std::vector<jint> packed(static_cast<size_t>(geode_library_index_search(index, text.c_str(), nullptr, 0)));
        geode_library_index_search(index, text.c_str(), packed.data(), static_cast<int>(packed.size()));
        return intsOf(env, packed);
    });
}

// The global search sheet (core/library/Search): GEODE_SEARCH_SHEET_FIELDS UTF-8 cells per track, one preferred
// flag per track, the playlist and preset names, GEODE_SEARCH_SHEET_STYLE_FIELDS cells per style, and the query. Only marshalling here; the buffer is sized for
// every row, so native searches once.
JNIEXPORT jintArray JNICALL
Java_dev_geode_engine_bridge_TagsNative_searchSheet(JNIEnv* env, jobject, jobjectArray tracks, jbooleanArray preferred,
                                                     jobjectArray playlists, jobjectArray presets, jobjectArray styles,
                                                     jbyteArray query) {
    return guarded(env, jintArray{}, [&]() -> jintArray {
        const Cells trackCells = cellsOf(env, tracks);
        const Cells playlistNames = cellsOf(env, playlists);
        const Cells presetNames = cellsOf(env, presets);
        const Cells styleCells = cellsOf(env, styles);
        const size_t styleCount = styleCells.pointers.size() / GEODE_SEARCH_SHEET_STYLE_FIELDS;
        const auto count = static_cast<jsize>(trackCells.pointers.size() / GEODE_SEARCH_SHEET_FIELDS);
        std::vector<jboolean> flags(static_cast<size_t>(count), JNI_FALSE);
        const jsize flagged = preferred ? std::min(count, env->GetArrayLength(preferred)) : 0;
        if (flagged > 0) env->GetBooleanArrayRegion(preferred, 0, flagged, flags.data());
        const std::string text = textOf(env, query);
        const size_t capacity = GEODE_SEARCH_SHEET_LISTS + static_cast<size_t>(count) + playlistNames.pointers.size() +
                                presetNames.pointers.size() + styleCount;
        std::vector<jint> packed(capacity);
        const int total = geode_search_sheet(trackCells.pointers.data(), flags.data(), static_cast<int>(count),
                                             playlistNames.pointers.data(), static_cast<int>(playlistNames.pointers.size()),
                                             presetNames.pointers.data(), static_cast<int>(presetNames.pointers.size()),
                                             styleCells.pointers.data(), static_cast<int>(styleCount), text.c_str(), packed.data(), static_cast<int>(capacity));
        packed.resize(std::min(capacity, static_cast<size_t>(std::max(total, 0))));
        return intsOf(env, packed);
    });
}

// An .lrc as the wire form of core/library/Lyrics (see geode_lyrics_parse). Only marshalling here.
JNIEXPORT jbyteArray JNICALL
Java_dev_geode_engine_bridge_TagsNative_lyricsParse(JNIEnv* env, jobject, jbyteArray text) {
    return guarded(env, jbyteArray{}, [&]() -> jbyteArray {
        // Lyrics embedded in a track are as long as its tags say: past the lyrics limit they are not copied, and are none.
        if (text && env->GetArrayLength(text) > GEODE_LYRICS_MAX_BYTES) return env->NewByteArray(0);
        const std::string source = textOf(env, text);
        const int len = static_cast<int>(source.size());
        std::string wire(static_cast<size_t>(geode_lyrics_parse(source.data(), len, nullptr, 0)), '\0');
        geode_lyrics_parse(source.data(), len, wire.data(), static_cast<int>(wire.size()) + 1);
        // By its length: a NUL in the lyrics stays in their text.
        jbyteArray out = env->NewByteArray(static_cast<jsize>(wire.size()));
        if (out && !wire.empty()) {
            env->SetByteArrayRegion(out, 0, static_cast<jsize>(wire.size()), reinterpret_cast<const jbyte*>(wire.data()));
        }
        return out;
    });
}

JNIEXPORT jint JNICALL
Java_dev_geode_engine_bridge_TagsNative_lyricsIndexAt(JNIEnv* env, jobject, jlongArray timesMs, jlong positionMs) {
    return guarded(env, jint{}, [&]() -> jint {
        if (!timesMs) return -1;
        const jsize count = env->GetArrayLength(timesMs);
        const std::vector<long long> times = longsOf(env, timesMs, count);
        return geode_lyrics_index_at(times.data(), static_cast<int>(count), positionMs);
    });
}

// The lyrics over the live picture ask this on every frame of a fade, so nothing here allocates.
JNIEXPORT jint JNICALL
Java_dev_geode_engine_bridge_TagsNative_lyricsCueAt(JNIEnv* env, jobject, jlongArray timesMs, jlong positionMs,
                                                    jboolean fades, jfloatArray out) {
    if (!timesMs || !out || env->GetArrayLength(out) < 3) return -1;
    const jsize count = env->GetArrayLength(timesMs);
    geode_lyrics_cue cue{-1, 0.0f, -1, 0.0f};
    if (void* times = env->GetPrimitiveArrayCritical(timesMs, nullptr)) {
        static_assert(sizeof(jlong) == sizeof(long long));
        geode_lyrics_cue_at(static_cast<const long long*>(times), static_cast<int>(count), positionMs, fades ? 1 : 0, &cue);
        env->ReleasePrimitiveArrayCritical(timesMs, times, JNI_ABORT);
    }
    const jfloat values[] = {cue.alpha, static_cast<jfloat>(cue.previous), cue.previous_alpha};
    env->SetFloatArrayRegion(out, 0, 3, values);
    return cue.line;
}

JNIEXPORT void JNICALL
Java_dev_geode_engine_bridge_TagsNative_lyricsPaint(JNIEnv* env, jobject, jint frameWidth, jint frameHeight, jfloatArray out) {
    geode_lyrics_paint p{};
    geode_lyrics_paint_for(frameWidth, frameHeight, &p);
    const jfloat values[] = {static_cast<jfloat>(p.max_width), static_cast<jfloat>(p.max_height), static_cast<jfloat>(p.max_lines),
                             p.outline_em, p.shadow_em, p.pad_em, p.sizes_px[0], p.sizes_px[1], p.sizes_px[2]};
    static_assert(std::size(values) == 6 + GEODE_LYRICS_SIZES);
    if (out && env->GetArrayLength(out) >= static_cast<jsize>(std::size(values))) {
        env->SetFloatArrayRegion(out, 0, static_cast<jsize>(std::size(values)), values);
    }
}

JNIEXPORT jlong JNICALL
Java_dev_geode_engine_bridge_TagsNative_lyricsPlace(JNIEnv*, jobject, jint frameWidth, jint frameHeight, jint tileWidth,
                                                    jint tileHeight, jint foot) {
    int x = 0;
    int y = 0;
    geode_lyrics_place(frameWidth, frameHeight, tileWidth, tileHeight, foot, &x, &y);
    return static_cast<jlong>((static_cast<uint64_t>(static_cast<uint32_t>(x)) << 32) | static_cast<uint32_t>(y));
}

// The charset of an unlabelled text file (core/library/CodePage).
JNIEXPORT jstring JNICALL
Java_dev_geode_engine_bridge_TagsNative_textCodePage(JNIEnv* env, jobject, jbyteArray text) {
    return guarded(env, jstring{}, [&]() -> jstring {
        const std::string source = textOf(env, text);
        return utf8String(env, geode_text_code_page(source.data(), static_cast<int>(source.size())));
    });
}

// A picked playlist file (core/library/Playlist): the file's name and bytes in, the wire text out. Only marshalling
// here; both cross as byte[] so a name or title outside the BMP survives.
JNIEXPORT jbyteArray JNICALL
Java_dev_geode_engine_bridge_TagsNative_playlistParse(JNIEnv* env, jobject, jbyteArray fileName, jbyteArray data) {
    return guarded(env, jbyteArray{}, [&]() -> jbyteArray {
        // A file past the limit is refused before it is copied, with the record geode_playlist_parse gives it.
        if (data && env->GetArrayLength(data) > GEODE_PLAYLIST_MAX_BYTES) return utf8Bytes(env, "E\x1flarger than a playlist file");
        const std::string name = textOf(env, fileName);
        const std::string bytes = textOf(env, data);
        const auto* raw = reinterpret_cast<const unsigned char*>(bytes.data());
        std::string text(4096, '\0');
        const int need = geode_playlist_parse(name.c_str(), raw, static_cast<int>(bytes.size()), text.data(),
                                              static_cast<int>(text.size()));
        if (static_cast<size_t>(need) >= text.size()) {
            text.assign(static_cast<size_t>(need) + 1, '\0');
            geode_playlist_parse(name.c_str(), raw, static_cast<int>(bytes.size()), text.data(), static_cast<int>(text.size()));
        }
        jbyteArray out = env->NewByteArray(static_cast<jsize>(need));
        if (out && need > 0) {
            env->SetByteArrayRegion(out, 0, static_cast<jsize>(need), reinterpret_cast<const jbyte*>(text.data()));
        }
        return out;
    });
}

}  // extern "C"
