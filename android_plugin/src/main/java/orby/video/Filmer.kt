package orby.video

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaFormat
import android.media.MediaMuxer
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES30
import android.os.Handler
import android.os.HandlerThread
import java.io.FileDescriptor
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicInteger

/**
 * Makes one MP4 file: H.264 pictures and AAC sound. It knows nothing about Godot.
 *
 * The game's thread only copies the picture into a texture of our own (that is quick) and goes on.
 * A second thread with its own graphics context draws that copy into the video encoder.
 */
class Filmer(out: FileDescriptor, private val wide: Int, private val tall: Int, fps: Int, bits: Int, private val rate: Int) {
    private class Copy { var tex = 0; var frame = 0; var ready = 0L; var read = 0L; @Volatile var busy = false }
    private class Piece(val video: Boolean, val data: ByteBuffer, val info: MediaCodec.BufferInfo)

    @Volatile var running = true; private set
    @Volatile var done = false; private set
    @Volatile var problem = ""; private set
    @Volatile var pictures = 0; private set

    private val thread = HandlerThread("orby-video").apply { start() }
    private val work = Handler(thread.looper)
    private val muxer = MediaMuxer(out, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
    private val video = MediaCodec.createEncoderByType(VIDEO)
    private val audio: MediaCodec? = if (rate > 0) MediaCodec.createEncoderByType(SOUND) else null
    private val surface: android.view.Surface
    private var videoTrack = -1
    private var audioTrack = -1
    private var muxing = false
    private val early = ArrayList<Piece>() // pieces that came before the file could be started
    private val info = MediaCodec.BufferInfo()
    private var samples = 0L
    private var lastMs = -1

    // the game's thread
    private val copies = Array(3) { Copy() }
    private var from = 0
    private val less = ArrayList<Pair<ByteArray, Float>>()
    private val waiting = AtomicInteger() // sound that is not in the file yet

    // our thread
    private var display: EGLDisplay = EGL14.EGL_NO_DISPLAY
    private var context: EGLContext = EGL14.EGL_NO_CONTEXT
    private var window: EGLSurface = EGL14.EGL_NO_SURFACE
    private var program = 0

    init {
        val v = MediaFormat.createVideoFormat(VIDEO, wide, tall)
        v.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
        v.setInteger(MediaFormat.KEY_BIT_RATE, bits)
        v.setInteger(MediaFormat.KEY_FRAME_RATE, fps)
        v.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        video.configure(v, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        surface = video.createInputSurface()
        video.start()
        audio?.let {
            val a = MediaFormat.createAudioFormat(SOUND, rate, 2)
            a.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            a.setInteger(MediaFormat.KEY_BIT_RATE, 160000)
            a.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 65536)
            it.configure(a, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            it.start()
        }
    }

    // ------------------------------------------------------------ called by the game

    /** Call this on the thread that draws, right after the picture was drawn. */
    fun picture(texture: Int, w: Int, h: Int, ms: Int) {
        if (!running || ms <= lastMs) return
        if (from == 0) begin()
        val c = copies.firstOrNull { !it.busy } ?: return // the encoder is behind: leave this picture out
        val read = IntArray(1); val draw = IntArray(1)
        GLES30.glGetIntegerv(GLES30.GL_READ_FRAMEBUFFER_BINDING, read, 0)
        GLES30.glGetIntegerv(GLES30.GL_DRAW_FRAMEBUFFER_BINDING, draw, 0)
        while (GLES30.glGetError() != GLES30.GL_NO_ERROR) { } // old errors are not ours
        val cut = GLES30.glIsEnabled(GLES30.GL_SCISSOR_TEST)
        GLES30.glDisable(GLES30.GL_SCISSOR_TEST)
        if (c.read != 0L) { // our thread may still be reading the old picture in there
            GLES30.glWaitSync(c.read, 0, GLES30.GL_TIMEOUT_IGNORED)
            GLES30.glDeleteSync(c.read)
            c.read = 0L
        }
        GLES30.glBindFramebuffer(GLES30.GL_READ_FRAMEBUFFER, from)
        GLES30.glFramebufferTexture2D(GLES30.GL_READ_FRAMEBUFFER, GLES30.GL_COLOR_ATTACHMENT0, GLES30.GL_TEXTURE_2D, texture, 0)
        GLES30.glBindFramebuffer(GLES30.GL_DRAW_FRAMEBUFFER, c.frame)
        GLES30.glBlitFramebuffer(0, 0, w, h, 0, 0, wide, tall, GLES30.GL_COLOR_BUFFER_BIT, GLES30.GL_LINEAR)
        GLES30.glBindFramebuffer(GLES30.GL_READ_FRAMEBUFFER, read[0])
        GLES30.glBindFramebuffer(GLES30.GL_DRAW_FRAMEBUFFER, draw[0])
        if (cut) GLES30.glEnable(GLES30.GL_SCISSOR_TEST)
        val wrong = GLES30.glGetError()
        if (wrong != GLES30.GL_NO_ERROR) return fail("copying the picture: $wrong")
        c.ready = GLES30.glFenceSync(GLES30.GL_SYNC_GPU_COMMANDS_COMPLETE, 0)
        GLES30.glFlush()
        c.busy = true
        lastMs = ms
        work.post { safely { film(c, ms) } }
    }

    fun minus(samples: ByteArray, loud: Float) {
        less.add(Pair(samples, loud))
    }

    /** Stereo, 32-bit float. */
    fun sound(samples: ByteArray) {
        val take = less.toList()
        less.clear()
        if (!running || audio == null) return
        val n = samples.size / 8
        if (waiting.get() > rate * 3) { // the encoder is far behind: leave this bit out, but keep the time right
            work.post { this.samples += n }
            return
        }
        waiting.addAndGet(n)
        work.post {
            safely { hear(samples, take) }
            waiting.addAndGet(-n)
        }
    }

    /** Can be called from any thread. The file is ready when `done` is true. */
    fun stop() {
        if (!running) return
        running = false
        work.post {
            safely { finish() }
            clean()
            done = true
            thread.quitSafely()
        }
    }

    // ------------------------------------------------------------ the game's thread

    private fun begin() {
        val here = EGL14.eglGetCurrentContext()
        val screen = EGL14.eglGetCurrentDisplay()
        val one = IntArray(1)
        val was = IntArray(1); val read = IntArray(1); val draw = IntArray(1)
        GLES30.glGetIntegerv(GLES30.GL_TEXTURE_BINDING_2D, was, 0)
        GLES30.glGetIntegerv(GLES30.GL_READ_FRAMEBUFFER_BINDING, read, 0)
        GLES30.glGetIntegerv(GLES30.GL_DRAW_FRAMEBUFFER_BINDING, draw, 0)
        GLES30.glGenFramebuffers(1, one, 0)
        from = one[0]
        for (c in copies) {
            GLES30.glGenTextures(1, one, 0)
            c.tex = one[0]
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, c.tex)
            GLES30.glTexStorage2D(GLES30.GL_TEXTURE_2D, 1, GLES30.GL_RGBA8, wide, tall)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR)
            GLES30.glGenFramebuffers(1, one, 0)
            c.frame = one[0]
            GLES30.glBindFramebuffer(GLES30.GL_DRAW_FRAMEBUFFER, c.frame)
            GLES30.glFramebufferTexture2D(GLES30.GL_DRAW_FRAMEBUFFER, GLES30.GL_COLOR_ATTACHMENT0, GLES30.GL_TEXTURE_2D, c.tex, 0)
        }
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, was[0])
        GLES30.glBindFramebuffer(GLES30.GL_READ_FRAMEBUFFER, read[0])
        GLES30.glBindFramebuffer(GLES30.GL_DRAW_FRAMEBUFFER, draw[0])
        GLES30.glFlush()
        work.post { safely { openGraphics(screen, here) } }
    }

    /** The game's textures go away with this. Call it on the thread that draws, after `done`. */
    fun free() {
        if (from == 0) return
        for (c in copies) {
            GLES30.glDeleteFramebuffers(1, intArrayOf(c.frame), 0)
            GLES30.glDeleteTextures(1, intArrayOf(c.tex), 0)
            if (c.read != 0L) GLES30.glDeleteSync(c.read)
        }
        GLES30.glDeleteFramebuffers(1, intArrayOf(from), 0)
        from = 0
    }

    // ------------------------------------------------------------ our thread

    private fun safely(what: () -> Unit) {
        if (problem != "") return
        try { what() } catch (e: Exception) { fail("$e") }
    }

    private fun fail(why: String) {
        problem = why
        stop()
    }

    private fun openGraphics(screen: EGLDisplay, share: EGLContext) {
        display = screen
        val wish = intArrayOf(EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_ALPHA_SIZE, 8,
            EGL14.EGL_RENDERABLE_TYPE, EGLExt.EGL_OPENGL_ES3_BIT_KHR, EGL14.EGL_SURFACE_TYPE, EGL14.EGL_WINDOW_BIT,
            EGLExt.EGL_RECORDABLE_ANDROID, 1, EGL14.EGL_NONE)
        val found = arrayOfNulls<EGLConfig>(1)
        val n = IntArray(1)
        check(EGL14.eglChooseConfig(display, wish, 0, found, 0, 1, n, 0) && n[0] > 0) { "no graphics setting for video" }
        context = EGL14.eglCreateContext(display, found[0], share, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE), 0)
        check(context != EGL14.EGL_NO_CONTEXT) { "no second graphics context: ${EGL14.eglGetError()}" }
        window = EGL14.eglCreateWindowSurface(display, found[0], surface, intArrayOf(EGL14.EGL_NONE), 0)
        check(EGL14.eglMakeCurrent(display, window, window, context)) { "the encoder cannot be drawn to: ${EGL14.eglGetError()}" }
        program = GLES30.glCreateProgram()
        for ((kind, text) in listOf(GLES30.GL_VERTEX_SHADER to CORNERS, GLES30.GL_FRAGMENT_SHADER to COLOURS)) {
            val s = GLES30.glCreateShader(kind)
            GLES30.glShaderSource(s, text)
            GLES30.glCompileShader(s)
            GLES30.glAttachShader(program, s)
        }
        GLES30.glLinkProgram(program)
        val ok = IntArray(1)
        GLES30.glGetProgramiv(program, GLES30.GL_LINK_STATUS, ok, 0)
        check(ok[0] == 1) { "shader: " + GLES30.glGetProgramInfoLog(program) }
    }

    private fun film(c: Copy, ms: Int) {
        GLES30.glWaitSync(c.ready, 0, GLES30.GL_TIMEOUT_IGNORED)
        GLES30.glDeleteSync(c.ready)
        GLES30.glViewport(0, 0, wide, tall)
        GLES30.glUseProgram(program)
        GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, c.tex)
        GLES30.glDrawArrays(GLES30.GL_TRIANGLES, 0, 3)
        c.read = GLES30.glFenceSync(GLES30.GL_SYNC_GPU_COMMANDS_COMPLETE, 0)
        EGLExt.eglPresentationTimeANDROID(display, window, ms * 1000000L)
        check(EGL14.eglSwapBuffers(display, window)) { "the encoder took no picture: ${EGL14.eglGetError()}" }
        c.busy = false
        pictures++
        drain(video, true, false)
    }

    private fun numbers(b: ByteArray): FloatArray {
        val f = FloatArray(b.size / 4)
        ByteBuffer.wrap(b).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer().get(f)
        return f
    }

    private fun hear(bytes: ByteArray, take: List<Pair<ByteArray, Float>>) {
        val mix = numbers(bytes)
        for ((voice, loud) in take) {
            val v = numbers(voice)
            for (i in 0 until minOf(mix.size, v.size)) mix[i] -= v[i] * loud
        }
        val out = ShortArray(mix.size) { (mix[it].coerceIn(-1f, 1f) * 32767f).toInt().toShort() }
        var i = 0
        var tries = 0
        while (i < out.size) {
            val slot = audio!!.dequeueInputBuffer(20000)
            if (slot < 0) {
                check(++tries < 100) { "the sound encoder is stuck" }
                drain(audio, false, false)
                continue
            }
            val b = audio.getInputBuffer(slot)!!.order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
            val n = minOf(out.size - i, b.remaining() / 2 * 2)
            b.put(out, i, n)
            audio.queueInputBuffer(slot, 0, n * 2, samples * 1000000L / rate, 0)
            i += n
            samples += n / 2
            drain(audio, false, false)
        }
    }

    /** Take the finished pieces out of an encoder and put them into the file. */
    private fun drain(codec: MediaCodec, isVideo: Boolean, toTheEnd: Boolean) {
        val until = System.nanoTime() + 3000000000L
        while (true) {
            val i = codec.dequeueOutputBuffer(info, if (toTheEnd) 10000 else 0)
            if (i == MediaCodec.INFO_TRY_AGAIN_LATER) {
                if (!toTheEnd || System.nanoTime() > until) return
            } else if (i == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                if (isVideo) videoTrack = muxer.addTrack(codec.outputFormat) else audioTrack = muxer.addTrack(codec.outputFormat)
                if (videoTrack >= 0 && (audio == null || audioTrack >= 0)) startFile()
            } else if (i >= 0) {
                val b = codec.getOutputBuffer(i)!!
                if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                    b.position(info.offset).limit(info.offset + info.size)
                    if (muxing) {
                        muxer.writeSampleData(if (isVideo) videoTrack else audioTrack, b, info)
                    } else {
                        val copy = ByteBuffer.allocateDirect(info.size).put(b)
                        copy.flip()
                        early.add(Piece(isVideo, copy, MediaCodec.BufferInfo().also { it.set(0, info.size, info.presentationTimeUs, info.flags) }))
                    }
                }
                codec.releaseOutputBuffer(i, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
            }
        }
    }

    private fun startFile() {
        muxer.start()
        muxing = true
        for (p in early) if (p.video || audioTrack >= 0) muxer.writeSampleData(if (p.video) videoTrack else audioTrack, p.data, p.info)
        early.clear()
    }

    private fun finish() {
        if (pictures == 0) return
        video.signalEndOfInputStream()
        audio?.let {
            val slot = it.dequeueInputBuffer(500000)
            if (slot >= 0) it.queueInputBuffer(slot, 0, 0, samples * 1000000L / rate, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            drain(it, false, slot >= 0)
        }
        drain(video, true, true)
        if (!muxing && videoTrack >= 0) startFile() // there never was any sound
        if (muxing) muxer.stop()
    }

    private fun clean() {
        for (step in listOf<() -> Unit>({ video.stop() }, { video.release() }, { audio?.stop() }, { audio?.release() }, { muxer.release() },
            { EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT) },
            { EGL14.eglDestroySurface(display, window) }, { EGL14.eglDestroyContext(display, context) }, { surface.release() })) {
            try { step() } catch (e: Exception) { }
        }
    }

    companion object {
        private const val VIDEO = MediaFormat.MIMETYPE_VIDEO_AVC
        private const val SOUND = MediaFormat.MIMETYPE_AUDIO_AAC

        fun canFilm(): Boolean = MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos.any { c -> c.isEncoder && c.supportedTypes.any { it.equals(VIDEO, true) } }

        // one big triangle. Godot draws its pictures upside down, so they are turned here
        private const val CORNERS = """#version 300 es
out vec2 uv;
void main() {
	vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
	uv = vec2(p.x, 1.0 - p.y);
	gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}"""
        private const val COLOURS = """#version 300 es
precision mediump float;
uniform sampler2D view;
in vec2 uv;
out vec4 col;
void main() { col = vec4(texture(view, uv).rgb, 1.0); }"""
    }
}
