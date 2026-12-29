package app.database.vault.pdf

import com.artifex.mupdf.fitz.Buffer
import com.artifex.mupdf.fitz.ColorSpace
import com.artifex.mupdf.fitz.Document
import com.artifex.mupdf.fitz.DocumentWriter
import com.artifex.mupdf.fitz.DrawDevice
import com.artifex.mupdf.fitz.Font
import com.artifex.mupdf.fitz.Image
import com.artifex.mupdf.fitz.Matrix
import com.artifex.mupdf.fitz.PDFAnnotation
import com.artifex.mupdf.fitz.PDFDocument
import com.artifex.mupdf.fitz.PDFGraftMap
import com.artifex.mupdf.fitz.PDFObject
import com.artifex.mupdf.fitz.PDFPage
import com.artifex.mupdf.fitz.Pixmap
import com.artifex.mupdf.fitz.Point
import com.artifex.mupdf.fitz.Quad
import com.artifex.mupdf.fitz.Rect
import com.artifex.mupdf.fitz.RectI
import java.io.File
import java.util.Locale
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** The document needs a password, or another one than it was given. */
class PasswordNeeded(val isWrong: Boolean) : Exception("password")

/** Something the user can be told as it is. */
class ToolProblem(message: String) : Exception(message)

typealias Progress = (done: Int, total: Int) -> Unit

typealias Arguments = Map<*, *>

/**
 * Everything the app does to PDF files, with the MuPDF engine. Nothing of Android is used in here,
 * so all of it is also tested on a computer.
 *
 * Places on a page come as fractions of what is seen of it, from its upper left corner.
 */
object PdfTools {
    // Not garbage=deduplicate: MuPDF 1.28.5 then loses streams that were changed.
    private const val SAVE = "garbage=compact,compress,compress-fonts"

    /** What a tool has to tell, or null. It has to be something that can be sent to Dart. */
    fun call(tool: String, a: Arguments, progress: Progress = { _, _ -> }): Any? =
        run(tool, a, progress).takeIf { it != Unit }

    private fun run(tool: String, a: Arguments, progress: Progress): Any? = when (tool) {
        "arrange" -> arrange(a, progress)
        "assemble" -> assemble(a, progress)
        "cut" -> cut(a)
        "crop" -> crop(a)
        "compress" -> compress(a, progress)
        "extractImages" -> extractImages(a, progress)
        "text" -> text(a, progress)
        "stamp" -> stamp(a, progress)
        "number" -> number(a)
        "toImages" -> toImages(a, progress)
        "annotate" -> annotate(a)
        "redact" -> redact(a)
        "protect" -> protect(a)
        "unprotect" -> unprotect(a)
        "finish" -> finish(a)
        "fromWord" -> fromWord(a, progress)
        else -> throw IllegalArgumentException(tool)
    }

    // Opening

    fun open(path: String, password: String?): PDFDocument {
        val document = Document.openDocument(path)
        if (document !is PDFDocument) {
            document.destroy()
            throw ToolProblem("This is not a PDF.")
        }
        if (document.needsPassword() && !document.authenticatePassword(password ?: "")) {
            document.destroy()
            throw PasswordNeeded(isWrong = !password.isNullOrEmpty())
        }
        return document
    }

    private fun <T> withDocument(a: Arguments, action: (PDFDocument) -> T): T {
        val document = open(a["path"] as String, a["password"] as String?)
        try {
            return action(document)
        } finally {
            document.destroy()
        }
    }

    private fun edit(a: Arguments, options: String = SAVE, action: (PDFDocument) -> Unit) =
        withDocument(a) { document ->
            action(document)
            document.save(a["out"] as String, options)
        }

    /** What there is to know before showing a document. */
    fun describe(document: PDFDocument): Map<String, Any?> = mapOf(
        "title" to document.getMetaData(Document.META_INFO_TITLE),
        "isEncrypted" to !document.isUnencryptedPDF,
        "pages" to (0 until document.countPages()).flatMap { i ->
            page(document, i) { page ->
                val size = page.bounds
                listOf((size.x1 - size.x0).toDouble(), (size.y1 - size.y0).toDouble())
            }
        }.toDoubleArray(),
    )

    private fun <T> page(document: PDFDocument, index: Int, action: (PDFPage) -> T): T {
        val page = document.loadPage(index) as PDFPage
        try {
            return action(page)
        } finally {
            page.destroy()
        }
    }

    /** A page in red, green, blue and alpha, on white. */
    fun render(document: PDFDocument, index: Int, width: Int): Map<String, Any> =
        page(document, index) { page ->
            val pixmap = draw(page, width / (page.bounds.x1 - page.bounds.x0), withAlpha = true)
            try {
                mapOf(
                    "width" to pixmap.width,
                    "height" to pixmap.height,
                    "pixels" to pixmap.samples,
                )
            } finally {
                pixmap.destroy()
            }
        }

    private fun draw(page: PDFPage, scale: Float, withAlpha: Boolean): Pixmap {
        val matrix = Matrix(scale)
        val pixmap = Pixmap(ColorSpace.DeviceRGB, page.bounds.transform(matrix), withAlpha)
        pixmap.clear(255)
        val device = DrawDevice(pixmap)
        try {
            page.run(device, matrix, null)
            device.close()
        } finally {
            device.destroy()
        }
        return pixmap
    }

    /** Where [needle] is, as page, left, top, right and bottom. */
    fun search(document: PDFDocument, needle: String): DoubleArray =
        (0 until document.countPages()).flatMap { i ->
            page(document, i) { page ->
                page.search(needle).orEmpty().flatMap { quads ->
                    quads.flatMap { quad ->
                        listOf(i.toDouble()) + fractions(page.bounds, quad.toRect())
                    }
                }
            }
        }.toDoubleArray()

    /** The lines of text on a page, for highlighting: left, top, right and bottom of each letter. */
    fun letters(document: PDFDocument, index: Int): Map<String, Any> =
        page(document, index) { page ->
            val text = StringBuilder()
            val places = ArrayList<Double>()
            val structured = page.toStructuredText()
            try {
                for (block in structured.blocks) {
                    for (line in block.lines) {
                        for (char in line.chars) {
                            text.appendCodePoint(char.c)
                            val place = fractions(page.bounds, char.quad.toRect())
                            repeat(Character.charCount(char.c)) { places.addAll(place) }
                        }
                        text.append('\n')
                        places.addAll(listOf(.0, .0, .0, .0))
                    }
                }
            } finally {
                structured.destroy()
            }
            mapOf("text" to text.toString(), "places" to places.toDoubleArray())
        }

    private fun fractions(page: Rect, place: Rect): List<Double> {
        val width = (page.x1 - page.x0).toDouble()
        val height = (page.y1 - page.y0).toDouble()
        return listOf(
            (place.x0 - page.x0) / width,
            (place.y0 - page.y0) / height,
            (place.x1 - page.x0) / width,
            (place.y1 - page.y0) / height,
        )
    }

    // Pages

    /** New order of the pages of one document, some of them turned. Those left out are deleted. */
    private fun arrange(a: Arguments, progress: Progress) = edit(a) { document ->
        val order = (a["pages"] as List<*>).map { (it as Number).toInt() }
        val turns = (a["turns"] as List<*>).map { (it as Number).toInt() }
        order.forEachIndexed { i, index ->
            if (turns[i] % 360 != 0) turn(document.findPage(index), turns[i])
            progress(i + 1, order.size)
        }
        document.rearrangePages(order.toIntArray())
    }

    private fun turn(page: PDFObject, by: Int) {
        val now = page.getInheritable("Rotate").let { if (it.isNumber) it.asInteger() else 0 }
        page.put("Rotate", Math.floorMod(now + by, 360))
    }

    /** One document of pages and pictures from several files. */
    private fun assemble(a: Arguments, progress: Progress) {
        val sources = (a["sources"] as List<*>).map { it as Arguments }
        val parts = (a["parts"] as List<*>).map { it as Arguments }
        val documents = HashMap<Int, Pair<PDFDocument, PDFGraftMap>>()
        val result = PDFDocument()
        try {
            parts.forEachIndexed { i, part ->
                val source = (part["source"] as Number).toInt()
                val file = sources[source]
                val turn = (part["turn"] as Number?)?.toInt() ?: 0
                if (file["isImage"] == true) {
                    addPicture(result, file["path"] as String, a, turn)
                } else {
                    val (document, map) = documents.getOrPut(source) {
                        open(file["path"] as String, file["password"] as String?)
                            .let { it to result.newPDFGraftMap() }
                    }
                    map.graftPage(-1, document, (part["page"] as Number).toInt())
                    if (turn % 360 != 0) turn(result.findPage(result.countPages() - 1), turn)
                }
                progress(i + 1, parts.size)
            }
            result.save(a["out"] as String, SAVE)
        } finally {
            result.destroy()
            documents.values.forEach { it.first.destroy() }
        }
    }

    /** A page with a picture: as large as the picture, or of [a]'s size with a margin. */
    private fun addPicture(document: PDFDocument, path: String, a: Arguments, turn: Int) {
        val image = Image(path)
        // Cameras save pictures as the sensor sees them, and how to turn them.
        val (isTurned, orient) = orientation(image.orientation)
        val width = (if (isTurned) image.height else image.width).toFloat()
        val height = (if (isTurned) image.width else image.height).toFloat()
        val shape = (a["paper"] as List<*>?)?.map { (it as Number).toFloat() }
        val margin = (a["margin"] as Number?)?.toFloat() ?: 0f
        val paper: Pair<Float, Float> = when {
            shape == null -> {
                // As wide as a sheet of A4, so that it can be read and printed.
                val scale = if (width > height) 842f / width else 595f / width
                Pair(width * scale + 2 * margin, height * scale + 2 * margin)
            }
            width > height -> Pair(max(shape[0], shape[1]), min(shape[0], shape[1]))
            else -> Pair(min(shape[0], shape[1]), max(shape[0], shape[1]))
        }
        val scale = min((paper.first - 2 * margin) / width, (paper.second - 2 * margin) / height)
        val (w, h) = Pair(width * scale, height * scale)
        val place = Matrix(
            w, 0f, 0f, h, (paper.first - w) / 2, (paper.second - h) / 2,
        )
        val resources = document.newDictionary()
        val pictures = document.newDictionary()
        pictures.put("Im", document.addImage(image))
        resources.put("XObject", pictures)
        // The picture is a square of 1 by 1, which is oriented first and placed then.
        val content = "q ${numbers(place)} cm ${numbers(orient)} cm /Im Do Q"
        document.insertPage(
            -1,
            document.addPage(
                Rect(0f, 0f, paper.first, paper.second), Math.floorMod(turn, 360), resources, content,
            ),
        )
        image.destroy()
    }

    /** For the eight ways a camera can be held. In PDF, up is up. */
    private fun orientation(value: Int): Pair<Boolean, Matrix> = when (value) {
        // MuPDF: 1-4 turn by 0, 90, 180 and 270 degrees against the clock, 5-8 also mirror.
        2 -> true to Matrix(0f, 1f, -1f, 0f, 1f, 0f)
        3 -> false to Matrix(-1f, 0f, 0f, -1f, 1f, 1f)
        4 -> true to Matrix(0f, -1f, 1f, 0f, 0f, 1f)
        5 -> false to Matrix(-1f, 0f, 0f, 1f, 1f, 0f)
        6 -> true to Matrix(0f, -1f, -1f, 0f, 1f, 1f)
        7 -> false to Matrix(1f, 0f, 0f, -1f, 0f, 1f)
        8 -> true to Matrix(0f, 1f, 1f, 0f, 0f, 0f)
        else -> false to Matrix()
    }

    /** Every page becomes [a]'s columns times rows pages. */
    private fun cut(a: Arguments) = withDocument(a) { document ->
        val columns = (a["columns"] as Number).toInt()
        val rows = (a["rows"] as Number).toInt()
        val chosen = pagesOf(a, document)
        val result = PDFDocument()
        try {
            val map = result.newPDFGraftMap()
            for (i in 0 until document.countPages()) {
                val isCut = i in chosen
                val across = if (isCut) columns else 1
                val down = if (isCut) rows else 1
                for (row in 0 until down) for (column in 0 until across) {
                    map.graftPage(-1, document, i)
                    if (across * down == 1) continue
                    page(result, result.countPages() - 1) { page ->
                        val all = page.bounds
                        val width = (all.x1 - all.x0) / across
                        val height = (all.y1 - all.y0) / down
                        page.setCropBox(
                            Rect(
                                all.x0 + column * width,
                                all.y0 + row * height,
                                all.x0 + (column + 1) * width,
                                all.y0 + (row + 1) * height,
                            ),
                        )
                    }
                }
            }
            result.save(a["out"] as String, SAVE)
        } finally {
            result.destroy()
        }
    }

    private fun crop(a: Arguments) = edit(a) { document ->
        val place = (a["place"] as List<*>).map { (it as Number).toFloat() }
        for (i in pagesOf(a, document)) page(document, i) { it.setCropBox(placeOn(it, place)) }
    }

    private fun placeOn(page: PDFPage, fractions: List<Float>): Rect {
        val all = page.bounds
        val width = all.x1 - all.x0
        val height = all.y1 - all.y0
        return Rect(
            all.x0 + fractions[0] * width,
            all.y0 + fractions[1] * height,
            all.x0 + fractions[2] * width,
            all.y0 + fractions[3] * height,
        )
    }

    /** The pages chosen, or all. */
    private fun pagesOf(a: Arguments, document: PDFDocument): List<Int> {
        val count = document.countPages()
        return (a["pages"] as List<*>?)?.map { (it as Number).toInt() }?.filter { it in 0 until count }
            ?: (0 until count).toList()
    }

    // Pictures

    /** The pictures in a document, without the masks that belong to others. */
    private fun pictures(document: PDFDocument): List<PDFObject> {
        val masks = HashSet<Int>()
        val found = ArrayList<PDFObject>()
        for (number in 1 until document.countObjects()) {
            val reference = document.newIndirect(number, 0)
            val picture = try {
                reference.resolve()
            } catch (_: RuntimeException) {
                continue
            }
            if (picture == null || !picture.isDictionary) continue
            if (picture.get("Subtype").toString() != "/Image") continue
            for (mask in listOf("SMask", "Mask")) {
                val other = picture.get(mask)
                if (other.isIndirect) masks.add(other.asIndirect())
            }
            if (reference.isStream) found.add(reference)
        }
        return found.filter { it.asIndirect() !in masks }
    }

    private fun compress(a: Arguments, progress: Progress) = edit(
        a, "$SAVE,compress-images,objstms",
    ) { document ->
        val longest = (a["longest"] as Number).toInt()
        val quality = (a["quality"] as Number).toInt()
        val all = pictures(document)
        all.forEachIndexed { i, reference ->
            try {
                shrink(document, reference, longest, quality)
            } catch (_: RuntimeException) {
                // Stays as it is.
            }
            progress(i + 1, all.size)
        }
        document.subsetFonts()
    }

    private fun shrink(document: PDFDocument, reference: PDFObject, longest: Int, quality: Int) {
        val dictionary = reference.resolve()
        // Black and white scans are smaller as they are, and single colours have a meaning.
        if (dictionary.get("ImageMask").asBoolean()) return
        if (dictionary.get("BitsPerComponent").asInteger() == 1) return
        if (dictionary.get("Mask").isArray) return
        val before = reference.readRawStream().size
        if (before < 20_000) return
        val image = document.loadImage(reference)
        try {
            val scale = min(1f, longest.toFloat() / max(image.width, image.height))
            // Without its mask, which stays a picture of its own.
            val picture = flat(image, scale)
            val jpeg = try {
                picture.asJPEG(quality, false)
            } finally {
                picture.destroy()
            }
            if (jpeg.length > before * .92) return
            val width = max(1, (image.width * scale).toInt())
            val height = max(1, (image.height * scale).toInt())
            reference.put("Filter", document.newName("DCTDecode"))
            for (name in listOf("DecodeParms", "Decode", "Intent", "Alternates")) reference.delete(name)
            reference.put("ColorSpace", document.newName("DeviceRGB"))
            reference.put("BitsPerComponent", 8)
            reference.put("Width", width)
            reference.put("Height", height)
            // Last, as a change to the rest would make a new object without it.
            reference.writeRawStream(jpeg)
        } finally {
            image.destroy()
        }
    }

    /** The colours of a picture without its transparency, in RGB. */
    private fun flat(image: Image, scale: Float): Pixmap {
        val width = max(1, (image.width * scale).toInt())
        val height = max(1, (image.height * scale).toInt())
        if (scale == 1f || image.mask != null) {
            val full = image.toPixmap()
            val rgb = if (full.colorSpace?.isRGB == true && !full.alpha) {
                full
            } else {
                full.convertToColorSpace(ColorSpace.DeviceRGB, null, null, 0, false)
                    .also { full.destroy() }
            }
            if (scale == 1f) return rgb
            val plain = Image(rgb)
            rgb.destroy()
            try {
                return drawn(plain, width, height)
            } finally {
                plain.destroy()
            }
        }
        return drawn(image, width, height)
    }

    private fun drawn(image: Image, width: Int, height: Int): Pixmap {
        val pixmap = Pixmap(ColorSpace.DeviceRGB, 0, 0, width, height, false)
        pixmap.clear(255)
        val device = DrawDevice(pixmap)
        try {
            device.fillImage(image, Matrix(width.toFloat(), 0f, 0f, height.toFloat(), 0f, 0f), 1f, 0)
            device.close()
        } finally {
            device.destroy()
        }
        return pixmap
    }

    /** Saves all pictures that are large enough to be looked at, and returns the files. */
    private fun extractImages(a: Arguments, progress: Progress): List<String> = withDocument(a) { document ->
        val folder = File(a["out"] as String).apply { mkdirs() }
        val name = a["name"] as String
        val all = pictures(document)
        val files = ArrayList<String>()
        all.forEachIndexed { i, reference ->
            try {
                val dictionary = reference.resolve()
                val isLarge = dictionary.get("Width").asInteger() >= 24 &&
                    dictionary.get("Height").asInteger() >= 24
                if (isLarge && !dictionary.get("ImageMask").asBoolean()) {
                    val base = File(folder, "$name ${files.size + 1}").path
                    val filter = dictionary.get("Filter").let { if (it.isArray && it.size() == 1) it.get(0) else it }
                    val isPhoto = filter.toString() == "/DCTDecode" &&
                        !dictionary.get("SMask").isDictionary &&
                        !dictionary.get("ColorSpace").toString().contains("CMYK") &&
                        !dictionary.get("Decode").isArray
                    if (isPhoto) {
                        File("$base.jpg").writeBytes(reference.readRawStream())
                        files.add("$base.jpg")
                    } else {
                        savePng(document, reference, "$base.png")
                        files.add("$base.png")
                    }
                }
            } catch (_: RuntimeException) {
                // One that cannot be read is no reason to keep the others back.
            }
            progress(i + 1, all.size)
        }
        files
    }

    private fun savePng(document: PDFDocument, reference: PDFObject, path: String) {
        val image = document.loadImage(reference)
        val mask = image.mask
        try {
            val colours = flat(image, 1f)
            val whole = if (mask == null) colours else {
                val gray = mask.toPixmap()
                try {
                    val isSameSize = gray.width == colours.width && gray.height == colours.height
                    if (isSameSize) Pixmap(colours, gray).also { colours.destroy() } else colours
                } finally {
                    gray.destroy()
                }
            }
            whole.saveAsPNG(path)
            whole.destroy()
        } finally {
            mask?.destroy()
            image.destroy()
        }
    }

    private fun toImages(a: Arguments, progress: Progress): List<String> = withDocument(a) { document ->
        val folder = File(a["out"] as String).apply { mkdirs() }
        val name = a["name"] as String
        val dpi = (a["dpi"] as Number).toFloat()
        val isPng = a["format"] == "png"
        val pages = pagesOf(a, document)
        pages.mapIndexed { i, index ->
            page(document, index) { page ->
                // Not larger than what a phone has the memory for.
                val size = page.bounds
                val area = (size.x1 - size.x0) * (size.y1 - size.y0)
                val scale = min(dpi / 72, sqrt(40_000_000f / area))
                val pixmap = draw(page, scale, withAlpha = false)
                pixmap.setResolution((scale * 72).toInt(), (scale * 72).toInt())
                val path = File(folder, "$name ${index + 1}.${if (isPng) "png" else "jpg"}").path
                if (isPng) pixmap.saveAsPNG(path) else pixmap.saveAsJPEG(path, 90)
                pixmap.destroy()
                progress(i + 1, pages.size)
                path
            }
        }
    }

    private fun text(a: Arguments, progress: Progress): List<String> = withDocument(a) { document ->
        val count = document.countPages()
        (0 until count).map { i ->
            page(document, i) { page ->
                val structured = page.toStructuredText("dehyphenate")
                try {
                    structured.asText().trim()
                } finally {
                    structured.destroy()
                    progress(i + 1, count)
                }
            }
        }
    }

    // Drawing on pages

    /** Not push: in MuPDF 1.28.5, that frees what it is given while it is still used. */
    private fun PDFObject.add(thing: PDFObject) = put(size(), thing)

    /** Adds to what a page shows, and makes [content] independent of what is already there. */
    private fun draw(document: PDFDocument, page: PDFPage, content: String, isBehind: Boolean) {
        val dictionary = page.getObject()
        val now = dictionary.get("Contents")
        val all = document.newArray()
        val own = document.addStream(Buffer().apply { writeLine("q $content Q") }, null)
        if (isBehind) all.add(own)
        all.add(document.addStream(Buffer().apply { writeLine("q") }, null))
        if (now.isArray) {
            for (i in 0 until now.size()) all.add(now.get(i))
        } else if (now.isStream) {
            all.add(now)
        }
        all.add(document.addStream(Buffer().apply { writeLine("Q") }, null))
        if (!isBehind) all.add(own)
        dictionary.put("Contents", all)
    }

    /** Only the text and pictures of a Word document. Its tables become lines. */
    private fun fromWord(a: Arguments, progress: Progress) {
        val document = Document.openDocument(a["path"] as String)
        val draft = "${a["out"]}.draft"
        try {
            document.layout(595f, 842f, 11f)
            val writer = DocumentWriter(draft, "pdf", "compress")
            val count = document.countPages()
            for (i in 0 until count) {
                val page = document.loadPage(i)
                val device = writer.beginPage(page.bounds)
                page.run(device, Matrix.Identity())
                writer.endPage()
                page.destroy()
                progress(i + 1, count)
            }
            writer.close()
            writer.destroy()
            // Whole fonts are in there now, some with letters for all of East Asia.
            edit(mapOf("path" to draft, "out" to a["out"])) { it.subsetFonts() }
        } finally {
            document.destroy()
            File(draft).delete()
        }
    }

    /** Puts pictures as they are, and links, on pages that were just written. */
    private fun finish(a: Arguments) = edit(a) { document ->
        (a["title"] as String?)?.let { document.setMetaData(Document.META_INFO_TITLE, it) }
        fun each(key: String, action: (Arguments, PDFPage, Rect) -> Unit) {
            for (thing in a[key] as List<*>) {
                thing as Arguments
                page(document, thing["page"] as Int) { page ->
                    val bounds = page.bounds
                    val (x0, y0, x1, y1) = (thing["place"] as List<*>).map { (it as Number).toFloat() }
                    val (width, height) = bounds.x1 - bounds.x0 to bounds.y1 - bounds.y0
                    action(thing, page, Rect(x0 * width, y0 * height, x1 * width, y1 * height))
                }
            }
        }
        val known = HashMap<String, PDFObject>()
        each("pictures") { thing, page, place ->
            val path = thing["path"] as String
            val picture = known.getOrPut(path) {
                val image = Image(path)
                document.addImage(image).also { image.destroy() }
            }
            val name = resource(document, page, "XObject", picture)
            val top = page.bounds.y1 - page.bounds.y0
            val (left, right) = place.x0 to place.x1
            val (low, high) = top - place.y1 to top - place.y0
            val r = minOf((thing["radius"] as Number).toFloat(), (right - left) / 2, (high - low) / 2)
            val k = r * .448f
            val shape = listOf(
                numbers(left + r, low) + " m",
                numbers(right - r, low) + " l",
                numbers(right - k, low, right, low + k, right, low + r) + " c",
                numbers(right, high - r) + " l",
                numbers(right, high - k, right - k, high, right - r, high) + " c",
                numbers(left + r, high) + " l",
                numbers(left + k, high, left, high - k, left, high - r) + " c",
                numbers(left, low + r) + " l",
                numbers(left, low + k, left + k, low, left + r, low) + " c",
            ).joinToString(" ")
            val matrix = numbers(right - left, 0f, 0f, high - low, left, low)
            draw(document, page, "$shape h W n $matrix cm /$name Do", isBehind = false)
        }
        each("links") { thing, page, place -> page.createLink(place, thing["url"] as String).destroy() }
    }

    /** A place for [thing] in the [kind] of resources of a page. Returns its name. */
    private fun resource(document: PDFDocument, page: PDFPage, kind: String, thing: PDFObject): String {
        val dictionary = page.getObject()
        var resources = dictionary.getInheritable("Resources")
        if (!resources.isDictionary) {
            resources = document.newDictionary()
            dictionary.put("Resources", resources)
            resources = dictionary.get("Resources")
        }
        if (!resources.get(kind).isDictionary) resources.put(kind, document.newDictionary())
        val named = resources.get(kind)
        val name = "Db${thing.asIndirect()}"
        named.put(name, thing)
        return name
    }

    /** From fractions of what is seen, with up being down, to the units and directions of PDF. */
    private fun toPdf(page: PDFPage): Matrix = page.transform.invert()

    private fun numbers(m: Matrix) = numbers(m.a, m.b, m.c, m.d, m.e, m.f)

    private fun numbers(vararg values: Float) =
        values.joinToString(" ") { String.format(Locale.US, "%.5f", it) }

    /**
     * Puts pictures on pages, for watermarks, signatures and text. Each has a middle, a width, a
     * height as fractions of the width of the page, and an angle with the clock.
     */
    private fun stamp(a: Arguments, progress: Progress) = edit(a) { document ->
        val stamps = (a["stamps"] as List<*>).map { it as Arguments }
        val known = HashMap<String, PDFObject>()
        stamps.forEachIndexed { i, stamp ->
            place(document, stamp, known)
            progress(i + 1, stamps.size)
        }
    }

    private fun place(document: PDFDocument, stamp: Arguments, known: HashMap<String, PDFObject>) {
        val picture = known.getOrPut(stamp["image"] as String) {
            val image = Image(stamp["image"] as String)
            document.addImage(image).also { image.destroy() }
        }
        val opacity = (stamp["opacity"] as Number?)?.toFloat() ?: 1f
        val look = known.getOrPut("opacity $opacity") {
            val state = document.newDictionary()
            state.put("ca", opacity)
            state.put("CA", opacity)
            // Not addObject, for the same reason as below.
            document.createObject().also { it.writeObject(state) }
        }
        val angle = Math.toRadians((stamp["angle"] as Number?)?.toDouble() ?: .0)
        for (index in pagesOf(stamp, document)) page(document, index) { page ->
            val all = page.bounds
            val pageWidth = all.x1 - all.x0
            val x = all.x0 + (stamp["x"] as Number).toFloat() * pageWidth
            val y = all.y0 + (stamp["y"] as Number).toFloat() * (all.y1 - all.y0)
            val width = (stamp["width"] as Number).toFloat() * pageWidth
            val height = (stamp["height"] as Number).toFloat() * pageWidth
            // A square of 1 by 1 with the picture upside down, as down is up here.
            val matrix = Matrix(1f, 0f, 0f, -1f, -.5f, .5f)
                .concatenated(Matrix(width, 0f, 0f, height, 0f, 0f))
                .concatenated(
                    Matrix(
                        cos(angle).toFloat(), sin(angle).toFloat(),
                        -sin(angle).toFloat(), cos(angle).toFloat(), x, y,
                    ),
                )
                .concatenated(toPdf(page))
            val image = resource(document, page, "XObject", picture)
            val state = resource(document, page, "ExtGState", look)
            draw(
                document, page, "/$state gs ${numbers(matrix)} cm /$image Do",
                isBehind = stamp["isBehind"] == true,
            )
        }
    }

    /** This first, [next] then. */
    private fun Matrix.concatenated(next: Matrix) = Matrix(
        a * next.a + b * next.c,
        a * next.b + b * next.d,
        c * next.a + d * next.c,
        c * next.b + d * next.d,
        e * next.a + f * next.c + next.e,
        e * next.b + f * next.d + next.f,
    )

    private fun number(a: Arguments) = edit(a) { document ->
        val pages = pagesOf(a, document)
        val pattern = a["pattern"] as String
        val first = (a["first"] as Number).toInt()
        val last = first + pages.size - 1
        val size = (a["size"] as Number).toFloat()
        val margin = (a["margin"] as Number).toFloat()
        val color = colorOf(a["color"])
        val font = Font("Helvetica")
        val reference = document.addSimpleFont(font, 0)
        pages.forEachIndexed { i, index ->
            val words = pattern.replace("{n}", "${first + i}").replace("{total}", "$last")
            var width = 0f
            for (letter in words) width += font.advanceGlyph(font.encodeCharacter(letter.code))
            width *= size
            page(document, index) { page ->
                val all = page.bounds
                // -1, 0 and 1 for left, middle and right, and for top and bottom.
                val across = (a["across"] as Number).toInt()
                val x = when (across) {
                    -1 -> all.x0 + margin
                    0 -> (all.x0 + all.x1 - width) / 2
                    else -> all.x1 - margin - width
                }
                val y = if ((a["down"] as Number).toInt() < 0) all.y0 + margin + size * .72f else all.y1 - margin
                val matrix = Matrix(1f, 0f, 0f, -1f, x, y).concatenated(toPdf(page))
                val name = resource(document, page, "Font", reference)
                val escaped = words.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
                draw(
                    document, page,
                    "BT ${numbers(*color)} rg /$name ${numbers(size)} Tf ${numbers(matrix)} Tm ($escaped) Tj ET",
                    isBehind = false,
                )
            }
        }
    }

    private fun colorOf(value: Any?): FloatArray {
        val argb = (value as Number).toLong()
        return floatArrayOf(
            (argb shr 16 and 0xFF) / 255f,
            (argb shr 8 and 0xFF) / 255f,
            (argb and 0xFF) / 255f,
        )
    }

    /** Adds notes that other apps can show, change and remove too. Text comes as pictures. */
    private fun annotate(a: Arguments) = edit(a) { document ->
        val marks = (a["marks"] as List<*>).map { it as Arguments }
        val known = HashMap<String, PDFObject>()
        for (mark in marks) {
            if (mark["kind"] == "picture") {
                place(document, mark, known)
                continue
            }
            page(document, (mark["page"] as Number).toInt()) { page ->
                annotate(page, mark)
                page.update()
            }
        }
    }

    private fun annotate(page: PDFPage, mark: Arguments) {
        val all = page.bounds
        val width = all.x1 - all.x0
        val height = all.y1 - all.y0
        val points = (mark["points"] as DoubleArray).toList().chunked(2).map { (x, y) ->
            Point(all.x0 + x.toFloat() * width, all.y0 + y.toFloat() * height)
        }
        val line = ((mark["width"] as Number?)?.toFloat() ?: 0f) * width
        val color = colorOf(mark["color"])
        fun create(type: Int) = page.createAnnotation(type).apply {
            setColor(color)
            opacity = (mark["opacity"] as Number?)?.toFloat() ?: 1f
        }
        fun box() = Rect(
            min(points[0].x, points[1].x), min(points[0].y, points[1].y),
            max(points[0].x, points[1].x), max(points[0].y, points[1].y),
        )
        when (val kind = mark["kind"]) {
            "ink" -> create(PDFAnnotation.TYPE_INK).apply {
                setBorderWidth(line)
                setInkList(arrayOf(points.toTypedArray()))
                update()
            }
            "highlight", "underline", "strike" -> create(
                when (kind) {
                    "highlight" -> PDFAnnotation.TYPE_HIGHLIGHT
                    "underline" -> PDFAnnotation.TYPE_UNDERLINE
                    else -> PDFAnnotation.TYPE_STRIKE_OUT
                },
            ).apply {
                // Two corners for every line of text
                setQuadPoints(points.chunked(2).map { (from, to) -> Quad(Rect(from.x, from.y, to.x, to.y)) }.toTypedArray())
                update()
            }
            "rectangle", "ellipse" -> create(
                if (kind == "rectangle") PDFAnnotation.TYPE_SQUARE else PDFAnnotation.TYPE_CIRCLE,
            ).apply {
                if (mark["isFilled"] == true) setInteriorColor(color)
                setBorderWidth(line)
                setRect(box().apply { inset(-line / 2, -line / 2) })
                update()
            }
            "line", "arrow" -> create(PDFAnnotation.TYPE_LINE).apply {
                setBorderWidth(line)
                setLine(points[0], points[1])
                if (kind == "arrow") {
                    setLineEndingStyles(PDFAnnotation.LINE_ENDING_NONE, PDFAnnotation.LINE_ENDING_OPEN_ARROW)
                }
                update()
            }
            else -> throw IllegalArgumentException("$kind")
        }
    }

    // Safety

    /** Takes out what is under the marked places, and paints them. It cannot be brought back. */
    private fun redact(a: Arguments) = edit(a, "$SAVE,sanitize") { document ->
        val areas = (a["areas"] as DoubleArray).toList().chunked(5).groupBy { it[0].toInt() }
        for ((index, places) in areas) page(document, index) { page ->
            for (place in places) {
                page.createAnnotation(PDFAnnotation.TYPE_REDACT).apply {
                    setRect(placeOn(page, place.drop(1).map { it.toFloat() }))
                    update()
                }
            }
            page.applyRedactions(
                true, PDFPage.REDACT_IMAGE_PIXELS, PDFPage.REDACT_LINE_ART_REMOVE_IF_TOUCHED,
                PDFPage.REDACT_TEXT_REMOVE,
            )
        }
        // The words may also be in here.
        document.trailer.delete("Info")
        document.trailer.get("Root").delete("Metadata")
    }

    private fun protect(a: Arguments) {
        val permissions = (a["permissions"] as Number).toInt()
        edit(
            a,
            "$SAVE,encrypt=aes-256,user-password=${quoted(a["userPassword"])}," +
                "owner-password=${quoted(a["ownerPassword"])},permissions=$permissions",
        ) {}
    }

    private fun quoted(value: Any?) = "\"${(value as String).replace("\"", "\"\"")}\""

    private fun unprotect(a: Arguments) = edit(a, "$SAVE,decrypt") {}
}
