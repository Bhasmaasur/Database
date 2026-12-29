package app.database.vault

import app.database.vault.RefreshRate.Mode
import org.junit.Assert.assertEquals
import org.junit.Test

class RefreshRateTest {
    private fun screen(vararg rates: Float) =
        rates.mapIndexed { i, rate -> Mode(i + 1, 1220, 2712, rate) }

    private fun chosen(modes: List<Mode>, current: Mode = modes.first()) =
        RefreshRate.choose(modes, current).rate

    @Test
    fun `144 where the screen can`() {
        assertEquals(144f, chosen(screen(60f, 90f, 120f, 144f)))
        assertEquals(143.998f, chosen(screen(143.998f, 60f, 120f)))
        assertEquals(144f, chosen(screen(165f, 60f, 144f, 120f)))
    }

    @Test
    fun `not less than 144 where the screen can do more`() =
        assertEquals(165f, chosen(screen(60f, 120f, 165f)))

    @Test
    fun `the fastest of a slower screen`() {
        assertEquals(120f, chosen(screen(60f, 120f, 90f)))
        assertEquals(60f, chosen(screen(60f)))
    }

    @Test
    fun `keeps the number of pixels`() {
        val current = Mode(1, 1440, 3200, 60f)
        val modes = listOf(current, Mode(2, 1080, 2400, 144f), Mode(3, 1440, 3200, 120f))
        assertEquals(120f, chosen(modes, current))
    }

    @Test
    fun `stays where it is if nothing fits`() {
        val current = Mode(1, 1440, 3200, 60f)
        assertEquals(current, RefreshRate.choose(emptyList(), current))
    }

    private fun assertEquals(expected: Float, actual: Float) = assertEquals(expected, actual, .001f)
}
