package orby.video

import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLExt
import android.opengl.GLES30
import android.os.ParcelFileDescriptor
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.sin

/**
 * Tries the video maker without Godot (not in the released AAR). See test_on_android.sh.
 * It draws like Godot does: upside down, into an RGB10_A2 texture. Top: red, bottom: blue, a white bar moves right.
 */
object TestFilm {
    @JvmStatic
    fun main(args: Array<String>) {
        val out = File(args[0])
        val w = args[1].toInt(); val h = args[2].toInt(); val fps = 15; val count = 45; val rate = 44100
        println("can film: ${Filmer.canFilm()}")
        val d = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        EGL14.eglInitialize(d, IntArray(1), 0, IntArray(1), 0)
        val c = arrayOfNulls<EGLConfig>(1)
        EGL14.eglChooseConfig(d, intArrayOf(EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_RENDERABLE_TYPE,
            EGLExt.EGL_OPENGL_ES3_BIT_KHR, EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT, EGL14.EGL_NONE), 0, c, 0, 1, IntArray(1), 0)
        val ctx = EGL14.eglCreateContext(d, c[0], EGL14.EGL_NO_CONTEXT, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 3, EGL14.EGL_NONE), 0)
        val s = EGL14.eglCreatePbufferSurface(d, c[0], intArrayOf(EGL14.EGL_WIDTH, 16, EGL14.EGL_HEIGHT, 16, EGL14.EGL_NONE), 0)
        println("graphics: ${EGL14.eglMakeCurrent(d, s, s, ctx)} ${GLES30.glGetString(GLES30.GL_RENDERER)}")
        val t = IntArray(1); val f = IntArray(1)
        GLES30.glGenTextures(1, t, 0)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, t[0])
        GLES30.glTexImage2D(GLES30.GL_TEXTURE_2D, 0, GLES30.GL_RGB10_A2, w, h, 0, GLES30.GL_RGBA, GLES30.GL_UNSIGNED_INT_2_10_10_10_REV, null)
        GLES30.glGenFramebuffers(1, f, 0)
        GLES30.glBindFramebuffer(GLES30.GL_FRAMEBUFFER, f[0])
        GLES30.glFramebufferTexture2D(GLES30.GL_FRAMEBUFFER, GLES30.GL_COLOR_ATTACHMENT0, GLES30.GL_TEXTURE_2D, t[0], 0)
        println("frame ok: ${GLES30.glCheckFramebufferStatus(GLES30.GL_FRAMEBUFFER) == GLES30.GL_FRAMEBUFFER_COMPLETE}")
        val fd = ParcelFileDescriptor.open(out, ParcelFileDescriptor.MODE_READ_WRITE or ParcelFileDescriptor.MODE_CREATE or ParcelFileDescriptor.MODE_TRUNCATE)
        val film = Filmer(fd.fileDescriptor, w, h, fps, 1500000, rate)
        GLES30.glEnable(GLES30.GL_SCISSOR_TEST)
        var at = 0
        for (i in 0 until count) {
            fun box(x: Int, y: Int, bw: Int, bh: Int, r: Float, g: Float, b: Float) {
                GLES30.glScissor(x, y, bw, bh); GLES30.glClearColor(r, g, b, 1f); GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT)
            }
            box(0, 0, w, h / 2, 1f, 0f, 0f) // row 0 is the top of the picture in Godot
            box(0, h / 2, w, h - h / 2, 0f, 0f, 1f)
            box(w * i / count, 0, w / 20, h, 1f, 1f, 1f)
            film.picture(t[0], w, h, i * 1000 / fps + 1)
            check(GLES30.glIsEnabled(GLES30.GL_SCISSOR_TEST)) { "the state of the game was changed" }
            val now = IntArray(1); GLES30.glGetIntegerv(GLES30.GL_DRAW_FRAMEBUFFER_BINDING, now, 0)
            check(now[0] == f[0]) { "the state of the game was changed" }
            val n = rate / fps
            val mix = ByteBuffer.allocate(n * 8).order(ByteOrder.LITTLE_ENDIAN); val voice = ByteBuffer.allocate(n * 8).order(ByteOrder.LITTLE_ENDIAN)
            for (k in 0 until n) {
                val music = 0.3 * sin(2 * PI * 500.0 * at / rate); val talk = 0.5 * sin(2 * PI * 1200.0 * at / rate)
                for (ear in 0..1) { mix.putFloat((music + talk * 0.5).toFloat()); voice.putFloat(talk.toFloat()) }
                at++
            }
            film.minus(voice.array(), 0.5f)
            film.sound(mix.array())
            Thread.sleep(args[3].toLong())
        }
        film.stop()
        val from = System.currentTimeMillis()
        while (!film.done && System.currentTimeMillis() - from < 60000) Thread.sleep(20)
        film.free()
        fd.close()
        println("done: ${film.done}, pictures: ${film.pictures} of $count, problem: '${film.problem}', bytes: ${out.length()}, saving took ${System.currentTimeMillis() - from} ms")
        System.exit(if (film.done && film.problem == "") 0 else 1)
    }
}
