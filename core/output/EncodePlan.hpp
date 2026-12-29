#pragma once
#include <cstdint>

namespace geode::output {

// What an export asks the encoder for (core/output): the frame size and rate, what the file will weigh and
// whether that fits (the frame-rate retry is output/EncoderLadder). MediaCodec configuration stays Kotlin and
// calls this.
namespace encode {

// No file is kept under a size: MediaMuxer has written 64-bit offsets since Android 11 (MPEG4Writer: co64, a 64-bit
// mdat), so only the storage ends a video.

// What stays free beside a video: its index, written last, and room for the phone, which clears caches and
// refuses writes when it runs out.
constexpr int64_t kRoomLeftBytes = 200'000'000;

// The least a recording's rate goes to; below it a large frame is mush.
constexpr int kFloorBps = 2'000'000;
// The AAC rate the export transcodes at.
constexpr int kAacBps = 192'000;
// The longest side H.264 level 5.1 encoders take.
constexpr int kMaxAvcDim = 4096;
constexpr int kMinFps = 24;
constexpr int kMaxFps = 60;

// The bytes durationUs of audio at bps takes.
int64_t audioBytes(int64_t durationUs, int bps = kAacBps);

// What durationUs of video at videoBps weighs with its AAC soundtrack; 0 for no length or no rate.
int64_t fileBytes(int videoBps, int64_t durationUs);

// What must be free for a file of fileBytes: a tenth more, because an encoder's rate is a target and busy frames
// go over it, and kRoomLeftBytes.
constexpr int64_t roomBytes(int64_t fileBytes) { return fileBytes + fileBytes / 10 + kRoomLeftBytes; }

struct FrameSize {
    int width = 0;
    int height = 0;
};

// The encoded frame for a quality's short side and an aspect ratio: the long side follows the ratio, both
// shrink together when the long side passes kMaxAvcDim, and each is rounded up to even.
FrameSize frameSize(int shortSide, int wRatio, int hRatio);

// The AV1 level a frame size, rate and bit rate need (AV1 specification, Annex A, Main tier), as
// MediaCodecInfo.CodecProfileLevel numbers it. Past the last one an export can reach, the last one.
int av1Level(int width, int height, int fps, int bitRate);

// A requested rate clamped into what the export offers.
int clampFps(int requestedFps);

}  // namespace encode
}  // namespace geode::output
