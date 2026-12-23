// JNI for the shell's rules (core/shell through api/geode_shell_api.h): marshalling only.
#include <jni.h>

#include <algorithm>
#include <string>
#include <vector>

#include "api/geode_shell_api.h"
#include "jni_util.hpp"

namespace {

using geode::jni::Utf8Chars;
using geode::jni::utf8Lines;

// A Java String[] as the standard UTF-8 texts and pointers the C ABI takes; a null entry is NULL when keepNull,
// else empty. Not ok() when an entry could not be read (out of memory, with the exception pending for the
// caller's Java frame).
class Ids {
public:
    Ids(JNIEnv* env, jobjectArray array, bool keepNull = false) {
        if (env->ExceptionCheck()) {
            ok_ = false;
            return;
        }
        const jsize count = array ? env->GetArrayLength(array) : 0;
        texts_.reserve(static_cast<size_t>(count));
        std::vector<bool> absent;
        for (jsize i = 0; i < count; ++i) {
            auto* entry = static_cast<jstring>(env->GetObjectArrayElement(array, i));
            {
                const Utf8Chars chars(env, entry);
                if (entry && !chars.get()) ok_ = false;
                texts_.emplace_back(chars.get() ? chars.get() : "");
                absent.push_back(keepNull && !entry);
            }
            env->DeleteLocalRef(entry);
            if (!ok_ || env->ExceptionCheck()) {
                ok_ = false;
                return;
            }
        }
        for (size_t i = 0; i < texts_.size(); ++i) pointers_.push_back(absent[i] ? nullptr : texts_[i].c_str());
    }
    Ids(const Ids&) = delete;
    Ids& operator=(const Ids&) = delete;
    bool ok() const { return ok_; }
    const char* const* get() const { return pointers_.data(); }
    int count() const { return static_cast<int>(pointers_.size()); }

private:
    std::vector<std::string> texts_;
    std::vector<const char*> pointers_;
    bool ok_ = true;
};

// A Java int[] copied out, padded with zeros to at least `count`.
std::vector<int> intsIn(JNIEnv* env, jintArray array, int count) {
    const jsize n = array ? env->GetArrayLength(array) : 0;
    std::vector<int> out(static_cast<size_t>(n > count ? n : count), 0);
    if (n > 0) env->GetIntArrayRegion(array, 0, n, reinterpret_cast<jint*>(out.data()));
    return out;
}

// A Java String that could not be read must not reach native as "absent".
bool unread(jstring str, const Utf8Chars& chars) { return str && !chars.get(); }

// A text-out list call's whole list as a String[]; `call(out, capacity)` returns the length it needs.
template <typename Call>
jobjectArray linesOf(JNIEnv* env, Call call) {
    char fixed[1024];
    const int need = call(fixed, static_cast<int>(sizeof fixed));
    if (need < static_cast<int>(sizeof fixed)) return utf8Lines(env, fixed);
    std::vector<char> whole(static_cast<size_t>(need) + 1);
    call(whole.data(), need + 1);
    return utf8Lines(env, whole.data());
}

jintArray intsOf(JNIEnv* env, const std::vector<int>& values) {
    const auto count = static_cast<jsize>(values.size());
    jintArray out = env->NewIntArray(count);
    if (out && count > 0) env->SetIntArrayRegion(out, 0, count, reinterpret_cast<const jint*>(values.data()));
    return out;
}

// An int-out call's whole ints as an int[]; null when `call(out, capacity)` returns -1 (none).
template <typename Call>
jintArray intsWhole(JNIEnv* env, Call call) {
    int fixed[64];
    const int need = call(fixed, static_cast<int>(sizeof fixed / sizeof fixed[0]));
    if (need < 0) return nullptr;
    if (need <= static_cast<int>(sizeof fixed / sizeof fixed[0])) return intsOf(env, std::vector<int>(fixed, fixed + need));
    std::vector<int> whole(static_cast<size_t>(need));
    call(whole.data(), need);
    return intsOf(env, whole);
}

// A text-out call's whole text as a String; null when `call(out, capacity)` returns -1 (no text).
template <typename Call>
jstring textOf(JNIEnv* env, Call call) {
    char fixed[512];
    const int need = call(fixed, static_cast<int>(sizeof fixed));
    if (need < 0) return nullptr;
    if (need < static_cast<int>(sizeof fixed)) return geode::jni::utf8String(env, fixed);
    std::vector<char> whole(static_cast<size_t>(need) + 1);
    call(whole.data(), need + 1);
    return geode::jni::utf8String(env, whole.data());
}

void putUtf8(std::string& out, unsigned cp) {
    if (cp == 0) {
        out += static_cast<char>(0xC0);  // modified UTF-8's NUL, so the C string does not end here
        out += static_cast<char>(0x80);
    } else if (cp < 0x80) {
        out += static_cast<char>(cp);
    } else if (cp < 0x800) {
        out += static_cast<char>(0xC0 | (cp >> 6));
        out += static_cast<char>(0x80 | (cp & 0x3F));
    } else if (cp < 0x10000) {
        out += static_cast<char>(0xE0 | (cp >> 12));
        out += static_cast<char>(0x80 | ((cp >> 6) & 0x3F));
        out += static_cast<char>(0x80 | (cp & 0x3F));
    } else {
        out += static_cast<char>(0xF0 | (cp >> 18));
        out += static_cast<char>(0x80 | ((cp >> 12) & 0x3F));
        out += static_cast<char>(0x80 | ((cp >> 6) & 0x3F));
        out += static_cast<char>(0x80 | (cp & 0x3F));
    }
}

// A Java String's UTF-16 as UTF-8 with a NUL as C0 80 and a lone surrogate as its own three bytes, the spellings of
// modified UTF-8 that core/shell/Text reads as the code points String.codePoints() gives. String.getBytes("UTF-8")
// would turn a lone surrogate into '?', and a NUL would end the C string early. For hostile text whose rules look
// at every code point: what an intent or a provider handed over. Null when the string is null.
class Utf16Chars {
public:
    Utf16Chars(JNIEnv* env, jstring str) {
        if (!str || env->ExceptionCheck()) return;
        const jsize n = env->GetStringLength(str);
        std::vector<jchar> units(static_cast<size_t>(n));
        if (n > 0) env->GetStringRegion(str, 0, n, units.data());
        if (env->ExceptionCheck()) return;
        for (size_t i = 0; i < units.size(); ++i) {
            const unsigned c = units[i];
            const bool high = c >= 0xD800 && c <= 0xDBFF;
            const unsigned next = i + 1 < units.size() ? units[i + 1] : 0;
            if (high && next >= 0xDC00 && next <= 0xDFFF) {
                putUtf8(text_, 0x10000 + ((c - 0xD800) << 10) + (next - 0xDC00));
                ++i;
            } else {
                putUtf8(text_, c);
            }
        }
        valid_ = true;
    }
    Utf16Chars(const Utf16Chars&) = delete;
    Utf16Chars& operator=(const Utf16Chars&) = delete;
    const char* get() const { return valid_ ? text_.c_str() : nullptr; }

private:
    std::string text_;
    bool valid_ = false;
};

}  // namespace

extern "C" {

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_exportFpsOptions(JNIEnv* env, jobject) {
    std::vector<int> options(static_cast<size_t>(geode_export_fps_options(nullptr, 0)));
    geode_export_fps_options(options.data(), static_cast<int>(options.size()));
    return intsOf(env, options);
}

JNIEXPORT jint JNICALL Java_dev_geode_engine_bridge_ShellNative_exportFpsRead(JNIEnv*, jobject, jint stored, jint fallback) {
    return geode_export_fps_read(stored, fallback);
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_notificationButtonsOrdered(JNIEnv* env, jobject,
                                                                                            jint chosen) {
    const auto mask = static_cast<unsigned>(chosen);
    std::vector<int> ordered(static_cast<size_t>(geode_notification_buttons_ordered(mask, nullptr, 0)));
    geode_notification_buttons_ordered(mask, ordered.data(), static_cast<int>(ordered.size()));
    return intsOf(env, ordered);
}

JNIEXPORT jint JNICALL Java_dev_geode_engine_bridge_ShellNative_notificationButtonsToggled(JNIEnv*, jobject, jint chosen,
                                                                                       jint button, jboolean on) {
    return static_cast<jint>(geode_notification_buttons_toggled(static_cast<unsigned>(chosen), button, on == JNI_TRUE ? 1 : 0));
}

JNIEXPORT jint JNICALL Java_dev_geode_engine_bridge_ShellNative_behaviourLastScreen(JNIEnv*, jobject, jint last) {
    return geode_behaviour_last_screen(last);
}

JNIEXPORT jint JNICALL Java_dev_geode_engine_bridge_ShellNative_behaviourOpensOn(JNIEnv*, jobject, jint start, jint last) {
    return geode_behaviour_opens_on(start, last);
}

JNIEXPORT jobjectArray JNICALL Java_dev_geode_engine_bridge_ShellNative_styleShelfToggleFavourite(JNIEnv* env, jobject,
                                                                                                jobjectArray favourites,
                                                                                                jstring id) {
    const Ids ids(env, favourites);
    const Utf8Chars chars(env, id);
    if (!ids.ok() || unread(id, chars)) return nullptr;
    return linesOf(env, [&](char* out, int capacity) {
        return geode_style_shelf_toggle_favourite(ids.get(), ids.count(), chars.get(), out, capacity);
    });
}

JNIEXPORT jobjectArray JNICALL Java_dev_geode_engine_bridge_ShellNative_styleShelfPushRecent(JNIEnv* env, jobject,
                                                                                           jobjectArray recents, jstring id) {
    const Ids ids(env, recents);
    const Utf8Chars chars(env, id);
    if (!ids.ok() || unread(id, chars)) return nullptr;
    return linesOf(env, [&](char* out, int capacity) {
        return geode_style_shelf_push_recent(ids.get(), ids.count(), chars.get(), out, capacity);
    });
}

JNIEXPORT jobjectArray JNICALL Java_dev_geode_engine_bridge_ShellNative_styleShelfRemoveRecent(JNIEnv* env, jobject,
                                                                                             jobjectArray recents, jstring id) {
    const Ids ids(env, recents);
    const Utf8Chars chars(env, id);
    if (!ids.ok() || unread(id, chars)) return nullptr;
    return linesOf(env, [&](char* out, int capacity) {
        return geode_style_shelf_remove_recent(ids.get(), ids.count(), chars.get(), out, capacity);
    });
}

JNIEXPORT jobjectArray JNICALL Java_dev_geode_engine_bridge_ShellNative_styleShelfYours(JNIEnv* env, jobject,
                                                                                      jobjectArray favourites,
                                                                                      jobjectArray recents,
                                                                                      jobjectArray order, jstring onScreen) {
    const Ids favouriteIds(env, favourites);
    const Ids recentIds(env, recents);
    const Ids orderIds(env, order);
    const Utf8Chars screen(env, onScreen);
    if (!favouriteIds.ok() || !recentIds.ok() || !orderIds.ok() || unread(onScreen, screen)) return nullptr;
    return linesOf(env, [&](char* out, int capacity) {
        return geode_style_shelf_yours(favouriteIds.get(), favouriteIds.count(), recentIds.get(), recentIds.count(),
                                       orderIds.get(), orderIds.count(), screen.get(), out, capacity);
    });
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_presetFilters(JNIEnv* env, jobject, jobjectArray folders) {
    const Ids ids(env, folders);
    if (!ids.ok()) return nullptr;
    const int chips = geode_preset_filters(ids.get(), ids.count(), nullptr, 0);
    std::vector<int> pairs(static_cast<size_t>(2 * chips));
    geode_preset_filters(ids.get(), ids.count(), pairs.data(), chips);
    return intsOf(env, pairs);
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_presetSections(
    JNIEnv* env, jobject, jobjectArray names, jobjectArray sceneIds, jobjectArray folders, jintArray flags, jint filterKind,
    jstring filterFolder, jstring openStyle) {
    const Ids nameIds(env, names);
    const Ids styleIds(env, sceneIds);
    const Ids folderIds(env, folders);
    const Utf8Chars folder(env, filterFolder);
    const Utf8Chars open(env, openStyle);
    if (!nameIds.ok() || !styleIds.ok() || !folderIds.ok() || unread(filterFolder, folder) || unread(openStyle, open)) return nullptr;
    const int count = std::min({nameIds.count(), styleIds.count(), folderIds.count()});
    const std::vector<int> marks = intsIn(env, flags, count);
    std::vector<int> page(static_cast<size_t>(GEODE_PRESET_SECTIONS_HEAD + 3 * count));
    const int need = geode_preset_sections(nameIds.get(), styleIds.get(), folderIds.get(), marks.data(), count, filterKind,
                                           folder.get(), open.get(), page.data(), static_cast<int>(page.size()));
    page.resize(static_cast<size_t>(need));
    return intsOf(env, page);
}

JNIEXPORT jint JNICALL Java_dev_geode_engine_bridge_ShellNative_presetApplied(JNIEnv* env, jobject, jobjectArray names,
                                                                          jintArray flags, jstring lastTapped) {
    const Ids nameIds(env, names);
    const Utf8Chars tapped(env, lastTapped);
    if (!nameIds.ok() || unread(lastTapped, tapped)) return -1;
    const std::vector<int> marks = intsIn(env, flags, nameIds.count());
    return geode_preset_applied(nameIds.get(), marks.data(), nameIds.count(), tapped.get());
}

JNIEXPORT jint JNICALL Java_dev_geode_engine_bridge_ShellNative_openedAudioRoute(JNIEnv* env, jobject, jstring action,
                                                                             jstring scheme, jstring type,
                                                                             jboolean fromHistory) {
    const Utf16Chars a(env, action);
    const Utf16Chars s(env, scheme);
    const Utf16Chars t(env, type);
    if (env->ExceptionCheck()) return GEODE_OPENED_NOT_OURS;
    return geode_opened_audio_route(a.get(), s.get(), t.get(), fromHistory == JNI_TRUE ? 1 : 0);
}

JNIEXPORT jboolean JNICALL Java_dev_geode_engine_bridge_ShellNative_openedAudioRefuses(JNIEnv* env, jobject, jstring scheme,
                                                                                   jstring authority, jstring ownPackage,
                                                                                   jstring providerPackage,
                                                                                   jboolean readGranted) {
    const Utf16Chars s(env, scheme);
    const Utf16Chars a(env, authority);
    const Utf16Chars own(env, ownPackage);
    const Utf16Chars provider(env, providerPackage);
    if (env->ExceptionCheck()) return JNI_TRUE;
    return geode_opened_audio_refuses(s.get(), a.get(), own.get(), provider.get(), readGranted == JNI_TRUE ? 1 : 0) != 0
               ? JNI_TRUE
               : JNI_FALSE;
}

JNIEXPORT jstring JNICALL Java_dev_geode_engine_bridge_ShellNative_openedAudioDisplayName(JNIEnv* env, jobject, jstring raw) {
    const Utf16Chars chars(env, raw);
    if (env->ExceptionCheck()) return nullptr;
    return textOf(env, [&](char* out, int capacity) { return geode_opened_audio_display_name(chars.get(), out, capacity); });
}

JNIEXPORT jstring JNICALL Java_dev_geode_engine_bridge_ShellNative_openedMediaId(JNIEnv* env, jobject,
                                                                                  jbyteArray random) {
    unsigned char bytes[16] = {};
    const jsize n = random ? env->GetArrayLength(random) : 0;
    if (n > 0) env->GetByteArrayRegion(random, 0, n < 16 ? n : 16, reinterpret_cast<jbyte*>(bytes));
    return textOf(env, [&](char* out, int capacity) { return geode_opened_media_id(bytes, out, capacity); });
}

JNIEXPORT jboolean JNICALL Java_dev_geode_engine_bridge_ShellNative_openedAudioIsOpened(JNIEnv* env, jobject, jstring mediaId) {
    const Utf16Chars chars(env, mediaId);
    if (env->ExceptionCheck()) return JNI_FALSE;
    return geode_opened_audio_is_opened(chars.get()) != 0 ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jobjectArray JNICALL Java_dev_geode_engine_bridge_ShellNative_autoPlaylistRead(JNIEnv* env, jobject, jstring json) {
    const Utf8Chars chars(env, json);
    if (unread(json, chars)) return nullptr;
    geode_auto_playlist* playlist = geode_auto_playlist_read(chars.get(), &geode_catalogue_resolve);
    const int count = geode_auto_playlist_count(playlist);
    jclass type = env->FindClass("java/lang/String");
    jobjectArray out = type ? env->NewObjectArray(count * GEODE_AUTO_ENTRY_FIELDS, type, nullptr) : nullptr;
    for (int i = 0; out && i < count; ++i) {
        for (int f = 0; f < GEODE_AUTO_ENTRY_FIELDS; ++f) {
            const char* field = geode_auto_playlist_field(playlist, i, f);
            if (!field) continue;
            jstring text = geode::jni::utf8String(env, field);
            if (!text) {
                out = nullptr;
                break;
            }
            env->SetObjectArrayElement(out, i * GEODE_AUTO_ENTRY_FIELDS + f, text);
            env->DeleteLocalRef(text);
        }
    }
    geode_auto_playlist_destroy(playlist);
    env->DeleteLocalRef(type);
    return out;
}

JNIEXPORT jstring JNICALL Java_dev_geode_engine_bridge_ShellNative_autoPlaylistToJson(JNIEnv* env, jobject,
                                                                                   jobjectArray fields) {
    const Ids texts(env, fields, true);
    if (!texts.ok()) return nullptr;
    const int count = texts.count() / GEODE_AUTO_ENTRY_FIELDS;
    return textOf(env, [&](char* out, int capacity) { return geode_auto_playlist_to_json(texts.get(), count, out, capacity); });
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_autoVisualsApply(JNIEnv* env, jobject, jintArray state,
                                                                                  jintArray stored, jbooleanArray has,
                                                                                  jint playlistCount) {
    const std::vector<int> now = intsIn(env, state, GEODE_AUTO_SAVED_FIELDS);
    const std::vector<int> saved = intsIn(env, stored, GEODE_AUTO_SAVED_FIELDS);
    unsigned char present[GEODE_AUTO_SAVED_FIELDS] = {};
    const jsize n = has ? env->GetArrayLength(has) : 0;
    if (n > 0) {
        env->GetBooleanArrayRegion(has, 0, n < GEODE_AUTO_SAVED_FIELDS ? n : GEODE_AUTO_SAVED_FIELDS,
                                   reinterpret_cast<jboolean*>(present));
    }
    std::vector<int> read(GEODE_AUTO_SAVED_FIELDS);
    geode_auto_visuals_apply(now.data(), saved.data(), present, playlistCount, read.data());
    return intsOf(env, read);
}

// The onboarding tour (core/shell/Tour). A run and a progress cross as the ints geode_shell_api.h spells; a null run is
// no run.
JNIEXPORT jboolean JNICALL Java_dev_geode_engine_bridge_ShellNative_tourReached(JNIEnv*, jobject, jint spot, jint shown,
                                                                            jint place, jboolean playing) {
    return geode_tour_reached(spot, static_cast<unsigned>(shown), place, playing == JNI_TRUE ? 1 : 0) != 0 ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_tourStep(JNIEnv* env, jobject, jintArray run, jint shown,
                                                                          jint place, jboolean playing) {
    const std::vector<int> r = intsIn(env, run, 0);
    int step[3] = {};
    if (geode_tour_step(r.data(), static_cast<int>(r.size()), static_cast<unsigned>(shown), place, playing == JNI_TRUE ? 1 : 0,
                        step) == 0) {
        return nullptr;
    }
    return intsOf(env, std::vector<int>(step, step + 3));
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_tourPass(JNIEnv* env, jobject, jintArray run, jint spot) {
    const std::vector<int> r = intsIn(env, run, 0);
    return intsWhole(env, [&](int* out, int capacity) {
        return geode_tour_pass(r.data(), static_cast<int>(r.size()), spot, out, capacity);
    });
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_tourNextChapter(JNIEnv* env, jobject, jintArray run) {
    const std::vector<int> r = intsIn(env, run, 0);
    return intsWhole(env, [&](int* out, int capacity) {
        return geode_tour_next_chapter(r.data(), static_cast<int>(r.size()), out, capacity);
    });
}

JNIEXPORT jboolean JNICALL Java_dev_geode_engine_bridge_ShellNative_tourHeld(JNIEnv*, jobject, jint cover) {
    return geode_tour_held(static_cast<unsigned>(cover)) != 0 ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jboolean JNICALL Java_dev_geode_engine_bridge_ShellNative_tourShows(JNIEnv* env, jobject, jintArray run,
                                                                          jintArray progress, jint cover) {
    const std::vector<int> r = intsIn(env, run, 0);
    const std::vector<int> p = intsIn(env, progress, 0);
    return geode_tour_shows(r.data(), static_cast<int>(r.size()), p.data(), static_cast<int>(p.size()),
                            static_cast<unsigned>(cover)) != 0
               ? JNI_TRUE
               : JNI_FALSE;
}

JNIEXPORT jboolean JNICALL Java_dev_geode_engine_bridge_ShellNative_tourMayTip(JNIEnv* env, jobject, jint tip,
                                                                           jintArray progress, jint cover, jintArray run) {
    const std::vector<int> r = intsIn(env, run, 0);
    const std::vector<int> p = intsIn(env, progress, 0);
    return geode_tour_may_tip(tip, p.data(), static_cast<int>(p.size()), static_cast<unsigned>(cover), r.data(),
                              static_cast<int>(r.size())) != 0
               ? JNI_TRUE
               : JNI_FALSE;
}

JNIEXPORT jint JNICALL Java_dev_geode_engine_bridge_ShellNative_tourDue(JNIEnv* env, jobject, jintArray progress, jint shown,
                                                                    jint place, jboolean playing) {
    const std::vector<int> p = intsIn(env, progress, 0);
    return geode_tour_due(p.data(), static_cast<int>(p.size()), static_cast<unsigned>(shown), place,
                          playing == JNI_TRUE ? 1 : 0);
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_tourResume(JNIEnv* env, jobject, jint chapter,
                                                                            jintArray progress) {
    const std::vector<int> p = intsIn(env, progress, 0);
    return intsWhole(env, [&](int* out, int capacity) {
        return geode_tour_resume(chapter, p.data(), static_cast<int>(p.size()), out, capacity);
    });
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_tourReplay(JNIEnv* env, jobject, jint chapters) {
    return intsWhole(env, [&](int* out, int capacity) { return geode_tour_replay(static_cast<unsigned>(chapters), out, capacity); });
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_tourEnded(JNIEnv* env, jobject, jintArray progress,
                                                                           jintArray run, jboolean skipped) {
    const std::vector<int> p = intsIn(env, progress, 0);
    const std::vector<int> r = intsIn(env, run, 0);
    return intsWhole(env, [&](int* out, int capacity) {
        return geode_tour_ended(p.data(), static_cast<int>(p.size()), r.data(), static_cast<int>(r.size()),
                                skipped == JNI_TRUE ? 1 : 0, out, capacity);
    });
}

JNIEXPORT jboolean JNICALL Java_dev_geode_engine_bridge_ShellNative_tourOffersPro(JNIEnv* env, jobject, jintArray run,
                                                                              jboolean skipped) {
    const std::vector<int> r = intsIn(env, run, 0);
    return geode_tour_offers_pro(r.data(), static_cast<int>(r.size()), skipped == JNI_TRUE ? 1 : 0) != 0 ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_tourDecode(JNIEnv* env, jobject, jstring done,
                                                                            jstring resume, jstring tips,
                                                                            jboolean legacySeen, jboolean off) {
    const Utf8Chars d(env, done);
    const Utf8Chars r(env, resume);
    const Utf8Chars t(env, tips);
    if (unread(done, d) || unread(resume, r) || unread(tips, t)) return nullptr;
    return intsWhole(env, [&](int* out, int capacity) {
        return geode_tour_decode(d.get(), r.get(), t.get(), legacySeen == JNI_TRUE ? 1 : 0, off == JNI_TRUE ? 1 : 0, out,
                                 capacity);
    });
}

JNIEXPORT jstring JNICALL Java_dev_geode_engine_bridge_ShellNative_tourEncode(JNIEnv* env, jobject, jintArray progress,
                                                                          jint which) {
    const std::vector<int> p = intsIn(env, progress, 0);
    return textOf(env, [&](char* out, int capacity) {
        return geode_tour_encode(p.data(), static_cast<int>(p.size()), which, out, capacity);
    });
}

JNIEXPORT jintArray JNICALL Java_dev_geode_engine_bridge_ShellNative_tourPlaceCard(JNIEnv* env, jobject, jintArray hole,
                                                                               jint cardWidth, jint cardHeight,
                                                                               jintArray safe, jint gap) {
    const std::vector<int> h = intsIn(env, hole, 4);
    const std::vector<int> s = intsIn(env, safe, 4);
    int at[2] = {};
    geode_tour_place_card(hole ? h.data() : nullptr, cardWidth, cardHeight, s.data(), gap, at);
    return intsOf(env, std::vector<int>(at, at + 2));
}

}  // extern "C"
