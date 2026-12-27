package orby.video

import android.content.ContentValues
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot

/**
 * What the game can call. Everything runs on the thread that draws the game.
 * Only Int, Float, Boolean, String and ByteArray are used: Godot 4.5 hands over Long and Double wrongly.
 */
class OrbyVideo(godot: Godot) : GodotPlugin(godot) {
    private var filmer: Filmer? = null
    private var file: ParcelFileDescriptor? = null
    private var uri: Uri? = null
    private var path = ""
    private var problem = ""

    override fun getPluginName() = "OrbyVideo"

    @UsedByGodot
    fun isReady(): Boolean = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && Filmer.canFilm()

    @UsedByGodot
    fun getProblem(): String = problem

    /** rate: sound samples per second, 0 = no sound. */
    @UsedByGodot
    fun start(name: String, wide: Int, tall: Int, fps: Int, bits: Int, rate: Int): Boolean {
        if (filmer != null) return false
        problem = ""
        path = "Movies/ORBY/$name.mp4"
        try {
            val store = activity!!.contentResolver
            val about = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, "$name.mp4")
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.RELATIVE_PATH, "Movies/ORBY")
                put(MediaStore.Video.Media.IS_PENDING, 1) // nobody sees it until it is finished
            }
            uri = store.insert(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), about)
            file = store.openFileDescriptor(uri!!, "rw")
            filmer = Filmer(file!!.fileDescriptor, wide, tall, fps, bits, rate)
            return true
        } catch (e: Exception) {
            problem = "$e"
            throwAway()
            return false
        }
    }

    /** A picture is ready on the graphics chip. ms: milliseconds since the start. */
    @UsedByGodot
    fun picture(texture: Int, wide: Int, tall: Int, ms: Int) {
        filmer?.picture(texture, wide, tall, ms)
    }

    /** Sound that must not be in the video (voices). Call it before sound(). */
    @UsedByGodot
    fun minus(samples: ByteArray, loud: Float) {
        filmer?.minus(samples, loud)
    }

    @UsedByGodot
    fun sound(samples: ByteArray) {
        filmer?.sound(samples)
    }

    /** False when it stopped by itself, for example because the headset was taken off. */
    @UsedByGodot
    fun isFilming(): Boolean = filmer?.running ?: false

    @UsedByGodot
    fun stop() {
        filmer?.stop()
    }

    @UsedByGodot
    fun isSaving(): Boolean {
        val f = filmer ?: return false
        if (!f.done) return true
        problem = f.problem
        f.free()
        filmer = null
        file?.close()
        file = null
        if (f.pictures > 0 && f.problem == "") {
            val seen = ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }
            activity!!.contentResolver.update(uri!!, seen, null, null)
        } else {
            throwAway()
        }
        return false
    }

    /** Where the finished video is, or "". */
    @UsedByGodot
    fun getPath(): String = path

    /** Puts a photo into Pictures/ORBY, where every app can find it. Godot itself is not allowed to write there. */
    @UsedByGodot
    fun savePhoto(name: String, jpg: ByteArray): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return ""
        val store = activity?.contentResolver ?: return ""
        var place: Uri? = null
        try {
            place = store.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, "$name.jpg")
                put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/ORBY")
            })
            store.openOutputStream(place!!)!!.use { it.write(jpg) }
            return "Pictures/ORBY/$name.jpg"
        } catch (e: Exception) {
            problem = "$e"
            place?.let { store.delete(it, null, null) }
            return ""
        }
    }

    private fun throwAway() {
        path = ""
        file?.close()
        file = null
        uri?.let { activity?.contentResolver?.delete(it, null, null) }
        uri = null
    }

    /** The headset was taken off or the menu was opened: finish the file, or it would be broken. */
    override fun onMainPause() {
        filmer?.stop()
        super.onMainPause()
    }
}
