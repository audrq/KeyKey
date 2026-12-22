package io.github.aaudraa.keykey.autofill

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AutofillCallerTest {
    private val form = "com.android.chrome"

    @Test
    fun çağıranFormunPaketiyleAynıysaGüvenilir() {
        assertTrue(AutofillCaller.trusted("com.android.chrome", form))
    }

    @Test
    fun çağıranFarklıysaGüvenilmez() {
        // Sahte uygulama yapının paketini Chrome yazsa da çağıran kendisidir.
        assertFalse(AutofillCaller.trusted("io.github.aaudraa.kotu", form))
    }

    @Test
    fun çağıranYoksaGüvenilmez() {
        // Sonuç beklenmeden başlatma: olağan doldurma akışında olmaz.
        assertFalse(AutofillCaller.trusted(null, form))
    }

    @Test
    fun boşÇağıranPaketiGüvenilmez() {
        assertFalse(AutofillCaller.trusted("", form))
        // İki taraf da boşsa yine güvenilmez.
        assertFalse(AutofillCaller.trusted("", ""))
    }
}
