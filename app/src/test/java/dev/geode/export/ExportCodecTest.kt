package dev.geode.export

import android.media.MediaCodecInfo
import android.media.MediaCodecInfo.CodecProfileLevel
import android.media.MediaFormat
import android.os.Build
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.shadows.MediaCodecInfoBuilder
import org.robolectric.shadows.ShadowMediaCodecList
import org.robolectric.util.ReflectionHelpers

/** Which codecs a render tries on which phone: AV1 only from a chip that takes the size and rate, on Android 14 and up. */
@RunWith(RobolectricTestRunner::class)
class ExportCodecTest {
    private val hd = ExportAspect(1920, 1080, 12_000_000)
    private val uhd = ExportAspect(3840, 2160, 40_000_000)
    private val sdk = Build.VERSION.SDK_INT

    @After
    fun restoreSdk() = ReflectionHelpers.setStaticField(Build.VERSION::class.java, "SDK_INT", sdk)

    private fun encoder(
        codec: ExportCodec,
        profile: Int,
        level: Int,
        hardware: Boolean = true,
    ) {
        val capabilities =
            MediaCodecInfoBuilder.CodecCapabilitiesBuilder
                .newBuilder()
                .setMediaFormat(MediaFormat().apply { setString(MediaFormat.KEY_MIME, codec.mimeType) })
                .setIsEncoder(true)
                .setColorFormats(intArrayOf(MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface))
                .setProfileLevels(
                    arrayOf(
                        CodecProfileLevel().apply {
                            this.profile = profile
                            this.level = level
                        },
                    ),
                ).build()
        ShadowMediaCodecList.addCodec(
            MediaCodecInfoBuilder
                .newBuilder()
                .setName("${codec.name}.$hardware")
                .setIsEncoder(true)
                .setIsHardwareAccelerated(hardware)
                .setIsSoftwareOnly(!hardware)
                .setCapabilities(capabilities)
                .build(),
        )
    }

    private fun hevc() = encoder(ExportCodec.HEVC, CodecProfileLevel.HEVCProfileMain, CodecProfileLevel.HEVCMainTierLevel51)

    /** A chip's AV1 up to 1080p60, as level 4.1 is. */
    private fun av1(hardware: Boolean = true) =
        encoder(ExportCodec.AV1, CodecProfileLevel.AV1ProfileMain8, CodecProfileLevel.AV1Level41, hardware)

    @Test
    fun `AV1 falls back to HEVC then H264`() {
        hevc()
        av1()
        assertEquals(listOf(ExportCodec.AV1, ExportCodec.HEVC, ExportCodec.H264), ExportCodec.AV1.candidates(hd, 60))
        assertEquals(listOf(ExportCodec.HEVC, ExportCodec.H264), ExportCodec.HEVC.candidates(hd, 60))
        assertEquals(listOf(ExportCodec.H264), ExportCodec.H264.candidates(hd, 60))
        assertEquals(ExportCodec.entries, ExportCodec.offered(ExportCodec.H264))
    }

    @Test
    fun `a size the AV1 chip cannot take goes straight to HEVC`() {
        hevc()
        av1()
        assertEquals(listOf(ExportCodec.HEVC, ExportCodec.H264), ExportCodec.AV1.candidates(uhd, 30))
    }

    @Test
    fun `Android's own AV1 on the CPU is not offered`() {
        av1(hardware = false)
        assertEquals(listOf(ExportCodec.H264), ExportCodec.AV1.candidates(hd, 30))
        assertEquals(listOf(ExportCodec.H264, ExportCodec.HEVC), ExportCodec.offered(ExportCodec.H264))
    }

    @Test
    fun `Android 13 cannot put AV1 in an MP4`() {
        av1()
        ReflectionHelpers.setStaticField(Build.VERSION::class.java, "SDK_INT", Build.VERSION_CODES.TIRAMISU)
        assertEquals(listOf(ExportCodec.H264), ExportCodec.AV1.candidates(hd, 30))
        assertEquals(listOf(ExportCodec.H264, ExportCodec.HEVC), ExportCodec.offered(ExportCodec.HEVC))
    }

    @Test
    fun `an AV1 choice brought from another phone stays in view`() {
        assertEquals(ExportCodec.entries, ExportCodec.offered(ExportCodec.AV1))
        assertEquals(listOf(ExportCodec.H264), ExportCodec.AV1.candidates(hd, 30))
    }
}
