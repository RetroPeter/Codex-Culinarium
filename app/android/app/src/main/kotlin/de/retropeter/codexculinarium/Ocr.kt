package de.retropeter.codexculinarium

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Matrix
import android.media.ExifInterface
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.googlecode.leptonica.android.Binarize
import com.googlecode.leptonica.android.Convert
import com.googlecode.leptonica.android.ReadFile
import com.googlecode.leptonica.android.Skew
import com.googlecode.tesseract.android.TessBaseAPI
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.abs

/// Liest Text auf einem Foto mit Tesseract, vollständig auf dem Gerät.
class Ocr(private val context: Context, messenger: BinaryMessenger) {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    init {
        MethodChannel(messenger, "culinarium/ocr").setMethodCallHandler { call, result ->
            val path = call.arguments as? String
            if (call.method != "read" || path == null) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            worker.execute {
                try {
                    val page = read(path)
                    main.post { result.success(page) }
                } catch (e: Throwable) {
                    // Auch fehlender Speicher oder eine nicht ladbare Bibliothek darf die App nicht beenden
                    Log.w("Culinarium", "Texterkennung", e)
                    main.post { result.error("ocr_failed", e.message, null) }
                }
            }
        }
    }

    fun close() = worker.shutdown()

    private fun read(path: String): Map<String, Any> {
        val photo = straighten(load(path))
        val lines = mutableListOf<List<Any>>()
        val api = TessBaseAPI()
        try {
            check(api.init(dataDir().path, LANGUAGES, TessBaseAPI.OEM_LSTM_ONLY)) { "Sprachdaten nicht lesbar" }
            api.pageSegMode = TessBaseAPI.PageSegMode.PSM_AUTO
            api.setVariable("user_defined_dpi", "300")
            // Sauvola: gleicht Schatten und ungleichmäßiges Licht aus
            api.setVariable("thresholding_method", "2")
            api.setImage(photo)
            api.utF8Text // stößt die Erkennung an
            val it = api.resultIterator
            if (it != null) {
                val level = TessBaseAPI.PageIteratorLevel.RIL_TEXTLINE
                val w = photo.width.toDouble()
                val h = photo.height.toDouble()
                it.begin()
                do {
                    val text = it.getUTF8Text(level)?.trim().orEmpty()
                    if (text.isEmpty()) continue
                    val b = it.getBoundingRect(level)
                    lines += listOf(text, b.left / w, b.top / h, b.right / w, b.bottom / h, it.confidence(level).toDouble())
                } while (it.next(level))
                it.delete()
            }
        } finally {
            api.recycle()
        }
        val jpeg = ByteArrayOutputStream()
        photo.compress(Bitmap.CompressFormat.JPEG, 80, jpeg)
        val aspect = photo.width.toDouble() / photo.height
        photo.recycle()
        return mapOf("lines" to lines, "image" to jpeg.toByteArray(), "aspect" to aspect)
    }

    /// Foto höchstens so groß wie nötig laden, aufrecht nach den Kameradaten
    private fun load(path: String): Bitmap {
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, size)
        val options = BitmapFactory.Options().apply {
            inSampleSize = 1
            while (maxOf(size.outWidth, size.outHeight) / inSampleSize > 2 * MAX_SIDE) inSampleSize *= 2
        }
        val raw = BitmapFactory.decodeFile(path, options) ?: error("Bild nicht lesbar")
        val degrees = when (ExifInterface(path).getAttributeInt(ExifInterface.TAG_ORIENTATION, 0)) {
            ExifInterface.ORIENTATION_ROTATE_90 -> 90f
            ExifInterface.ORIENTATION_ROTATE_180 -> 180f
            ExifInterface.ORIENTATION_ROTATE_270 -> 270f
            else -> 0f
        }
        val scale = minOf(1f, MAX_SIDE.toFloat() / maxOf(raw.width, raw.height))
        return if (degrees == 0f && scale == 1f) raw else transform(raw, degrees, scale)
    }

    /// Schräg fotografierte Seiten gerade rücken; sonst geraten mehrere Spalten durcheinander.
    private fun straighten(photo: Bitmap): Bitmap {
        val pix = ReadFile.readBitmap(photo) ?: return photo
        val grey = Convert.convertTo8(pix)
        pix.recycle()
        if (grey == null) return photo
        val binary = Binarize.sauvolaBinarizeTiled(grey)
        grey.recycle()
        if (binary == null) return photo
        // Positiv = im Uhrzeigersinn, wie bei Matrix.postRotate
        val angle = Skew.findSkew(binary, 15f, 1f, 4, 2, 0.01f)
        binary.recycle()
        return if (abs(angle) in 0.3f..15f) transform(photo, angle, 1f) else photo
    }

    private fun transform(src: Bitmap, degrees: Float, scale: Float): Bitmap {
        val m = Matrix().apply {
            postScale(scale, scale)
            postRotate(degrees)
        }
        val turned = Bitmap.createBitmap(src, 0, 0, src.width, src.height, m, true)
        if (turned === src) return src
        src.recycle()
        // Durchsichtige Ecken weiß füllen
        val out = Bitmap.createBitmap(turned.width, turned.height, Bitmap.Config.ARGB_8888)
        android.graphics.Canvas(out).apply {
            drawColor(Color.WHITE)
            drawBitmap(turned, 0f, 0f, null)
        }
        turned.recycle()
        return out
    }

    /// Tesseract braucht seine Sprachdaten als Dateien; sie werden einmal aus der App kopiert.
    private fun dataDir(): File {
        val root = File(context.noBackupFilesDir, "ocr-$DATA_VERSION")
        val dir = File(root, "tessdata")
        dir.mkdirs()
        for (language in LANGUAGES.split("+")) {
            val name = "$language.traineddata"
            val target = File(dir, name)
            if (target.exists()) continue
            // Erst fertig kopieren, dann umbenennen: ein Abbruch hinterlässt keine halbe Datei
            val part = File(dir, "$name.part")
            context.assets.open("tessdata/$name").use { from -> part.outputStream().use { from.copyTo(it) } }
            check(part.renameTo(target)) { "Sprachdaten nicht schreibbar" }
        }
        return root
    }

    private companion object {
        const val LANGUAGES = "deu+eng"

        /// Bei neuen Sprachdaten erhöhen
        const val DATA_VERSION = 1
        const val MAX_SIDE = 2600
    }
}
