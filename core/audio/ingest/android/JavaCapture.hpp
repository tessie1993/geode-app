#pragma once

#include <jni.h>

#include <memory>

#include "audio/ingest/CapturePump.hpp"

// The captures Android has only as Java objects, built, read and released here through JNI: the shell hands
// down at most the consent token, nothing in Kotlin builds the object or reads a sample. CapturePump's thread
// reads them attached to the VM. Android only, never in a host test.
namespace geode::audio::ingest {

// What a reader writes: Android's AudioFormat.ENCODING_PCM_* (as GEODE_PCM_*), and the bytes one read takes.
struct JavaCaptureFormat {
    int rateHz = 0;
    int channels = 0;
    int encoding = 0;
    int readBytes = 0;
};

// Another app's audio: an AudioRecord over `projection` (a MediaProjection the user consented to) in the first
// format of capturePlan the platform takes, started here; end stops and releases it. Null when none would
// record. Caller's thread (attached).
std::unique_ptr<CaptureReader> playbackCaptureReader(JNIEnv* env, jobject projection, JavaCaptureFormat* format);

// There is no reader for the output mix (a Visualizer on audio session 0): it hears every app, the ones that
// opted out of playback capture included, so a capture the platform hands silence for stays silent.

}  // namespace geode::audio::ingest
