// JNI for the songs the Auto Director plans from (core/api/geode_song_map_api.h): marshalling only.
#include <jni.h>

#include "api/geode_song_map_api.h"
#include "jni_util.hpp"

namespace {

geode_song_map_job* jobOf(jlong handle) { return reinterpret_cast<geode_song_map_job*>(handle); }

}  // namespace

extern "C" {

JNIEXPORT void JNICALL Java_dev_geode_engine_bridge_SongMapNative_songMapDirectory(JNIEnv* env, jobject, jstring path) {
    const geode::jni::Utf8Chars chars(env, path);
    geode_song_map_directory(chars.get());
}

JNIEXPORT jlong JNICALL Java_dev_geode_engine_bridge_SongMapNative_songMapJobCreate(JNIEnv*, jobject, jint fd, jlong offset,
                                                                                   jlong length, jlong durationMs) {
    return reinterpret_cast<jlong>(geode_song_map_job_create(fd, offset, length, durationMs));
}

JNIEXPORT void JNICALL Java_dev_geode_engine_bridge_SongMapNative_songMapJobDestroy(JNIEnv*, jobject, jlong job) {
    geode_song_map_job_destroy(jobOf(job));
}

JNIEXPORT jboolean JNICALL Java_dev_geode_engine_bridge_SongMapNative_songMapJobRun(JNIEnv*, jobject, jlong job, jint sliceMs) {
    return geode_song_map_job_run(jobOf(job), sliceMs) != 0 ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jfloat JNICALL Java_dev_geode_engine_bridge_SongMapNative_songMapJobProgress(JNIEnv*, jobject, jlong job) {
    return geode_song_map_job_progress(jobOf(job));
}

JNIEXPORT jint JNICALL Java_dev_geode_engine_bridge_SongMapNative_songMapJobPlay(JNIEnv*, jobject, jlong job) {
    return geode_song_map_job_play(jobOf(job));
}

JNIEXPORT void JNICALL Java_dev_geode_engine_bridge_SongMapNative_songMapTrack(JNIEnv* env, jobject, jstring uri) {
    const geode::jni::Utf8Chars chars(env, uri);
    geode_song_map_track(chars.get());
}

JNIEXPORT jstring JNICALL Java_dev_geode_engine_bridge_SongMapNative_takeFind(JNIEnv* env, jobject, jint fd, jlong offset,
                                                                             jlong length) {
    return geode::jni::utf8String(env, geode_take_find(fd, offset, length));
}

JNIEXPORT jstring JNICALL Java_dev_geode_engine_bridge_SongMapNative_songMapShape(JNIEnv* env, jobject) {
    return geode::jni::utf8String(env, geode_song_map_shape());
}

JNIEXPORT jstring JNICALL Java_dev_geode_engine_bridge_SongMapNative_songMapKeptShape(JNIEnv* env, jobject, jint fd,
                                                                                     jlong offset, jlong length) {
    return geode::jni::utf8String(env, geode_song_map_kept_shape(fd, offset, length));
}

JNIEXPORT void JNICALL Java_dev_geode_engine_bridge_SongMapNative_songMapClear(JNIEnv*, jobject) { geode_song_map_clear(); }

JNIEXPORT void JNICALL Java_dev_geode_engine_bridge_SongMapNative_songMapTell(JNIEnv*, jobject, jlong positionMs,
                                                                             jboolean playing, jfloat speed) {
    geode_song_map_tell(positionMs, playing != JNI_FALSE ? 1 : 0, speed);
}

}
