package io.github.aaudraa.keykey.autofill

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CardFillTest {
    private val listType = 3
    private val dateType = 4

    private val card = CardValues(
        number = "4111111111111111",
        cardholder = "DENEME KİŞİ YILMAZ",
        expMonth = 12,
        expYear = 2028,
        securityCode = "123",
    )

    /** Her alanın türü verilir; sınıflandırıcıdan bağımsız sınanır. */
    private fun fill(vararg fields: Pair<FieldKind, FieldInfo>, values: CardValues = card): Map<Int, FillValue> {
        val kinds = mutableMapOf<FieldKind, MutableList<Int>>()
        fields.forEachIndexed { index, (kind, _) -> kinds.getOrPut(kind) { mutableListOf() }.add(index) }
        return CardFill.values(fields.map { it.second }, ParsedForm(kinds), values)
    }

    private fun one(kind: FieldKind, field: FieldInfo = FieldInfo(), values: CardValues = card): FillValue? =
        fill(kind to field, values = values)[0]

    private fun text(value: String) = FillValue.Text(value)

    @Test
    fun numaraYalnızRakam() {
        assertEquals(text("4111111111111111"), one(FieldKind.CARD_NUMBER))
    }

    @Test
    fun bölünmüşNumara() {
        val box = FieldInfo(maxLength = 4)
        val split = fill(
            FieldKind.CARD_NUMBER to box,
            FieldKind.CARD_NUMBER to box,
            FieldKind.CARD_NUMBER to box,
            FieldKind.CARD_NUMBER to box,
        )
        assertEquals(listOf("4111", "1111", "1111", "1111").map(::text), (0..3).map { split[it] })

        val unknown = fill(FieldKind.CARD_NUMBER to box, FieldKind.CARD_NUMBER to FieldInfo())
        assertEquals(text("4111111111111111"), unknown[0])
        assertFalse(unknown.containsKey(1))
    }

    @Test
    fun adVeSoyad() {
        val split = fill(
            FieldKind.CARD_HOLDER_GIVEN to FieldInfo(),
            FieldKind.CARD_HOLDER_FAMILY to FieldInfo(),
        )
        assertEquals(text("DENEME KİŞİ"), split[0])
        assertEquals(text("YILMAZ"), split[1])
        assertEquals(text("DENEME KİŞİ YILMAZ"), one(FieldKind.CARD_HOLDER))

        val single = fill(
            FieldKind.CARD_HOLDER_GIVEN to FieldInfo(),
            FieldKind.CARD_HOLDER_FAMILY to FieldInfo(),
            values = card.copy(cardholder = " DENEME "),
        )
        assertEquals(text("DENEME"), single[0])
        assertFalse(single.containsKey(1))
    }

    @Test
    fun tekKutuSonKullanma() {
        assertEquals(text("12/28"), one(FieldKind.CARD_EXPIRY))
        assertEquals(text("12/2028"), one(FieldKind.CARD_EXPIRY, FieldInfo(hint = "AA/YYYY")))
        assertEquals(text("1228"), one(FieldKind.CARD_EXPIRY, FieldInfo(maxLength = 4)))
        assertEquals(text("122028"), one(FieldKind.CARD_EXPIRY, FieldInfo(maxLength = 6)))
        assertEquals(text("12/2028"), one(FieldKind.CARD_EXPIRY, FieldInfo(maxLength = 7)))
        assertEquals(text("12/28"), one(FieldKind.CARD_EXPIRY, FieldInfo(maxLength = 5, hint = "AA/YYYY")))
        assertEquals(text("12-28"), one(FieldKind.CARD_EXPIRY, FieldInfo(hint = "MM-YY")))
        assertEquals(text("12/28"), one(FieldKind.CARD_EXPIRY, FieldInfo(hint = "MM / YY")))
        assertEquals(text("12.28"), one(FieldKind.CARD_EXPIRY, FieldInfo(hint = "AA.YY")))
        assertEquals(
            text("12/2028"),
            one(
                FieldKind.CARD_EXPIRY,
                FieldInfo(htmlTag = "input", htmlAttributes = mapOf("computed-autofill-hints" to "CREDIT_CARD_EXP_DATE_4_DIGIT_YEAR")),
            ),
        )
        assertEquals(
            text("12/28"),
            one(
                FieldKind.CARD_EXPIRY,
                FieldInfo(
                    htmlTag = "input",
                    htmlAttributes = mapOf(
                        "computed-autofill-hints" to "CREDIT_CARD_EXP_DATE_2_DIGIT_YEAR",
                        "maxlength" to "7",
                    ),
                    maxLength = 7,
                ),
            ),
        )
        assertEquals(text("03/28"), one(FieldKind.CARD_EXPIRY, values = card.copy(expMonth = 3)))
    }

    @Test
    fun ayrıAyVeYılMetin() {
        assertEquals(text("03"), one(FieldKind.CARD_EXP_MONTH, values = card.copy(expMonth = 3)))
        assertEquals(text("2028"), one(FieldKind.CARD_EXP_YEAR))
        assertEquals(text("28"), one(FieldKind.CARD_EXP_YEAR, FieldInfo(maxLength = 2)))
        assertEquals(text("28"), one(FieldKind.CARD_EXP_YEAR, FieldInfo(hint = "YY")))
        assertEquals(text("2028"), one(FieldKind.CARD_EXP_YEAR, FieldInfo(hint = "YYYY")))
        assertEquals(
            text("28"),
            one(
                FieldKind.CARD_EXP_YEAR,
                FieldInfo(htmlTag = "input", htmlAttributes = mapOf("ua-autofill-hints" to "CREDIT_CARD_EXP_2_DIGIT_YEAR")),
            ),
        )
    }

    private fun list(vararg options: String) = FieldInfo(autofillType = listType, options = options.toList())

    @Test
    fun ayListeleri() {
        val numbers = listOf("Ay") + (1..12).map { "%02d".format(it) }
        assertEquals(FillValue.ListIndex(12), one(FieldKind.CARD_EXP_MONTH, list(*numbers.toTypedArray())))
        val plain = (1..12).map { "$it" }
        assertEquals(FillValue.ListIndex(11), one(FieldKind.CARD_EXP_MONTH, list(*plain.toTypedArray())))

        val turkish = arrayOf(
            "Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
            "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık",
        )
        assertEquals(FillValue.ListIndex(1), one(FieldKind.CARD_EXP_MONTH, list(*turkish), card.copy(expMonth = 2)))
        assertEquals(FillValue.ListIndex(7), one(FieldKind.CARD_EXP_MONTH, list(*turkish), card.copy(expMonth = 8)))
        val upper = turkish.map { it.uppercase(java.util.Locale.forLanguageTag("tr")) }.toTypedArray()
        assertEquals(FillValue.ListIndex(3), one(FieldKind.CARD_EXP_MONTH, list(*upper), card.copy(expMonth = 4)))
        assertEquals(FillValue.ListIndex(4), one(FieldKind.CARD_EXP_MONTH, list(*upper), card.copy(expMonth = 5)))
        val short = arrayOf("OCA", "ŞUB", "MAR", "NİS", "MAY", "HAZ", "TEM", "AĞU", "EYL", "EKİ", "KAS", "ARA")
        assertEquals(FillValue.ListIndex(1), one(FieldKind.CARD_EXP_MONTH, list(*short), card.copy(expMonth = 2)))
        assertEquals(FillValue.ListIndex(8), one(FieldKind.CARD_EXP_MONTH, list(*short), card.copy(expMonth = 9)))
        val labelled = (1..12).map { "%02d - %s".format(it, turkish[it - 1]) }.toTypedArray()
        assertEquals(FillValue.ListIndex(11), one(FieldKind.CARD_EXP_MONTH, list(*labelled)))
        val english = arrayOf("Month", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec")
        assertEquals(FillValue.ListIndex(9), one(FieldKind.CARD_EXP_MONTH, list(*english), card.copy(expMonth = 9)))
        assertEquals(FillValue.ListIndex(4), one(FieldKind.CARD_EXP_MONTH, list(*english), card.copy(expMonth = 4)))
        val englishFull = arrayOf("January", "February", "March", "April")
        assertEquals(FillValue.ListIndex(3), one(FieldKind.CARD_EXP_MONTH, list(*englishFull), card.copy(expMonth = 4)))

        assertFalse(fill(FieldKind.CARD_EXP_MONTH to list("Ay", "Seçiniz")).containsKey(0))
    }

    @Test
    fun yılListeleri() {
        assertEquals(FillValue.ListIndex(2), one(FieldKind.CARD_EXP_YEAR, list("Yıl", "2027", "2028")))
        assertEquals(FillValue.ListIndex(1), one(FieldKind.CARD_EXP_YEAR, list("27", "28")))
        assertFalse(fill(FieldKind.CARD_EXP_YEAR to list("2026", "2027")).containsKey(0))
    }

    @Test
    fun tarihAlanı() {
        val millis = java.time.ZonedDateTime.of(2028, 12, 1, 12, 0, 0, 0, java.time.ZoneOffset.UTC)
            .toInstant().toEpochMilli()
        assertEquals(FillValue.Date(millis), one(FieldKind.CARD_EXPIRY, FieldInfo(autofillType = dateType)))
        assertEquals(FillValue.Date(millis), one(FieldKind.CARD_EXP_MONTH, FieldInfo(autofillType = dateType)))
    }

    @Test
    fun eksikDeğerler() {
        val noExpiry = fill(
            FieldKind.CARD_NUMBER to FieldInfo(),
            FieldKind.CARD_EXPIRY to FieldInfo(),
            FieldKind.CARD_EXP_MONTH to FieldInfo(),
            FieldKind.CARD_EXP_YEAR to FieldInfo(),
            values = card.copy(expMonth = null, expYear = null),
        )
        assertEquals(setOf(0), noExpiry.keys)

        val noCode = fill(
            FieldKind.CARD_NUMBER to FieldInfo(),
            FieldKind.CARD_SECURITY_CODE to FieldInfo(),
            values = card.copy(securityCode = ""),
        )
        assertEquals(setOf(0), noCode.keys)

        val empty = CardValues(number = "", cardholder = "", expMonth = null, expYear = null, securityCode = "")
        assertTrue(
            fill(
                FieldKind.CARD_NUMBER to FieldInfo(),
                FieldKind.CARD_HOLDER to FieldInfo(),
                FieldKind.CARD_SECURITY_CODE to FieldInfo(),
                values = empty,
            ).isEmpty(),
        )
    }

    @Test
    fun güvenlikKoduVePinAlanı() {
        val values = fill(FieldKind.CARD_SECURITY_CODE to FieldInfo(), FieldKind.CARD_PIN to FieldInfo())
        assertEquals(text("123"), values[0])
        assertFalse(values.containsKey(1))
    }

    @Test
    fun değerlerMetneGirmiyor() {
        val shown = card.toString()
        assertFalse(shown.contains("4111"))
        assertFalse(shown.contains("123"))
        assertFalse(shown.contains("DENEME"))
        assertFalse(FillValue.Text("4111111111111111").toString().contains("4111"))
    }

    @Test
    fun hedefDoğrulamaYalnızAdsızGenişAlanlarıKabulEder() {
        val form = ParsedForm(
            fields = mapOf(FieldKind.CARD_SECURITY_CODE to listOf(3)),
            unlabeledWide = listOf(0, 1, 2),
        )

        assertEquals(0, CardFill.resolveTarget(form, 0))
        assertEquals(2, CardFill.resolveTarget(form, 2))
        assertEquals(null, CardFill.resolveTarget(form, 3))
        assertEquals(null, CardFill.resolveTarget(form, 99))
        assertEquals(null, CardFill.resolveTarget(form, null))
    }

    @Test
    fun niyetHedefiDoğrulanamazsaİstekReddedilir() {
        val form = ParsedForm(
            fields = mapOf(FieldKind.CARD_SECURITY_CODE to listOf(3)),
            unlabeledWide = listOf(0, 1, 2),
        )

        // Yok: bugünkü hedefsiz davranış.
        assertEquals(CardTarget.Untargeted, CardFill.resolveTargetIdentifier(form, null))
        // Geçerli: listede var.
        assertEquals(CardTarget.WideField(0), CardFill.resolveTargetIdentifier(form, "0"))
        assertEquals(CardTarget.WideField(2), CardFill.resolveTargetIdentifier(form, "2"))
        // Sayı değil: reddedilir.
        assertEquals(CardTarget.Invalid, CardFill.resolveTargetIdentifier(form, "abc"))
        assertEquals(CardTarget.Invalid, CardFill.resolveTargetIdentifier(form, ""))
        // Listede değil: reddedilir.
        assertEquals(CardTarget.Invalid, CardFill.resolveTargetIdentifier(form, "3"))
        assertEquals(CardTarget.Invalid, CardFill.resolveTargetIdentifier(form, "99"))

        // Adsız geniş kutusu olmayan normal kart formunda da geçersiz identifier reddedilir.
        val labeled = ParsedForm(fields = mapOf(FieldKind.CARD_NUMBER to listOf(0)))
        assertEquals(CardTarget.Untargeted, CardFill.resolveTargetIdentifier(labeled, null))
        assertEquals(CardTarget.Invalid, CardFill.resolveTargetIdentifier(labeled, "0"))
    }

    @Test
    fun hedefliDoldurmaYalnızHedefVeCvvDoldurur() {
        val editText = "android.widget.EditText"
        val fields = listOf(
            FieldInfo(left = 42, top = 289, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 478, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 667, width = 996, height = 168, className = editText),
            FieldInfo(left = 734, top = 856, width = 304, height = 168, className = editText, inputType = 0x81),
            FieldInfo(left = 388, top = 856, width = 304, height = 168, className = editText),
            FieldInfo(left = 42, top = 856, width = 304, height = 168, className = editText),
        )
        val form = FormParser.parse(fields)

        val asNumber = CardFill.values(fields, form, card, targetField = 2, targetKind = FieldKind.CARD_NUMBER)
        assertEquals(
            mapOf(
                2 to text("4111111111111111"),
                3 to text("123"),
                4 to text("2028"),
                5 to text("12"),
            ),
            asNumber,
        )
        assertFalse(asNumber.containsKey(0))
        assertFalse(asNumber.containsKey(1))

        val asHolder = CardFill.values(fields, form, card, targetField = 1, targetKind = FieldKind.CARD_HOLDER)
        assertEquals(
            mapOf(
                1 to text("DENEME KİŞİ YILMAZ"),
                3 to text("123"),
                4 to text("2028"),
                5 to text("12"),
            ),
            asHolder,
        )
        assertFalse(asHolder.containsKey(0))
        assertFalse(asHolder.containsKey(2))

        // Hedefli istekte seçim yoksa hiçbir şey doldurulmaz.
        assertTrue(CardFill.values(fields, form, card, targetField = 2, targetKind = null).isEmpty())
        // Hedef unlabeledWide dışındaysa hiçbir şey doldurulmaz.
        assertTrue(CardFill.values(fields, form, card, targetField = 3, targetKind = FieldKind.CARD_NUMBER).isEmpty())

        // Hedefsiz istek (CVV'den başlatılan): yalnızca CVV ve yazılabilir son kullanma.
        val untargeted = CardFill.values(fields, form, card)
        assertEquals(
            mapOf(
                3 to text("123"),
                4 to text("2028"),
                5 to text("12"),
            ),
            untargeted,
        )
    }

    @Test
    fun ikiGenişKutuTekSeferdeDolarÜçüncüyeDokunulmaz() {
        val editText = "android.widget.EditText"
        val fields = listOf(
            FieldInfo(left = 42, top = 289, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 478, width = 996, height = 168, className = editText),
            FieldInfo(left = 42, top = 667, width = 996, height = 168, className = editText),
            FieldInfo(left = 734, top = 856, width = 304, height = 168, className = editText, inputType = 0x81),
            FieldInfo(left = 388, top = 856, width = 304, height = 168, className = editText),
            FieldInfo(left = 42, top = 856, width = 304, height = 168, className = editText),
        )
        val form = FormParser.parse(fields)

        // Numara + öteki kutuya kart sahibi; 0. kutuya dokunulmaz.
        val numberAndHolder = CardFill.values(
            fields,
            form,
            card,
            targetField = 2,
            targetKind = FieldKind.CARD_NUMBER,
            otherField = 1,
        )
        assertEquals(
            mapOf(
                1 to text("DENEME KİŞİ YILMAZ"),
                2 to text("4111111111111111"),
                3 to text("123"),
                4 to text("2028"),
                5 to text("12"),
            ),
            numberAndHolder,
        )
        assertFalse(numberAndHolder.containsKey(0))

        // Kart sahibi + öteki kutuya numara; 0. kutuya dokunulmaz.
        val holderAndNumber = CardFill.values(
            fields,
            form,
            card,
            targetField = 1,
            targetKind = FieldKind.CARD_HOLDER,
            otherField = 2,
        )
        assertEquals(
            mapOf(
                1 to text("DENEME KİŞİ YILMAZ"),
                2 to text("4111111111111111"),
                3 to text("123"),
                4 to text("2028"),
                5 to text("12"),
            ),
            holderAndNumber,
        )
        assertFalse(holderAndNumber.containsKey(0))

        // otherField null ise yalnızca hedef kutu + CVV/son kullanma dolar.
        val onlyTarget = CardFill.values(
            fields,
            form,
            card,
            targetField = 2,
            targetKind = FieldKind.CARD_NUMBER,
            otherField = null,
        )
        assertEquals(
            mapOf(
                2 to text("4111111111111111"),
                3 to text("123"),
                4 to text("2028"),
                5 to text("12"),
            ),
            onlyTarget,
        )
        assertFalse(onlyTarget.containsKey(0))
        assertFalse(onlyTarget.containsKey(1))

        // Hedefle aynı ya da geçersiz otherField verilirse hiçbir şey doldurulmaz.
        assertTrue(
            CardFill.values(
                fields,
                form,
                card,
                targetField = 2,
                targetKind = FieldKind.CARD_NUMBER,
                otherField = 2,
            ).isEmpty(),
        )
        assertTrue(
            CardFill.values(
                fields,
                form,
                card,
                targetField = 2,
                targetKind = FieldKind.CARD_NUMBER,
                otherField = 3,
            ).isEmpty(),
        )
        assertTrue(
            CardFill.values(
                fields,
                form,
                card,
                targetField = 2,
                targetKind = FieldKind.CARD_NUMBER,
                otherField = -1,
            ).isEmpty(),
        )
        assertTrue(
            CardFill.values(
                fields,
                form,
                card,
                targetField = 2,
                targetKind = FieldKind.CARD_NUMBER,
                otherField = 99,
            ).isEmpty(),
        )

        // Hedefsiz istekte otherField gelirse yok sayılır; CVV ve son kullanma dolar.
        val untargetedWithOther = CardFill.values(fields, form, card, otherField = 1)
        assertEquals(
            mapOf(
                3 to text("123"),
                4 to text("2028"),
                5 to text("12"),
            ),
            untargetedWithOther,
        )
    }

    @Test
    fun ötekiGenişKutuSırasıGörselSıradanÇevrilirVeDoğrulanır() {
        // Yapıdaki dizin sırası ekrandaki yukarıdan aşağıya sıradan farklı.
        val form = ParsedForm(
            fields = mapOf(FieldKind.CARD_SECURITY_CODE to listOf(3)),
            unlabeledWide = listOf(2, 0, 1),
        )

        assertEquals(0, CardFill.widePositionOf(form, 2))
        assertEquals(1, CardFill.widePositionOf(form, 0))
        assertEquals(2, CardFill.widePositionOf(form, 1))
        assertEquals(null, CardFill.widePositionOf(form, 3))

        // null: öteki kutu seçilmedi.
        assertEquals(CardOtherTarget.None, CardFill.resolveOtherWidePosition(form, targetField = 0, position = null))
        // Geçerli görsel sıra (0 -> alan 2, 2 -> alan 1).
        assertEquals(
            CardOtherTarget.WideField(2),
            CardFill.resolveOtherWidePosition(form, targetField = 0, position = 0L),
        )
        assertEquals(
            CardOtherTarget.WideField(1),
            CardFill.resolveOtherWidePosition(form, targetField = 0, position = 2L),
        )
        // Hedefle aynı kutu (sıra 1 -> alan 0): geçersiz.
        assertEquals(CardOtherTarget.Invalid, CardFill.resolveOtherWidePosition(form, targetField = 0, position = 1L))
        // Sınır dışı ve taşan değerler: geçersiz.
        assertEquals(CardOtherTarget.Invalid, CardFill.resolveOtherWidePosition(form, targetField = 0, position = -1L))
        assertEquals(CardOtherTarget.Invalid, CardFill.resolveOtherWidePosition(form, targetField = 0, position = 3L))
        assertEquals(
            CardOtherTarget.Invalid,
            CardFill.resolveOtherWidePosition(form, targetField = 0, position = Int.MAX_VALUE.toLong() + 1L),
        )
        // Hedef unlabeledWide dışındaysa geçersiz.
        assertEquals(CardOtherTarget.Invalid, CardFill.resolveOtherWidePosition(form, targetField = 3, position = 0L))
    }
}
