package de.retropeter.codexculinarium

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import org.json.JSONArray
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import kotlin.concurrent.thread

/// Teilen-Fenster wie auf dem iPhone: zeigt Titel und Foto des Rezepts und legt den Link (oder einen
/// ganzen Rezepttext, z. B. aus einer E-Mail) mit „Speichern“ in die Warteliste. Beim nächsten Öffnen
/// übernimmt die App alle wartenden Links ohne Rückfrage. Die Warteliste hat keine Obergrenze.
/// Das Fenster schließt sich danach, so bleibt keine zweite Culinarium-Kopie im Hintergrund.
class ShareActivity : Activity() {
    private var link: String? = null
    private var closing = false
    private val main = Handler(Looper.getMainLooper())

    private lateinit var image: ImageView
    private lateinit var spinner: ProgressBar
    private lateinit var title: TextView
    private lateinit var host: TextView
    private lateinit var note: TextView
    private lateinit var save: TextView
    private lateinit var content: LinearLayout

    private val german = Locale.getDefault().language == "de"
    private fun t(de: String, en: String) = if (german) de else en

    // Farben der App: Pergament, Marineblau, gedämpftes Grün (wie das iPhone-Fenster)
    private val dark by lazy {
        resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    }
    private fun color(light: Int, dark: Int) = (if (this.dark) dark else light) or 0xFF000000.toInt()
    private val paper by lazy { color(0xF8F4EA, 0x0F1A28) }
    private val ink by lazy { color(0x16324F, 0xF1EBDD) }
    private val muted by lazy { color(0x4E5D70, 0xA9B6C6) }
    private val photo by lazy { color(0xE9DFCB, 0x22354D) }
    private val button by lazy { color(0x16324F, 0xF1EBDD) }
    private val onButton by lazy { color(0xF1EBDD, 0x16324F) }
    private val ok by lazy { color(0x2E7D4F, 0x7CC79A) }

    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics)
    private fun dpi(v: Int) = dp(v.toFloat()).toInt()

    // ---------------------------------------------------------------- Aufbau

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.decorView.setBackgroundColor(paper)
        // Überall bis an den Rand zeichnen (ab Android 15 ohnehin); den Platz für die Leisten
        // gibt der Insets-Listener unten frei. So sieht das Fenster auf allen Versionen gleich aus.
        @Suppress("DEPRECATION")
        run {
            window.statusBarColor = 0
            window.navigationBarColor = 0
            var flags = View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
                View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
            if (!dark) flags = flags or View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
            window.decorView.systemUiVisibility = flags
        }

        val cancel = text(t("Abbrechen", "Cancel"), 17f, ink).apply {
            setPadding(0, dpi(10), dpi(16), dpi(10))
            setOnClickListener { finish() }
        }
        val heading = text("Codex Culinarium", 17f, ink, bold = true)
        val bar = FrameLayout(this).apply {
            addView(cancel, FrameLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT, Gravity.START or Gravity.CENTER_VERTICAL))
            addView(heading, FrameLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT, Gravity.CENTER))
        }

        image = object : ImageView(this) {
            // Seitenverhältnis 16:10 wie auf dem iPhone
            override fun onMeasure(w: Int, h: Int) {
                val width = MeasureSpec.getSize(w)
                setMeasuredDimension(width, width * 10 / 16)
            }
        }.apply {
            scaleType = ImageView.ScaleType.CENTER_CROP
            background = rounded(photo, 14f)
            clipToOutline = true
        }
        spinner = ProgressBar(this).apply { indeterminateTintList = android.content.res.ColorStateList.valueOf(muted) }
        val frame = FrameLayout(this).apply {
            addView(image, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(spinner, FrameLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT, Gravity.CENTER))
        }

        title = text("", 20f, ink, bold = true).apply { maxLines = 3 }
        host = text("", 14f, muted)
        note = text("", 14f, muted).apply { visibility = View.GONE }

        content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(frame, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(title, spaced(16))
            addView(host, spaced(2))
            addView(note, spaced(10))
        }

        save = text(t("Speichern", "Save"), 17f, onButton, bold = true).apply {
            gravity = Gravity.CENTER
            background = rounded(button, 12f)
            setOnClickListener { save() }
        }

        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(bar, LinearLayout.LayoutParams(MATCH_PARENT, dpi(44)))
            addView(content, spaced(14))
            addView(View(context), LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
            addView(save, LinearLayout.LayoutParams(MATCH_PARENT, dpi(50)))
        }
        // Platz für Statusleiste und Navigationsleiste (Android 15 zeichnet bis an den Rand)
        page.setOnApplyWindowInsetsListener { v, insets ->
            @Suppress("DEPRECATION")
            v.setPadding(
                dpi(20) + insets.systemWindowInsetLeft, dpi(8) + insets.systemWindowInsetTop,
                dpi(20) + insets.systemWindowInsetRight, dpi(16) + insets.systemWindowInsetBottom,
            )
            insets
        }
        setContentView(page)

        title.text = t("Wird geladen …", "Loading …")
        enable(false)
        showWaiting()
        load(sharedText(intent))
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    // ---------------------------------------------------------------- Ablauf

    private fun load(shared: String?) {
        if (shared != null && isRecipeText(shared)) {
            // Ganzer Rezepttext: die App ordnet ihn beim nächsten Öffnen zu
            link = shared
            spinner.visibility = View.GONE
            image.visibility = View.GONE
            title.text = shared.lineSequence().firstOrNull { it.isNotBlank() }?.trim()
            host.text = t("Rezepttext", "Recipe text")
            enable(true)
            return
        }
        val found = shared?.let(::firstLink)
        if (found == null) {
            spinner.visibility = View.GONE
            image.visibility = View.GONE
            title.text = t("Kein Link gefunden", "No link found")
            host.text = t(
                "Teile eine Rezeptseite aus dem Browser oder einer anderen App.",
                "Share a recipe page from your browser or another app.",
            )
            save.text = t("Schließen", "Close")
            enable(true)
            return
        }
        link = found
        val site = hostOf(found)
        host.text = site
        enable(true)
        thread(isDaemon = true) {
            val (pageTitle, picture) = preview(found)
            main.post {
                if (isFinishing || isDestroyed) return@post
                spinner.visibility = View.GONE
                title.text = pageTitle ?: site
                if (picture != null) image.setImageBitmap(picture)
            }
        }
    }

    private fun save() {
        // Ohne Link ist der Knopf „Schließen“
        val entry = link ?: return finish()
        if (closing) return
        closing = true
        showSaved(add(this, entry))
    }

    /// Hinweis, wenn schon Rezepte auf die App warten
    private fun showWaiting() {
        val waiting = queue(this).size
        if (waiting == 0) return
        note.text = t("Bereits in der Warteliste: $waiting", "Already waiting: $waiting")
        note.visibility = View.VISIBLE
    }

    private fun showSaved(count: Int) {
        enable(false)
        val check = text("✓", 30f, paper, bold = true).apply {
            gravity = Gravity.CENTER
            background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(ok) }
        }
        val done = text(t("Gespeichert", "Saved"), 20f, ink, bold = true).apply { gravity = Gravity.CENTER }
        val info = text(
            if (count > 1) t(
                "$count Rezepte warten. Culinarium übernimmt sie beim nächsten Öffnen.",
                "$count recipes waiting. Culinarium imports them next time you open it.",
            ) else t(
                "Culinarium übernimmt das Rezept beim nächsten Öffnen.",
                "Culinarium imports the recipe next time you open it.",
            ),
            15f, muted,
        ).apply { gravity = Gravity.CENTER }
        for (i in 0 until content.childCount) content.getChildAt(i).visibility = View.GONE
        content.addView(check, LinearLayout.LayoutParams(dpi(56), dpi(56)).apply { gravity = Gravity.CENTER_HORIZONTAL })
        content.addView(done, spaced(8))
        content.addView(info, spaced(8))
        save.animate().alpha(0f).setDuration(200).start()
        main.postDelayed({ finish() }, 1400)
    }

    private fun enable(on: Boolean) {
        save.isEnabled = on
        save.alpha = if (on) 1f else 0.45f
    }

    // ---------------------------------------------------------------- Bausteine

    private fun text(value: String, size: Float, color: Int, bold: Boolean = false) = TextView(this).apply {
        text = value
        textSize = size
        setTextColor(color)
        if (bold) typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
    }

    private fun rounded(color: Int, radius: Float) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius)
    }

    private fun spaced(top: Int) = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dpi(top) }

    companion object {
        private const val PREFS = "culinarium_share"
        private const val KEY = "queue"

        /// Erster geteilter Text (Link oder Rezepttext)
        fun sharedText(intent: Intent?): String? =
            if (intent?.action == Intent.ACTION_SEND && intent.type?.startsWith("text/") == true) {
                intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.takeIf { it.isNotBlank() }
            } else {
                null
            }

        /// Warteliste in der Reihenfolge des Teilens
        fun queue(context: Context): List<String> {
            val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null) ?: return emptyList()
            return try {
                val array = JSONArray(raw)
                List(array.length()) { array.getString(it) }
            } catch (_: Exception) {
                emptyList()
            }
        }

        /// Hängt [entry] an (nicht doppelt) und liefert die Länge der Warteliste
        @Synchronized
        fun add(context: Context, entry: String): Int {
            val list = queue(context).toMutableList()
            if (entry !in list) list.add(entry)
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString(KEY, JSONArray(list).toString()).commit()
            return list.size
        }

        /// Alles abholen und dabei aus der Warteliste nehmen
        @Synchronized
        fun take(context: Context): List<String> {
            val list = queue(context)
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(KEY).commit()
            return list
        }

        /// Mindestens fünf gefüllte Zeilen: ein Rezept und nicht nur ein Link mit Grußzeile
        fun isRecipeText(text: String) = text.lines().count { it.isNotBlank() } >= 5

        /// Erste Webadresse im Text („Schau dir das an: https://…“)
        fun firstLink(text: String) = Regex("""https?://[^\s<>"]+""").find(text)?.value

        private fun hostOf(link: String) = try {
            URL(link).host.ifEmpty { link }
        } catch (_: Exception) {
            link
        }

        private const val AGENT =
            "Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36"

        /// Titel und Foto aus den Kopfdaten der Seite (og:title, og:image). Fehlschläge sind still:
        /// gespeichert wird trotzdem, den eigentlichen Import macht die App. Wie auf dem iPhone nur über https.
        fun preview(link: String): Pair<String?, Bitmap?> {
            if (!link.startsWith("https://")) return null to null
            return try {
                val page = open(URL(link), null)
                val html = try {
                    decodeText(read(page.inputStream, 1_500_000, cut = true)!!)
                } finally {
                    page.disconnect()
                }
                val title = meta("og:title", html) ?: tag("title", html)
                val picture = meta("og:image", html)?.let { src ->
                    try {
                        val url = URL(page.url, src)
                        if (url.protocol != "https") return@let null
                        val conn = open(url, link)
                        try {
                            read(conn.inputStream, 15_000_000, cut = false)?.let(::decode)
                        } finally {
                            conn.disconnect()
                        }
                    } catch (_: Exception) {
                        null
                    }
                }
                title to picture
            } catch (_: Exception) {
                null to null
            }
        }

        private fun open(url: URL, referer: String?) = (url.openConnection() as HttpURLConnection).apply {
            connectTimeout = 8000
            readTimeout = 8000
            setRequestProperty("User-Agent", AGENT)
            setRequestProperty("Accept-Language", "de,en;q=0.8")
            if (referer != null) setRequestProperty("Referer", referer)
        }

        /// Höchstens [limit] Bytes. Mit [cut] wird abgeschnitten (Seite: der Kopf reicht),
        /// sonst gibt es bei Übergröße nichts (Foto: wie auf dem iPhone nur unter 15 MB)
        private fun read(input: InputStream, limit: Int, cut: Boolean): ByteArray? {
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(16 * 1024)
            input.use {
                while (true) {
                    val n = it.read(buffer)
                    if (n < 0) break
                    out.write(buffer, 0, n)
                    if (out.size() >= limit) {
                        if (!cut) return null
                        break
                    }
                }
            }
            val bytes = out.toByteArray()
            return if (bytes.size > limit) bytes.copyOf(limit) else bytes
        }

        /// UTF-8, sonst Latin-1 (wie auf dem iPhone). Ein am Ende abgeschnittenes Zeichen fällt weg.
        private fun decodeText(bytes: ByteArray): String {
            val whole = bytes.copyOf(bytes.indexOfLast { it >= 0 } + 1)
            return try {
                Charsets.UTF_8.newDecoder().decode(java.nio.ByteBuffer.wrap(whole)).toString()
            } catch (_: java.nio.charset.CharacterCodingException) {
                String(whole, Charsets.ISO_8859_1)
            }
        }

        /// Foto verkleinert laden, damit große Bilder den Speicher nicht sprengen
        private fun decode(bytes: ByteArray): Bitmap? {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            if (bounds.outWidth <= 0) return null
            var sample = 1
            while (bounds.outWidth / (sample * 2) >= 1200) sample *= 2
            return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
        }

        /// Inhalt eines <meta property="…" content="…">, egal in welcher Reihenfolge
        fun meta(name: String, html: String): String? {
            val n = Regex.escape(name)
            for (pattern in listOf(
                """<meta[^>]+(?:property|name)=["']$n["'][^>]*content=["']([^"']+)["']""",
                """<meta[^>]+content=["']([^"']+)["'][^>]*(?:property|name)=["']$n["']""",
            )) {
                capture(pattern, html)?.let { return it }
            }
            return null
        }

        private fun tag(name: String, html: String) = capture("<$name[^>]*>([^<]+)</$name>", html)

        private fun capture(pattern: String, html: String): String? {
            val value = Regex(pattern, RegexOption.IGNORE_CASE).find(html)?.groupValues?.get(1) ?: return null
            return entities(value).trim().ifEmpty { null }
        }

        /// Die häufigsten HTML-Zeichen (Chefkoch & Co. schreiben Umlaute meist direkt)
        private fun entities(s: String): String {
            var out = s
            for ((entity, char) in listOf(
                "&amp;" to "&", "&quot;" to "\"", "&#39;" to "'", "&#039;" to "'",
                "&apos;" to "'", "&lt;" to "<", "&gt;" to ">", "&nbsp;" to " ",
            )) {
                out = out.replace(entity, char)
            }
            return out
        }
    }
}
