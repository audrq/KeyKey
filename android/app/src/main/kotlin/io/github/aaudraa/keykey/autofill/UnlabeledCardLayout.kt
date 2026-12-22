package io.github.aaudraa.keykey.autofill

import kotlin.math.abs

/**
 * Adını ve ipuçlarını sisteme hiç bildirmeyen ödeme formlarını kutuların
 * dizilişinden tanır (ör. Jetpack Compose ile yazılmış bazı kart ekleme
 * ekranları).
 *
 * Kurallar dar tutulmuştur: tek başına gizli kutu ya da alt alta e-posta +
 * parola gibi giriş formları hiçbir zaman eşleşmez. Ayrıntılar
 * `resources/docs/kart-doldurma.md` belgesinin "Adsız kart formu"
 * bölümündedir.
 */
object UnlabeledCardLayout {
    /**
     * Tanınan adsız kart formunun alan sıraları ([fields] dizinleri).
     *
     * [month], [year] ve [expiry] yalnızca yazılabilecek metin kutusuysa
     * (`EditText`) doludur; dışarıdan doldurmayı reddeden açılır kutularda
     * `null` olur. [wide] yukarıdan aşağıya sıralıdır.
     */
    data class Result(
        val securityCode: Int,
        val month: Int? = null,
        val year: Int? = null,
        val expiry: Int? = null,
        val wide: List<Int>,
        val group: Int,
    )

    private const val SYSTEM_PASSWORD_HINT = "passwordAuto"
    private val LOGIN_EVIDENCE_KINDS = setOf(
        FieldKind.USERNAME,
        FieldKind.OTP,
        FieldKind.NEW_PASSWORD,
    )

    /**
     * Aynı sanal görünüm grubundaki görünür, etkin metin alanlarında adsız
     * kart düzeni arar. Koşulların hepsi sağlanmazsa `null`.
     */
    fun detect(fields: List<FieldInfo>): Result? {
        val byGroup = fields.withIndex()
            .filter { (_, field) ->
                field.isVisible && field.isEnabled && field.autofillType == FieldInfo.AUTOFILL_TYPE_TEXT
            }
            .groupBy { it.value.group }

        val matches = byGroup.mapNotNull { (groupId, members) ->
            detectGroup(groupId, members)
        }
        return matches.singleOrNull()
    }

    private fun detectGroup(groupId: Int, members: List<IndexedValue<FieldInfo>>): Result? {
        // En az 1 geniş alan + en az 2 alanlı güvenlik kodu satırı = 3 alan.
        if (members.size < 3) return null
        if (members.any { it.value.htmlTag != null }) return null
        if (members.any { FieldClassifier.isFreeText(it.value) }) return null
        if (members.any { !isUnlabeled(it.value) }) return null
        if (members.any { it.value.width <= 0 || it.value.height <= 0 }) return null

        val secrets = members.filter { FieldClassifier.isPasswordInputType(it.value.inputType) }
        if (secrets.size != 1) return null
        val secret = secrets[0]
        // Gizli olmayan herhangi bir kutu giriş ya da URI kanıtı taşıyorsa
        // (e-posta/URI inputType ya da mevcut sınıflandırıcının giriş tahmini)
        // form adsız kart formu değildir. TYPE_CLASS_PHONE kart numarası için
        // kullanılabildiğinden reddedilmez.
        if (members.any { it.index != secret.index && hasNonCardEvidence(it.value) }) return null

        val row = members.filter { sameRow(it.value, secret.value) }.sortedBy { it.value.left }
        if (row.size !in 2..3) return null
        if (row.last().index != secret.index) return null
        // Satırdaki kutular yatayda birbirinin üstüne binmemeli.
        for (i in 0 until row.lastIndex) {
            val leftBox = row[i].value
            val rightBox = row[i + 1].value
            val overlapLimit = minOf(leftBox.width, rightBox.width) / 5
            if (leftBox.left >= rightBox.left || leftBox.left + leftBox.width > rightBox.left + overlapLimit) {
                return null
            }
        }
        val minRowWidth = row.minOf { it.value.width }.toLong()
        val maxRowWidth = row.maxOf { it.value.width }.toLong()
        if (maxRowWidth * 10 > minRowWidth * 16) return null

        val rowIndices = row.map { it.index }.toSet()
        val above = members.filter { it.index !in rowIndices }.sortedBy { it.value.top }
        if (above.size !in 1..4) return null

        val rowTop = row.minOf { it.value.top }
        val rowLeft = row.first().value.left
        val leftTolerance = maxOf(4, (minRowWidth / 10).toInt())

        // Satırın altında ya da satırla çakışan başka metin alanı olmamalı;
        // üsttekilerin hepsi geniş ve aynı sol kenardan başlamalı.
        for (item in above) {
            val box = item.value
            if (box.top + box.height > rowTop) return null
            if (box.width.toLong() * 10 < maxRowWidth * 16) return null
            if (abs(box.left - rowLeft) > leftTolerance) return null
        }
        // Üstteki her geniş alan kendi satırında tek olmalı (dikey çakışma yok).
        for (i in 0 until above.lastIndex) {
            val upper = above[i].value
            val lower = above[i + 1].value
            if (upper.top + upper.height > lower.top) return null
        }

        val wide = above.map { it.index }
        return if (row.size == 3) {
            Result(
                securityCode = secret.index,
                month = row[0].index.takeIf { isEditText(row[0].value.className) },
                year = row[1].index.takeIf { isEditText(row[1].value.className) },
                wide = wide,
                group = groupId,
            )
        } else {
            Result(
                securityCode = secret.index,
                expiry = row[0].index.takeIf { isEditText(row[0].value.className) },
                wide = wide,
                group = groupId,
            )
        }
    }

    private fun isUnlabeled(field: FieldInfo): Boolean =
        field.hint.isNullOrBlank() &&
            field.idEntry.isNullOrBlank() &&
            field.autofillHints.all { it.equals(SYSTEM_PASSWORD_HINT, ignoreCase = true) }

    private fun hasNonCardEvidence(field: FieldInfo): Boolean =
        FieldClassifier.isEmailInputType(field.inputType) ||
            FieldClassifier.isUriInputType(field.inputType) ||
            FieldClassifier.classify(field) in LOGIN_EVIDENCE_KINDS

    /** Dikey örtüşme en az %80 ve yükseklikler benzer (en çok 1,4 kat). */
    private fun sameRow(a: FieldInfo, b: FieldInfo): Boolean {
        val overlap = minOf(a.top + a.height, b.top + b.height) - maxOf(a.top, b.top)
        if (overlap <= 0) return false
        val minHeight = minOf(a.height, b.height).toLong()
        val maxHeight = maxOf(a.height, b.height).toLong()
        return overlap.toLong() * 100 >= minHeight * 80 && maxHeight * 10 <= minHeight * 14
    }

    /** Son kullanma kutusu metin yazmayı kabul eden bir EditText mi. */
    private fun isEditText(className: String?): Boolean {
        if (className.isNullOrEmpty()) return false
        return className == "android.widget.EditText" || className.endsWith("EditText")
    }
}
