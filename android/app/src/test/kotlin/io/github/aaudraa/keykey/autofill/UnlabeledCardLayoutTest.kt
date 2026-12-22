package io.github.aaudraa.keykey.autofill

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class UnlabeledCardLayoutTest {
    private val text = 0x1
    private val textUri = 0x1 or 0x10
    private val textEmail = 0x1 or 0x20
    private val textWebEmail = 0x1 or 0xd0
    private val textPassword = 0x1 or 0x80
    private val numberPassword = 0x2 or 0x10
    private val phone = 0x3
    private val editText = "android.widget.EditText"

    /** Ölçülen Migros kart ekleme ekranı, sisteme bildirdiği yapı sırasıyla. */
    private fun migrosFields(): List<FieldInfo> = listOf(
        FieldInfo(left = 42, top = 289, width = 996, height = 168, className = editText, inputType = 0),
        FieldInfo(left = 42, top = 478, width = 996, height = 168, className = editText, inputType = 0),
        FieldInfo(left = 42, top = 667, width = 996, height = 168, className = editText, inputType = 0),
        FieldInfo(left = 734, top = 856, width = 304, height = 168, className = editText, inputType = textPassword),
        FieldInfo(left = 388, top = 856, width = 304, height = 168, className = null, inputType = 0),
        FieldInfo(left = 42, top = 856, width = 304, height = 168, className = null, inputType = 0),
    )

    @Test
    fun ölçülenMigrosFormuTanınıyor() {
        val result = UnlabeledCardLayout.detect(migrosFields())

        assertEquals(
            UnlabeledCardLayout.Result(
                securityCode = 3,
                month = null,
                year = null,
                expiry = null,
                wide = listOf(0, 1, 2),
                group = 0,
            ),
            result,
        )
    }

    @Test
    fun genişAlanlarYukarıdanAşağıyaSıralanıyor() {
        val shuffled = listOf(
            FieldInfo(left = 42, top = 667, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 289, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 478, width = 996, height = 168, className = editText),
            FieldInfo(left = 734, top = 856, width = 304, height = 168, className = editText, inputType = textPassword),
            FieldInfo(left = 388, top = 856, width = 304, height = 168, className = null),
            FieldInfo(left = 42, top = 856, width = 304, height = 168, className = null),
        )

        val result = UnlabeledCardLayout.detect(shuffled)
        assertEquals(listOf(1, 2, 0), result?.wide)
    }

    @Test
    fun tekGenişAlanTanınıyor() {
        val fields = listOf(
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 600, width = 304, height = 168, className = editText),
            FieldInfo(left = 388, top = 600, width = 304, height = 168, className = editText),
            FieldInfo(left = 734, top = 600, width = 304, height = 168, className = editText, inputType = numberPassword),
        )

        assertEquals(
            UnlabeledCardLayout.Result(
                securityCode = 3,
                month = 1,
                year = 2,
                expiry = null,
                wide = listOf(0),
                group = 0,
            ),
            UnlabeledCardLayout.detect(fields),
        )
    }

    @Test
    fun ikiliSatırTanınıyor() {
        val writable = listOf(
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 600, width = 477, height = 168, className = editText),
            FieldInfo(left = 561, top = 600, width = 477, height = 168, className = editText, inputType = numberPassword),
        )
        assertEquals(
            UnlabeledCardLayout.Result(
                securityCode = 2,
                month = null,
                year = null,
                expiry = 1,
                wide = listOf(0),
                group = 0,
            ),
            UnlabeledCardLayout.detect(writable),
        )

        val readOnlyExpiry = listOf(
            writable[0],
            writable[1].copy(className = null),
            writable[2],
        )
        assertEquals(
            UnlabeledCardLayout.Result(
                securityCode = 2,
                month = null,
                year = null,
                expiry = null,
                wide = listOf(0),
                group = 0,
            ),
            UnlabeledCardLayout.detect(readOnlyExpiry),
        )
    }

    @Test
    fun yazılabilirAyVeYılTanınıyor() {
        val fields = migrosFields().toMutableList()
        fields[4] = fields[4].copy(className = "androidx.appcompat.widget.AppCompatEditText")
        fields[5] = fields[5].copy(className = editText)

        val result = UnlabeledCardLayout.detect(fields)
        assertEquals(5, result?.month)
        assertEquals(4, result?.year)
        assertEquals(3, result?.securityCode)
    }

    @Test
    fun sisteminPasswordAutoIpucuEngelDeğil() {
        val fields = migrosFields().toMutableList()
        fields[3] = fields[3].copy(autofillHints = listOf("passwordAuto"))

        assertEquals(3, UnlabeledCardLayout.detect(fields)?.securityCode)
    }

    @Test
    fun alttaOnayKutusuVeGörünmeyenAlanEngelDeğil() {
        val fields = migrosFields() + listOf(
            // "Kartı kaydet" onay kutusu (AUTOFILL_TYPE_TOGGLE = 2).
            FieldInfo(
                left = 42,
                top = 1100,
                width = 996,
                height = 100,
                autofillType = 2,
                hint = "Kartı kaydet",
            ),
            // Görünmeyen bir metin alanı.
            FieldInfo(
                left = 42,
                top = 1250,
                width = 996,
                height = 100,
                isVisible = false,
                hint = "gizli",
            ),
        )

        assertEquals(3, UnlabeledCardLayout.detect(fields)?.securityCode)
    }

    @Test
    fun dörtGenişAlanTanınırBeşTanınmaz() {
        val base = listOf(
            FieldInfo(left = 42, top = 100, width = 996, height = 100, className = editText),
            FieldInfo(left = 42, top = 220, width = 996, height = 100, className = editText),
            FieldInfo(left = 42, top = 340, width = 996, height = 100, className = editText),
            FieldInfo(left = 42, top = 460, width = 996, height = 100, className = editText),
            FieldInfo(left = 42, top = 600, width = 477, height = 100, className = editText),
            FieldInfo(left = 561, top = 600, width = 477, height = 100, className = editText, inputType = textPassword),
        )
        assertEquals(listOf(0, 1, 2, 3), UnlabeledCardLayout.detect(base)?.wide)

        val five = listOf(
            FieldInfo(left = 42, top = 10, width = 996, height = 80, className = editText),
        ) + base
        assertNull(UnlabeledCardLayout.detect(five))
    }

    @Test
    fun altAltaAdsızEpostaVeParolaTanınmıyor() {
        val fields = listOf(
            FieldInfo(left = 42, top = 200, width = 996, height = 168, className = editText, inputType = text),
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(fields))
    }

    @Test
    fun adSoyadYanYanaEpostaVeParolaTanınmıyor() {
        val fields = listOf(
            FieldInfo(left = 42, top = 200, width = 477, height = 168, className = editText, inputType = text),
            FieldInfo(left = 561, top = 200, width = 477, height = 168, className = editText, inputType = text),
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = editText, inputType = text),
            FieldInfo(left = 42, top = 600, width = 996, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(fields))
    }

    @Test
    fun parolaVeParolaTekrarYanYanaTanınmıyor() {
        val fields = listOf(
            FieldInfo(left = 42, top = 200, width = 996, height = 168, className = editText, inputType = text),
            FieldInfo(left = 42, top = 400, width = 477, height = 168, className = editText, inputType = textPassword),
            FieldInfo(left = 561, top = 400, width = 477, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(fields))
    }

    @Test
    fun yanYanaKullanıcıAdıVeParolaÜstteAlanYoksaTanınmıyor() {
        val fields = listOf(
            FieldInfo(left = 42, top = 400, width = 477, height = 168, className = editText, inputType = text),
            FieldInfo(left = 561, top = 400, width = 477, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(fields))
    }

    @Test
    fun herhangiBirAlandaAdBilgisiVarsaTanınmıyor() {
        val withHint = migrosFields().toMutableList()
        withHint[0] = withHint[0].copy(hint = "Kart İsmi")
        assertNull(UnlabeledCardLayout.detect(withHint))

        val withId = migrosFields().toMutableList()
        withId[2] = withId[2].copy(idEntry = "card_box")
        assertNull(UnlabeledCardLayout.detect(withId))

        val withAutofillHint = migrosFields().toMutableList()
        withAutofillHint[3] = withAutofillHint[3].copy(autofillHints = listOf("password"))
        assertNull(UnlabeledCardLayout.detect(withAutofillHint))

        val withOffHint = migrosFields().toMutableList()
        withOffHint[1] = withOffHint[1].copy(autofillHints = listOf("off"))
        assertNull(UnlabeledCardLayout.detect(withOffHint))
    }

    @Test
    fun htmlAlanlarıTanınmıyor() {
        val fields = migrosFields().map { it.copy(htmlTag = "input") }
        assertNull(UnlabeledCardLayout.detect(fields))
    }

    @Test
    fun satırınAltındaMetinAlanıVarsaTanınmıyor() {
        val fields = migrosFields() + FieldInfo(
            left = 42,
            top = 1060,
            width = 996,
            height = 168,
            className = editText,
        )
        assertNull(UnlabeledCardLayout.detect(fields))
    }

    @Test
    fun boyutsuzAlanVarsaTanınmıyor() {
        val zeroWidth = migrosFields().toMutableList()
        zeroWidth[5] = zeroWidth[5].copy(width = 0)
        assertNull(UnlabeledCardLayout.detect(zeroWidth))

        val zeroHeight = migrosFields().toMutableList()
        zeroHeight[0] = zeroHeight[0].copy(height = 0)
        assertNull(UnlabeledCardLayout.detect(zeroHeight))
    }

    @Test
    fun farklıGruptakiAlanlarBirleştirilmiyor() {
        val fields = migrosFields().mapIndexed { index, field ->
            field.copy(group = if (index < 3) 1 else 2)
        }
        assertNull(UnlabeledCardLayout.detect(fields))
    }

    @Test
    fun gizliAlanEnSağdaDeğilseTanınmıyor() {
        val fields = listOf(
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 600, width = 477, height = 168, className = editText, inputType = textPassword),
            FieldInfo(left = 561, top = 600, width = 477, height = 168, className = editText),
        )
        assertNull(UnlabeledCardLayout.detect(fields))
    }

    @Test
    fun oranlarVeHizaUymuyorsaTanınmıyor() {
        // Satırdaki alanların genişliği fazla farklı (500 / 300 > 1.6).
        val unevenRow = listOf(
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 600, width = 500, height = 168, className = editText),
            FieldInfo(left = 580, top = 600, width = 300, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(unevenRow))

        // Üstteki alan yeterince geniş değil (600 / 477 < 1.6).
        val narrowAbove = listOf(
            FieldInfo(left = 42, top = 400, width = 600, height = 168, className = editText),
            FieldInfo(left = 42, top = 600, width = 477, height = 168, className = editText),
            FieldInfo(left = 561, top = 600, width = 477, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(narrowAbove))

        // Üstteki alan aynı sol kenardan başlamıyor.
        val shiftedAbove = listOf(
            FieldInfo(left = 180, top = 400, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 600, width = 304, height = 168, className = editText),
            FieldInfo(left = 388, top = 600, width = 304, height = 168, className = editText),
            FieldInfo(left = 734, top = 600, width = 304, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(shiftedAbove))

        // Üstte aynı satırda iki alan var.
        val pairedAbove = listOf(
            FieldInfo(left = 42, top = 400, width = 500, height = 168, className = editText),
            FieldInfo(left = 560, top = 400, width = 500, height = 168, className = editText),
            FieldInfo(left = 42, top = 600, width = 304, height = 168, className = editText),
            FieldInfo(left = 388, top = 600, width = 304, height = 168, className = editText),
            FieldInfo(left = 734, top = 600, width = 304, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(pairedAbove))
    }

    @Test
    fun girişKanıtıTaşıyanKutuVarsaTanınmıyor() {
        // Geniş "ad" + [e-posta | parola] satırı.
        val emailInRow = listOf(
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = editText, inputType = text),
            FieldInfo(left = 42, top = 600, width = 477, height = 168, className = editText, inputType = textEmail),
            FieldInfo(left = 561, top = 600, width = 477, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(emailInRow))

        val webEmailInRow = emailInRow.toMutableList()
        webEmailInRow[1] = webEmailInRow[1].copy(inputType = textWebEmail)
        assertNull(UnlabeledCardLayout.detect(webEmailInRow))

        // Geniş e-posta + [düz | parola] satırı.
        val emailAbove = listOf(
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = editText, inputType = textEmail),
            FieldInfo(left = 42, top = 600, width = 477, height = 168, className = editText, inputType = text),
            FieldInfo(left = 561, top = 600, width = 477, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(emailAbove))

        val webEmailAbove = emailAbove.toMutableList()
        webEmailAbove[0] = webEmailAbove[0].copy(inputType = textWebEmail)
        assertNull(UnlabeledCardLayout.detect(webEmailAbove))

        // FieldClassifier tahmini (OTP / NEW_PASSWORD) olan gizli olmayan kutu.
        val otpInRow = listOf(
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = editText, inputType = text),
            FieldInfo(
                left = 42,
                top = 600,
                width = 477,
                height = 168,
                className = editText,
                inputType = text,
                htmlAttributes = mapOf("autocomplete" to "one-time-code"),
            ),
            FieldInfo(left = 561, top = 600, width = 477, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(otpInRow))

        val newPasswordAbove = listOf(
            FieldInfo(
                left = 42,
                top = 400,
                width = 996,
                height = 168,
                className = editText,
                inputType = text,
                htmlAttributes = mapOf("autocomplete" to "new-password"),
            ),
            FieldInfo(left = 42, top = 600, width = 477, height = 168, className = editText, inputType = text),
            FieldInfo(left = 561, top = 600, width = 477, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(newPasswordAbove))
    }

    @Test
    fun uriReddedilirTelefonTürüReddedilmez() {
        val withUriAbove = migrosFields().toMutableList()
        withUriAbove[0] = withUriAbove[0].copy(inputType = textUri)
        assertNull(UnlabeledCardLayout.detect(withUriAbove))

        val withUriInRow = listOf(
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 600, width = 477, height = 168, className = editText, inputType = textUri),
            FieldInfo(left = 561, top = 600, width = 477, height = 168, className = editText, inputType = numberPassword),
        )
        assertNull(UnlabeledCardLayout.detect(withUriInRow))

        // TYPE_CLASS_PHONE kart numarası için kullanılabiliyor; tanınmaya devam etmeli.
        val withPhoneNumber = migrosFields().toMutableList()
        withPhoneNumber[0] = withPhoneNumber[0].copy(inputType = phone)
        assertEquals(3, UnlabeledCardLayout.detect(withPhoneNumber)?.securityCode)
    }

    @Test
    fun altAltaÜçAlanlıAdsızGirişKayıtFormuTanınmıyor() {
        val fields = listOf(
            FieldInfo(left = 42, top = 200, width = 996, height = 168, className = editText, inputType = text),
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = editText, inputType = text),
            FieldInfo(left = 42, top = 600, width = 996, height = 168, className = editText, inputType = textPassword),
        )
        assertNull(UnlabeledCardLayout.detect(fields))
    }
}
