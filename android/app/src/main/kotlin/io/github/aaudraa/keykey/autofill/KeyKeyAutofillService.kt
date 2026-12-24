package io.github.aaudraa.keykey.autofill

import android.app.PendingIntent
import android.content.Intent
import android.graphics.BlendMode
import android.graphics.drawable.Icon
import android.os.CancellationSignal
import android.service.autofill.AutofillService
import android.service.autofill.Dataset
import android.service.autofill.FillCallback
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.InlinePresentation
import android.service.autofill.SaveCallback
import android.service.autofill.SaveInfo
import android.service.autofill.SaveRequest
import android.view.autofill.AutofillId
import android.widget.RemoteViews
import android.widget.inline.InlinePresentationSpec
import androidx.autofill.inline.UiVersions
import androidx.autofill.inline.v1.InlineSuggestionUi
import io.github.aaudraa.keykey.AutofillSaveValues
import io.github.aaudraa.keykey.R

/**
 * Android'in otomatik doldurma servisi.
 *
 * Kasaya hiç dokunmaz, kayıt adlarını bilmez. Doldurulacak alan bulursa
 * değer taşımayan kilitli bir öneri döndürür: "KeyKey ile doldur", ödeme
 * formunun kart alanlarında "KeyKey ile kart doldur". Öneriye dokunulunca
 * [AutofillActivity] açılır; kasa orada açılır ve kayıt orada seçilir.
 * Form gönderilince sistem kaydetmeyi önerir; kullanıcı kabul ederse
 * [onSaveRequest] değerleri yine kasaya dokunmadan aynı ekrana verir.
 * Ayrıntılar güvenlik tasarımı belgesinin "Otomatik doldurma" bölümünde.
 */
class KeyKeyAutofillService : AutofillService() {
    override fun onFillRequest(
        request: FillRequest,
        cancellationSignal: CancellationSignal,
        callback: FillCallback,
    ) {
        val structure = request.fillContexts.lastOrNull()?.structure
        if (structure == null) {
            callback.onSuccess(null)
            return
        }
        val parsed = try {
            StructureParser.parse(structure)
        } catch (error: RuntimeException) {
            // Beklenmedik bir form, servisi düşürmemeli.
            callback.onSuccess(null)
            return
        }
        // KeyKey'in kendi formları (ana parola, kayıt düzenleme) ve sistem
        // formları doldurulmaz.
        val fillable = parsed.form.hasCredentials || parsed.form.hasCard
        if (IgnoredPackages.isIgnored(parsed.packageName, packageName) || !fillable || blocked(parsed)) {
            callback.onSuccess(null)
            return
        }
        // Elle istekte (kutuya basılı tutup "Otomatik doldur") klavye kapalı
        // olabildiği için satır içi görünüm verilmez; sistem o zaman kutunun
        // yanındaki menüyü (RemoteViews) gösterir.
        val inlineSpecs = if (InlineSuggestions.shouldOffer(request.flags)) {
            request.inlineSuggestionsRequest?.inlinePresentationSpecs.orEmpty()
        } else {
            emptyList()
        }
        callback.onSuccess(lockedResponse(request.id, parsed, inlineSpecs))
    }

    /** Kullanıcı bu uygulamada önerilmesin dedi; ne doldurma ne kaydetme. */
    private fun blocked(parsed: ParsedStructure): Boolean =
        AutofillBlocklist.of(this).isBlocked(parsed.packageName)

    private fun page(parsed: ParsedStructure) = SaveUsername.Page(
        packageName = parsed.packageName,
        webDomain = parsed.webDomain,
        username = parsed.firstValue(FieldKind.USERNAME),
    )

    /** Son sayfadan önceki doldurma bağlamları (iki adımlı giriş). */
    private fun earlierPages(request: SaveRequest): List<SaveUsername.Page> =
        request.fillContexts.dropLast(1).mapNotNull { context ->
            try {
                page(StructureParser.parse(context.structure, readValues = true))
            } catch (error: RuntimeException) {
                null
            }
        }

    override fun onSaveRequest(request: SaveRequest, callback: SaveCallback) {
        val structure = request.fillContexts.lastOrNull()?.structure
        val parsed = try {
            structure?.let { StructureParser.parse(it, readValues = true) }
        } catch (error: RuntimeException) {
            null
        }
        // Yeni parola alanı varsa (kayıt ya da parola değiştirme formu) o
        // kaydedilir, yoksa giriş parolası.
        val password = parsed?.let {
            it.firstValue(FieldKind.NEW_PASSWORD) ?: it.firstValue(FieldKind.PASSWORD)
        }
        if (parsed == null || IgnoredPackages.isIgnored(parsed.packageName, packageName) || password == null ||
            blocked(parsed)
        ) {
            callback.onSuccess()
            return
        }
        val save = AutofillSaveValues(
            username = SaveUsername.pick(earlierPages(request) + page(parsed)),
            password = password,
        )
        val token = PendingSaves.put(PendingSave(parsed.withoutValues(), save))
        // Ekran servisten açılır. SaveCallback.onSuccess(IntentSender) ile
        // verilen başlatıcıyı sistem formun ekranı üzerinden başlatıyor; giriş
        // ekranı kapanmışsa (çoğu uygulama girişten sonra kapatır) hiçbir şey
        // açılmıyordu (Android 11 emülatöründe görüldü). Sistemin bağladığı
        // doldurma servisi arka plandan ekran açabilir.
        val intent = Intent(this, AutofillActivity::class.java)
            .putExtra(AutofillActivity.EXTRA_SAVE_TOKEN, token)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            startActivity(intent)
        } catch (error: RuntimeException) {
            PendingSaves.take(token)
            callback.onFailure(null)
            return
        }
        callback.onSuccess()
    }

    private data class Suggestion(
        val action: String,
        val ids: List<AutofillId>,
        val label: String,
        val identifier: String? = null,
    )

    /**
     * Formdaki her tür için bir öneri: giriş alanları için "KeyKey ile
     * doldur", kart alanları için "KeyKey ile kart doldur". Android bir
     * öneriyi yalnızca odaktaki alana değer veren öneriler arasında
     * gösterir; iki öneri kendi alanlarında çıkar.
     *
     * Adsız kart formunda birden çok geniş kutu varsa her biri için ayrı bir
     * kart önerisi kurulur ve alanın sırası niyetin `identifier`'ına konur
     * (Android önceki yanıtı yeniden kullandığından `isFocused` bayat
     * olabilir). CVV ve son kullanma alanları öteki önerilerden ayrı,
     * `identifier`'sız tek bir öneride kalır; hiçbir alan iki öneride
     * tekrarlanmaz.
     */
    private fun lockedResponse(
        requestId: Int,
        parsed: ParsedStructure,
        inlineSpecs: List<InlinePresentationSpec>,
    ): FillResponse {
        val datasets = buildList {
            if (parsed.form.hasFillableCredentials) {
                add(
                    Suggestion(
                        AutofillActivity.ACTION_FILL_LOGIN,
                        parsed.credentialIds,
                        getString(R.string.autofill_fill_with_keykey),
                    ),
                )
            }
            if (parsed.form.hasCard) {
                val cardLabel = getString(R.string.autofill_fill_card_with_keykey)
                for (fieldIndex in parsed.form.unlabeledWide) {
                    add(
                        Suggestion(
                            AutofillActivity.ACTION_FILL_CARD,
                            listOf(parsed.ids[fieldIndex]),
                            cardLabel,
                            identifier = fieldIndex.toString(),
                        ),
                    )
                }
                if (parsed.cardIds.isNotEmpty()) {
                    add(
                        Suggestion(
                            AutofillActivity.ACTION_FILL_CARD,
                            parsed.cardIds,
                            cardLabel,
                        ),
                    )
                }
            }
        }
        return FillResponse.Builder().apply {
            datasets.forEachIndexed { index, suggestion ->
                // Biçimler öneri sayısından azsa sonuncusu kullanılır.
                val spec = inlineSpecs.getOrNull(index) ?: inlineSpecs.lastOrNull()
                addDataset(lockedDataset(requestId, suggestion, spec, parsed.packageName, parsed.webDomain != null))
            }
            saveInfo(parsed)?.let { setSaveInfo(it) }
        }.build()
    }

    private fun lockedDataset(
        requestId: Int,
        suggestion: Suggestion,
        inlineSpec: InlinePresentationSpec?,
        targetPackage: String,
        web: Boolean,
    ): Dataset {
        // Sistem kimlik doğrulama sonucunu niyete ekleyeceği için değiştirilebilir
        // olmalı. Niyet açıkça bizim ekranımıza yöneliyor. Öneriler eylem ve
        // identifier ile ayrılır: Android yalnızca ek verisi farklı iki
        // PendingIntent'i filterEquals ile aynı sayar ve FLAG_CANCEL_CURRENT
        // ikincisiyle birincisini iptal ederdi.
        val intent = Intent(this, AutofillActivity::class.java).setAction(suggestion.action)
        if (suggestion.identifier != null) intent.setIdentifier(suggestion.identifier)
        val pending = PendingIntent.getActivity(
            this,
            requestId,
            intent,
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_CANCEL_CURRENT,
        )
        val menu = RemoteViews(packageName, R.layout.autofill_item).apply {
            setTextViewText(R.id.autofill_text, suggestion.label)
        }
        // Klavye öneriyi kendi şeridinde göstermek istiyorsa satır içi görünüm
        // de verilir; verilmezse bazı klavyelerde öneri hiç görünmüyor.
        val inline = inlineSpec?.let { inlinePresentation(it, suggestion.label, targetPackage, web) }
        // Kimlik doğrulama tek öneri (Dataset) düzeyindedir: ekran bir Dataset
        // döndürünce sistem onu hemen doldurur. Değerler boştur; servis
        // kaydı bilmez.
        @Suppress("DEPRECATION")
        return Dataset.Builder(menu).apply {
            if (inline != null) setInlinePresentation(inline)
            for (id in suggestion.ids) setValue(id, null)
            setAuthentication(pending.intentSender)
        }.build()
    }

    /**
     * Form gönderilince kaydetme önerilsin diye. Parola alanı yoksa öneri
     * yapılmaz. Yeni parola alanları varsa (kayıt ya da parola değiştirme)
     * onlar gerekir; kullanıcı adı ve eski parola isteğe bağlıdır.
     */
    private fun saveInfo(parsed: ParsedStructure): SaveInfo? {
        val newPasswords = parsed.idsOf(FieldKind.NEW_PASSWORD)
        val passwords = parsed.idsOf(FieldKind.PASSWORD)
        val usernames = parsed.idsOf(FieldKind.USERNAME)
        val required = newPasswords.ifEmpty { passwords }
        if (required.isEmpty()) return null
        val optional = (usernames + passwords).filterNot { it in required }.distinct()
        var type = SaveInfo.SAVE_DATA_TYPE_PASSWORD
        if (usernames.isNotEmpty()) type = type or SaveInfo.SAVE_DATA_TYPE_USERNAME
        return SaveInfo.Builder(type, required.toTypedArray()).apply {
            if (optional.isNotEmpty()) setOptionalIds(optional.toTypedArray())
            // Giriş aynı ekranda bitip form gizlendiğinde de öneri gelsin.
            setFlags(SaveInfo.FLAG_SAVE_ON_ALL_VIEWS_INVISIBLE)
        }.build()
    }

    /** Klavye şeridindeki öneri; yalnızca "KeyKey ile doldur" yazar. */
    private fun inlinePresentation(
        spec: InlinePresentationSpec,
        label: String,
        targetPackage: String,
        web: Boolean,
    ): InlinePresentation? {
        if (!UiVersions.getVersions(spec.style).contains(UiVersions.INLINE_UI_VERSION_1)) return null
        // Uzun basınca "Bu uygulamada önerme" penceresi açılır; kayıt bilgisi
        // taşımaz, kasayı açmaz.
        val attribution = PendingIntent.getActivity(
            this,
            0,
            AutofillBlockActivity.intent(this, targetPackage, web),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val icon = Icon.createWithResource(this, R.drawable.ic_inline_suggestion)
            // Klavye simgeyi tek renge boyamasın; marka turuncusu hem açık
            // hem koyu klavye şeridinde görünür kalsın.
            .setTintBlendMode(BlendMode.DST)
        val content = InlineSuggestionUi.newContentBuilder(attribution)
            .setTitle(label)
            .setStartIcon(icon)
            .build()
        return InlinePresentation(content.slice, spec, false)
    }
}
