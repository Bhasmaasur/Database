package app.database.vault.pdf

import android.content.res.AssetManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextPaint
import android.text.style.BackgroundColorSpan
import android.text.style.ForegroundColorSpan
import android.text.style.MetricAffectingSpan
import android.text.style.ReplacementSpan
import android.text.style.StrikethroughSpan
import android.text.style.UnderlineSpan
import java.io.File
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Writes text, lists, tables and pictures to a PDF.
 *
 * The phone sets the text, so there are letters for every language. The phone's browser could do all
 * of this too, but on some phones it never answers when nobody sees it.
 *
 * All sizes that come in are points, 1/72 inch.
 */
class TextPdf(private val assets: AssetManager) {
    private companion object {
        /** Android measures text in whole numbers, so everything is ten times larger until it is drawn. */
        const val U = 10f
        const val INK = 0xFF1D1D1F.toInt()
        const val LINE = 0xFFD2D2D7.toInt()
        const val FONTS = "flutter_assets/packages/dbui_components/fonts"
    }

    /** Where a link is: on which page, where on it, and where it leads. */
    private class LinkSpan(val url: String)

    private inner class Paper(val width: Float, val height: Float, val margin: Float) {
        val document = PdfDocument()
        private var page: PdfDocument.Page? = null
        var count = 0
        var y = 0f
        val left = margin * U
        val right = (width - margin) * U
        val top = margin * U
        val bottom = (height - margin) * U
        val links = ArrayList<Map<String, Any>>()
        val pictures = ArrayList<Map<String, Any>>()

        val room get() = bottom - y
        val isFresh get() = y <= top + .01f

        init {
            next()
        }

        val canvas: Canvas get() = page!!.canvas

        fun next() {
            finish()
            val info = PdfDocument.PageInfo.Builder(width.roundToInt(), height.roundToInt(), ++count).create()
            page = document.startPage(info)
            canvas.scale(1 / U, 1 / U)
            y = top
        }

        fun finish() {
            page?.let(document::finishPage)
            page = null
        }

        /** [place] as fractions of the page. */
        fun place(place: RectF) = listOf(
            place.left / U / width, place.top / U / height, place.right / U / width, place.bottom / U / height,
        )
    }

    private val faces = HashMap<String, Typeface>()
    private val icons = HashMap<String, Bitmap?>()
    private var iconFiles: Map<*, *> = emptyMap<String, String>()

    fun write(a: Map<*, *>): Int {
        iconFiles = a["icons"] as? Map<*, *> ?: iconFiles
        val size = a.numbers("paper")
        val paper = Paper(size[0], size[1], a.number("margin", 48f))
        val out = File(a["out"] as String)
        val draft = File("${out.path}.draft")
        try {
            val font = a["font"] as? String ?: "sans"
            for (item in a["items"] as List<*>) {
                item as Map<*, *>
                when (item["kind"]) {
                    "text" -> text(paper, item, font)
                    "image" -> image(paper, item)
                    "rule" -> rule(paper)
                    "table" -> table(paper, item, font)
                    "space" -> paper.y += min(item.number("size") * U, max(0f, paper.room))
                }
            }
            paper.finish()
            draft.parentFile?.mkdirs()
            draft.outputStream().use(paper.document::writeTo)
        } finally {
            paper.finish()
            paper.document.close()
            icons.values.forEach { it?.recycle() }
            icons.clear()
        }
        try {
            PdfTools.call(
                "finish",
                mapOf(
                    "path" to draft.path, "out" to out.path, "title" to a["title"],
                    "pictures" to paper.pictures, "links" to paper.links,
                ),
            )
        } finally {
            draft.delete()
        }
        return paper.count
    }

    // Letters

    private fun face(font: String, weight: Int, isItalic: Boolean): Face {
        val name = when {
            weight >= 700 -> "Bold"
            weight >= 600 -> "SemiBold"
            else -> "Regular"
        }
        val (file, isSlanted) = when (font) {
            "sans" -> "Inter-$name" to isItalic
            else -> {
                val family = if (font == "mono") "PageMono" else "PageSerif"
                when {
                    !isItalic -> "$family-$name"
                    weight >= 600 -> "$family-BoldItalic"
                    else -> "$family-Italic"
                } to false
            }
        }
        val typeface = faces.getOrPut(file) { Typeface.createFromAsset(assets, "$FONTS/$file.ttf") }
        return Face(typeface, isSlanted)
    }

    private class Face(private val typeface: Typeface, private val isSlanted: Boolean, private val scale: Float = 1f) :
        MetricAffectingSpan() {
        fun scaled(by: Float) = Face(typeface, isSlanted, by)

        override fun updateMeasureState(paint: TextPaint) = apply(paint)

        override fun updateDrawState(paint: TextPaint) = apply(paint)

        fun apply(paint: TextPaint) {
            paint.typeface = typeface
            paint.textSkewX = if (isSlanted) -.2f else 0f
            paint.textSize *= scale
        }
    }

    /** An emoji or a symbol of the app, as a small picture. As letters, all emoji would be in the PDF. */
    private inner class IconSpan(private val name: String) : ReplacementSpan() {
        override fun getSize(
            paint: Paint, text: CharSequence?, start: Int, end: Int, metrics: Paint.FontMetricsInt?,
        ) = (paint.textSize * 1.24f).roundToInt()

        override fun draw(
            canvas: Canvas, text: CharSequence?, start: Int, end: Int, x: Float, top: Int, y: Int, bottom: Int,
            paint: Paint,
        ) {
            val side = paint.textSize * 1.16f
            icon(canvas, name, RectF(x, y - side * .83f, x + side, y + side * .17f))
        }
    }

    /** An option of a table, on its colour. */
    private class ChipSpan(private val ground: Int, private val longest: Float) : ReplacementSpan() {
        private fun shown(text: CharSequence, start: Int, end: Int, paint: Paint): CharSequence =
            android.text.TextUtils.ellipsize(
                text.subSequence(start, end).toString(), TextPaint(paint),
                longest - paint.textSize * 1.1f, android.text.TextUtils.TruncateAt.END,
            )

        override fun getSize(
            paint: Paint, text: CharSequence, start: Int, end: Int, metrics: Paint.FontMetricsInt?,
        ) = ceil(shown(text, start, end, paint).let { paint.measureText(it, 0, it.length) } + paint.textSize * 1.1f).toInt()

        override fun draw(
            canvas: Canvas, text: CharSequence, start: Int, end: Int, x: Float, top: Int, y: Int, bottom: Int,
            paint: Paint,
        ) {
            val size = paint.textSize
            val words = shown(text, start, end, paint)
            val width = paint.measureText(words, 0, words.length)
            val color = paint.color
            paint.color = ground
            canvas.drawRoundRect(
                RectF(x, y - size * 1.02f, x + width + size * .84f, y + size * .32f), size * .34f, size * .34f, paint,
            )
            paint.color = color
            canvas.drawText(words, 0, words.length, x + size * .42f, y.toFloat(), paint)
        }
    }

    private fun icon(canvas: Canvas, name: String, place: RectF) {
        val picture = icons.getOrPut(name) { BitmapFactory.decodeFile(iconFiles[name] as? String) } ?: return
        canvas.drawBitmap(picture, null, place, Paint(Paint.FILTER_BITMAP_FLAG))
    }

    private fun paint(size: Float, face: Face, color: Int) =
        TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG).apply {
            hinting = Paint.HINTING_OFF
            textSize = size * U
            this.color = color
            face.apply(this)
        }

    private fun letters(runs: List<*>, font: String, weight: Int, longest: Float): SpannableStringBuilder {
        val text = SpannableStringBuilder()
        for (run in runs) {
            run as Map<*, *>
            val start = text.length
            fun span(what: Any) = text.setSpan(what, start, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            val icon = run["icon"] as? String
            if (icon != null) {
                text.append('\uFFFC')
                span(IconSpan(icon))
                continue
            }
            text.append(run["text"] as String)
            if (text.length == start) continue
            val isCode = run["code"] == true
            val isBold = run["bold"] == true
            val isItalic = run["italic"] == true
            if (isCode || isBold || isItalic) {
                val face = face(if (isCode) "mono" else font, if (isBold) max(weight, 700) else weight, isItalic)
                span(if (isCode) face.scaled(.92f) else face)
            }
            (run["ground"] as? Number)?.let { span(BackgroundColorSpan(it.toInt())) }
            (run["color"] as? Number)?.let { span(ForegroundColorSpan(it.toInt())) }
            if (run["underline"] == true) span(UnderlineSpan())
            if (run["strike"] == true) span(StrikethroughSpan())
            (run["chip"] as? Number)?.let { span(ChipSpan(it.toInt(), longest)) }
            (run["link"] as? String)?.let { span(LinkSpan(it)) }
        }
        return text
    }

    /** Text in lines that are all [line] times as high as its size. */
    private class Setting(val text: CharSequence, val paint: TextPaint, val width: Int, val line: Float) {
        val extra = run {
            val metrics = paint.fontMetrics
            paint.textSize * line - (metrics.descent - metrics.ascent)
        }

        fun layout(start: Int, end: Int = text.length): StaticLayout =
            StaticLayout.Builder.obtain(text, start, end, paint, max(1, width))
                .setIncludePad(false)
                .setLineSpacing(extra, 1f)
                .setBreakStrategy(Layout.BREAK_STRATEGY_HIGH_QUALITY)
                .setHyphenationFrequency(Layout.HYPHENATION_FREQUENCY_NONE)
                .build()

        /** The last line has no space below it. Half of what is between lines goes above the first. */
        fun height(layout: StaticLayout, lines: Int = layout.lineCount) =
            if (lines == layout.lineCount) layout.height + (if (isSpaced(layout)) 0f else extra)
            else layout.getLineTop(lines).toFloat()

        /** Some versions of Android do put space below the last line. */
        private fun isSpaced(layout: StaticLayout): Boolean {
            val last = layout.lineCount - 1
            return layout.getLineBottom(last) - layout.getLineTop(last) >= paint.textSize * line - 1
        }
    }

    private fun draw(paper: Paper, layout: StaticLayout, x: Float, y: Float) {
        val canvas = paper.canvas
        canvas.save()
        canvas.translate(x, y)
        layout.draw(canvas)
        canvas.restore()
        val text = layout.text as? Spanned ?: return
        val from = layout.getLineStart(0)
        val to = layout.getLineEnd(layout.lineCount - 1)
        for (link in text.getSpans(from, to, LinkSpan::class.java)) {
            val start = max(from, text.getSpanStart(link))
            val end = min(to, text.getSpanEnd(link))
            if (start >= end) continue
            for (line in layout.getLineForOffset(start)..layout.getLineForOffset(end)) {
                val a = max(start, layout.getLineStart(line))
                val b = min(end, layout.getLineVisibleEnd(line))
                if (a >= b) continue
                val one = layout.getPrimaryHorizontal(a)
                val other = if (b == layout.getLineVisibleEnd(line)) layout.getLineRight(line) else layout.getPrimaryHorizontal(b)
                val place = RectF(
                    x + min(one, other), y + layout.getLineTop(line), x + max(one, other), y + layout.getLineBottom(line),
                )
                paper.links.add(mapOf("page" to paper.count - 1, "place" to paper.place(place), "url" to link.url))
            }
        }
    }

    // Kinds of blocks

    private fun text(paper: Paper, item: Map<*, *>, usual: String) {
        val font = item["font"] as? String ?: usual
        val size = item.number("size", 11.5f)
        val weight = item.number("weight", 400f).toInt()
        val color = (item["color"] as? Number)?.toInt() ?: INK
        val box = item["box"] as? String
        val ground = (item["ground"] as? Number)?.toInt()
        val sign = item["sign"] as? String
        val signIcon = item["icon"] as? String
        val signSize = item.number("signSize", size * 1.12f) * U

        val left = paper.left + item.number("indent") * U
        val (padX, padY) = when (box) {
            "callout", "card" -> 11 * U to 8 * U
            "code" -> 12 * U to 9 * U
            "quote" -> 12 * U to 1.5f * U
            else -> if (ground != null) 6 * U to 2.5f * U else 0f to 0f
        }
        val signWidth = when {
            signIcon != null -> signSize + 7 * U
            sign != null -> size * 1.95f * U
            else -> 0f
        }
        val x = left + padX + signWidth
        val width = paper.right - x - padX
        val setting = Setting(
            letters(item["runs"] as List<*>, font, weight, width),
            paint(size, face(font, weight, false), color), width.toInt(), item.number("line", 1.5f),
        )

        val before = item.number("before") * U
        if (!paper.isFresh) paper.y += before
        var start = 0
        var isFirst = true
        do {
            var layout = setting.layout(start)
            // A heading does not stay alone at the end of a page.
            val after = if (item["keeps"] == true) 34 * U else 0f
            val room = paper.room - 2 * padY
            val need = max(setting.height(layout), if (signIcon != null) signSize else 0f)
            var end = setting.text.length
            var height = need
            if (need + after > room && !(paper.isFresh && need <= room)) {
                var lines = 0
                while (lines < layout.lineCount && layout.getLineBottom(lines) <= room) lines++
                if (after > 0 && need <= paper.bottom - paper.top) lines = 0
                // Nor does one line of several.
                if (lines == 1 && layout.lineCount > 2 && !paper.isFresh) lines = 0
                if (lines == 0) {
                    if (!paper.isFresh) {
                        paper.next()
                        continue
                    }
                    lines = 1
                }
                if (lines < layout.lineCount) {
                    end = layout.getLineStart(lines)
                    val seen = if (end > start + 1 && setting.text[end - 1] == '\n') end - 1 else end
                    layout = setting.layout(start, seen)
                    height = setting.height(layout)
                }
            }

            val place = RectF(left, paper.y, paper.right, paper.y + height + 2 * padY)
            ground(paper.canvas, place, box, ground)
            val top = paper.y + padY
            if (isFirst) {
                val base = top + setting.extra / 2 + layout.getLineBaseline(0)
                if (signIcon != null) {
                    val middle = base - setting.paint.textSize * .36f
                    icon(
                        paper.canvas, signIcon,
                        RectF(left + padX, middle - signSize / 2, left + padX + signSize, middle + signSize / 2),
                    )
                } else if (sign != null) {
                    sign(paper.canvas, sign, left + padX, base, signWidth, setting.paint, font)
                }
            }
            draw(paper, layout, x, top + setting.extra / 2)
            paper.y = place.bottom
            isFirst = false
            start = end
            if (start < setting.text.length) paper.next()
        } while (start < setting.text.length || isFirst)
        paper.y += min(item.number("after") * U, max(0f, paper.room))
    }

    private fun ground(canvas: Canvas, place: RectF, box: String?, ground: Int?) {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        when (box) {
            "quote" -> {
                paint.color = INK
                canvas.drawRoundRect(RectF(place.left, place.top, place.left + 2.4f * U, place.bottom), U, U, paint)
            }
            "card" -> {
                paint.style = Paint.Style.STROKE
                paint.strokeWidth = .75f * U
                paint.color = LINE
                canvas.drawRoundRect(place, 8 * U, 8 * U, paint)
            }
            "code", "callout" -> {
                paint.color = ground ?: 0xFFF3F3F6.toInt()
                canvas.drawRoundRect(place, 8 * U, 8 * U, paint)
            }
            else -> if (ground != null) {
                paint.color = ground
                canvas.drawRoundRect(place, 5 * U, 5 * U, paint)
            }
        }
    }

    private fun sign(canvas: Canvas, sign: String, x: Float, base: Float, width: Float, letters: TextPaint, font: String) {
        val size = letters.textSize
        val middle = base - size * .36f
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = letters.color
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
        }
        when (sign) {
            "bullet" -> canvas.drawCircle(x + size * .72f, middle, size * .2f, paint)
            "box", "ticked" -> {
                val half = size * .5f
                val center = x + size * .72f
                val box = RectF(center - half, middle - half, center + half, middle + half)
                if (sign == "box") {
                    paint.style = Paint.Style.STROKE
                    paint.strokeWidth = size * .1f
                    paint.color = 0xFF8E8E93.toInt()
                    canvas.drawRoundRect(box, size * .27f, size * .27f, paint)
                } else {
                    paint.color = INK
                    box.inset(-size * .05f, -size * .05f)
                    canvas.drawRoundRect(box, size * .3f, size * .3f, paint)
                    paint.style = Paint.Style.STROKE
                    paint.strokeWidth = size * .14f
                    paint.color = -1
                    canvas.drawPath(
                        Path().apply {
                            moveTo(center - size * .24f, middle + size * .02f)
                            lineTo(center - size * .06f, middle + size * .2f)
                            lineTo(center + size * .26f, middle - size * .18f)
                        },
                        paint,
                    )
                }
            }
            "toggle" -> {
                paint.style = Paint.Style.STROKE
                paint.strokeWidth = size * .13f
                canvas.drawPath(
                    Path().apply {
                        moveTo(x + size * .44f, middle - size * .1f)
                        lineTo(x + size * .72f, middle + size * .18f)
                        lineTo(x + size, middle - size * .1f)
                    },
                    paint,
                )
            }
            else -> {
                val number = TextPaint(letters)
                face(font, 400, false).apply(number)
                canvas.drawText(sign, x + width - size * .5f - number.measureText(sign), base, number)
            }
        }
    }

    private fun rule(paper: Paper) {
        if (paper.room < 20 * U) paper.next()
        if (paper.isFresh) return
        paper.y += 10 * U
        paper.canvas.drawLine(
            paper.left, paper.y, paper.right, paper.y,
            Paint().apply {
                color = LINE
                strokeWidth = .75f * U
            },
        )
        paper.y += 10 * U
    }

    /** Only makes room for it. The PDF engine puts it there as it is, which a canvas does not. */
    private fun image(paper: Paper, item: Map<*, *>) {
        val path = item["path"] as String
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return
        val left = paper.left + item.number("indent") * U
        val widest = paper.right - left
        val highest = min(item.number("highest", 620f) * U, paper.bottom - paper.top)
        val scale = min(min(widest / bounds.outWidth, highest / bounds.outHeight), item.number("scale", .75f) * U)
        val width = bounds.outWidth * scale
        val height = bounds.outHeight * scale
        if (!paper.isFresh) paper.y += 5 * U
        if (height > paper.room + 1) paper.next()
        val place = RectF(left, paper.y, left + width, paper.y + height)
        paper.pictures.add(
            mapOf(
                "page" to paper.count - 1, "place" to paper.place(place), "path" to path,
                "radius" to item.number("radius", 6f),
            ),
        )
        paper.y = place.bottom + min(7 * U, max(0f, paper.room))
    }

    private fun table(paper: Paper, item: Map<*, *>, font: String) {
        val rows = (item["rows"] as List<*>).map { row -> (row as List<*>).map { it as List<*> } }
        val count = rows.maxOfOrNull { it.size } ?: return
        if (count == 0) return
        val hasHeader = item["header"] == true
        val usual = item.number("size", 10.8f)
        val width = paper.right - paper.left
        val padX = 7 * U
        val padY = 4.5f * U

        // Letters get smaller before words are cut.
        var size = usual
        lateinit var cells: List<List<Setting>>
        lateinit var columns: FloatArray
        for (scale in listOf(1f, .88f, .76f, .64f)) {
            size = usual * scale
            val texts = rows.mapIndexed { i, row ->
                val weight = if (i == 0 && hasHeader) 600 else 400
                val paint = paint(size, face(font, weight, false), INK)
                List(count) { c ->
                    letters(row.getOrNull(c) ?: emptyList<Any>(), font, weight, width / count - 2 * padX) to paint
                }
            }
            val natural = FloatArray(count) { c ->
                max(24 * U, texts.maxOf { Layout.getDesiredWidth(it[c].first, it[c].second) } + 2 * padX + U)
            }
            val least = FloatArray(count) { c ->
                min(natural[c], max(24 * U, texts.maxOf { longestWord(it[c].first, it[c].second) } + 2 * padX + U))
            }
            columns = share(width, natural, least)
            cells = texts.map { row ->
                row.mapIndexed { c, (text, paint) -> Setting(text, paint, (columns[c] - 2 * padX).toInt(), 1.4f) }
            }
            if (least.sum() <= width) break
        }

        if (!paper.isFresh) paper.y += 8 * U
        val line = Paint().apply {
            color = LINE
            strokeWidth = .75f * U
            style = Paint.Style.STROKE
        }

        fun row(settings: List<Setting>, isHeader: Boolean) {
            val starts = IntArray(count)
            var isFirst = true
            while (isFirst || settings.indices.any { starts[it] < settings[it].text.length }) {
                val layouts = settings.mapIndexed { c, setting -> setting.layout(starts[c]) }
                val need = settings.indices.maxOf { settings[it].height(layouts[it]) } + 2 * padY
                if (need > paper.room && !paper.isFresh && (isFirst || need <= paper.bottom - paper.top)) {
                    paper.next()
                    if (!isHeader && hasHeader && cells[0].all { it.height(it.layout(0)) < 80 * U }) {
                        row(cells[0], true)
                    }
                    if (need <= paper.room) continue
                }
                // Longer than a page: as many lines as there is room for, and the rest on the next one.
                val room = paper.room - 2 * padY
                val parts = settings.mapIndexed { c, setting ->
                    val layout = layouts[c]
                    if (setting.height(layout) <= room) {
                        starts[c] = setting.text.length
                        layout
                    } else {
                        var lines = 0
                        while (lines < layout.lineCount && layout.getLineBottom(lines) <= room) lines++
                        val start = starts[c]
                        starts[c] = layout.getLineStart(max(1, lines))
                        setting.layout(start, starts[c])
                    }
                }
                val height = min(need, paper.room)
                var x = paper.left
                for (c in 0 until count) {
                    val place = RectF(x, paper.y, x + columns[c], paper.y + height)
                    if (isHeader) {
                        paper.canvas.drawRect(place, Paint().apply { color = 0xFFF5F5F7.toInt() })
                    }
                    paper.canvas.drawRect(place, line)
                    draw(paper, parts[c], x + padX, paper.y + padY + settings[c].extra / 2)
                    x += columns[c]
                }
                paper.y += height
                isFirst = false
                if (settings.indices.any { starts[it] < settings[it].text.length }) paper.next()
            }
        }

        cells.forEachIndexed { i, settings -> row(settings, i == 0 && hasHeader) }
        paper.y += min(8 * U, max(0f, paper.room))
    }

    private fun longestWord(text: CharSequence, paint: TextPaint): Float {
        var longest = 0f
        var start = 0
        for (i in 0..text.length) {
            if (i < text.length && !text[i].isWhitespace()) continue
            if (i > start) longest = max(longest, Layout.getDesiredWidth(text, start, i, paint))
            start = i + 1
        }
        return longest
    }

    /** Divides [width]: every column gets its [least], and the more the more it would like to have. */
    private fun share(width: Float, natural: FloatArray, least: FloatArray): FloatArray {
        val wanted = natural.sum()
        if (wanted <= width) return FloatArray(natural.size) { natural[it] + (width - wanted) / natural.size }
        val needed = least.sum()
        if (needed >= width) return FloatArray(natural.size) { least[it] * width / needed }
        return FloatArray(natural.size) {
            least[it] + (width - needed) * (natural[it] - least[it]) / (wanted - needed)
        }
    }

    private fun Map<*, *>.number(key: String, otherwise: Float = 0f) = (this[key] as? Number)?.toFloat() ?: otherwise

    private fun Map<*, *>.numbers(key: String) = (this[key] as List<*>).map { (it as Number).toFloat() }
}
