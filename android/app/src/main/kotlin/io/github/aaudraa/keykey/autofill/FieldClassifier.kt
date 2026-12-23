package io.github.aaudraa.keykey.autofill

import java.util.Locale

/** Doldurulabilir alan türleri. */
enum class FieldKind {
    USERNAME,
    PASSWORD,
    NEW_PASSWORD,
    OTP,
    CARD_NUMBER,
    CARD_HOLDER,
    CARD_HOLDER_GIVEN,
    CARD_HOLDER_FAMILY,
    CARD_EXPIRY,
    CARD_EXP_MONTH,
    CARD_EXP_YEAR,
    CARD_SECURITY_CODE,

    /** Kart şifresi (PIN). Hiçbir zaman doldurulmaz; parola sanılmasın diye tanınır. */
    CARD_PIN,
    ;

    val isCard: Boolean get() = name.startsWith("CARD_")

    /** Ödeme formu kuralındaki grup; kart sahibi ve PIN bir grup sayılmaz. */
    internal val cardGroup: Int?
        get() = when (this) {
            CARD_NUMBER -> 0
            CARD_EXPIRY, CARD_EXP_MONTH, CARD_EXP_YEAR -> 1
            CARD_SECURITY_CODE -> 2
            else -> null
        }
}

/**
 * Formdaki bir alanın, Android'in `ViewNode`'undan bağımsız özeti.
 *
 * Alan tespiti bu düz model üzerinde çalışır; böylece JVM birim testleriyle
 * sınanabilir. `ViewNode`'dan çeviri [StructureParser]'dadır.
 */
data class FieldInfo(
    val autofillHints: List<String> = emptyList(),
    val inputType: Int = 0,
    /** `View.AUTOFILL_TYPE_TEXT` (1) dışındakiler doldurulmaz. */
    val autofillType: Int = AUTOFILL_TYPE_TEXT,
    val htmlTag: String? = null,
    val htmlAttributes: Map<String, String> = emptyMap(),
    val idEntry: String? = null,
    val hint: String? = null,
    val isVisible: Boolean = true,
    val isEnabled: Boolean = true,
    /** Açılır listenin seçenekleri (`AUTOFILL_TYPE_LIST`), görünen metinleriyle. */
    val options: List<String> = emptyList(),
    /** Kutunun uzunluk sınırı; 0 bilinmiyor demek. */
    val maxLength: Int = 0,
    /**
     * Alanın içinde durduğu çerçevenin alan adı: kendisinin ya da en yakın
     * atasının `webDomain` değeri. Uygulamalarda `null`.
     */
    val frameDomain: String? = null,
    val frameScheme: String? = null,
    /** Kullanıcının dokunduğu alan; doldurma isteği bunun için geldi. */
    val isFocused: Boolean = false,
    /**
     * Kutu görsel, GIF ya da çıkartma kabul ediyor
     * (`ViewNode.getReceiveContentMimeTypes`, Android 12+). Sohbet kutusudur.
     */
    val acceptsRichContent: Boolean = false,
    /** Kutunun pencere koordinatlarındaki konumu ve boyutu (kaydırma düşülmüş). */
    val left: Int = 0,
    val top: Int = 0,
    val width: Int = 0,
    val height: Int = 0,
    /** Android görünüm sınıfı (`ViewNode.className`); sanal açılır kutularda `null` olabilir. */
    val className: String? = null,
    /**
     * Aynı sanal görünüm grubunun numarası: aynı pencere içinde kendisi alan
     * olmayan en yakın ata (ör. aynı `AndroidComposeView`'in çocukları).
     */
    val group: Int = 0,
) {
    companion object {
        const val AUTOFILL_TYPE_TEXT = 1
    }
}

/** Bir alanın tahmin edilen türü ve kanıtının gücü ([FieldClassifier.guess]). */
data class FieldGuess(val kind: FieldKind, val strong: Boolean)

/**
 * Bir alanın ne istediğini tahmin eder. Sırayla: geliştiricinin verdiği
 * autofill ipuçları, HTML nitelikleri, giriş türü, alanın kimliği ve ipucu
 * metnindeki Türkçe ve İngilizce sözcükler.
 */
object FieldClassifier {
    // android.text.InputType değerleri. JVM testlerinde Android sınıfı
    // yüklenmediği için burada sabit olarak tutuluyor.
    private const val TYPE_MASK_CLASS = 0x0000000f
    private const val TYPE_MASK_VARIATION = 0x00000ff0
    private const val TYPE_CLASS_TEXT = 0x00000001
    private const val TYPE_CLASS_NUMBER = 0x00000002
    private const val TEXT_PASSWORD = 0x00000080
    private const val TEXT_VISIBLE_PASSWORD = 0x00000090
    private const val TEXT_WEB_PASSWORD = 0x000000e0
    private const val TEXT_URI = 0x00000010
    private const val TEXT_EMAIL_ADDRESS = 0x00000020
    private const val TEXT_WEB_EMAIL_ADDRESS = 0x000000d0
    private const val NUMBER_PASSWORD = 0x00000010
    private const val TEXT_EMAIL_SUBJECT = 0x00000030
    private const val TEXT_SHORT_MESSAGE = 0x00000040
    private const val TEXT_LONG_MESSAGE = 0x00000050
    private const val TEXT_POSTAL_ADDRESS = 0x00000070
    private const val TEXT_FILTER = 0x000000b0
    private const val TEXT_FLAG_CAP_SENTENCES = 0x00004000
    private const val TEXT_FLAG_AUTO_CORRECT = 0x00008000
    private const val TEXT_FLAG_MULTI_LINE = 0x00020000
    private const val TEXT_FLAG_IME_MULTI_LINE = 0x00040000
    private val FREE_TEXT_VARIATIONS = setOf(
        TEXT_EMAIL_SUBJECT,
        TEXT_SHORT_MESSAGE,
        TEXT_LONG_MESSAGE,
        TEXT_POSTAL_ADDRESS,
        TEXT_FILTER,
    )

    private val PASSWORD_HINTS = setOf("password", "current-password", "currentpassword")

    // Android 14+ ipucusuz parola alanlarına bunu kendisi ekliyor. Geliştirici
    // ipucu sayılmaz: alan parola türünde kabul edilip yeni parola ve OTP
    // sözcüklerinden yine geçer (CardClassifier de böyle süzer).
    private const val SYSTEM_PASSWORD_HINT = "passwordauto"
    private val NEW_PASSWORD_HINTS = setOf("newpassword", "new-password")
    private val USERNAME_HINTS =
        setOf("username", "newusername", "new-username", "emailaddress", "email")
    private val OTP_HINTS =
        setOf("smsotpcode", "2faappotpcode", "one-time-code", "onetimecode", "otp")

    private val PASSWORD_WORDS = listOf("password", "passwd", "pwd", "şifre", "sifre", "parola")
    private val NEW_WORDS =
        listOf("new", "confirm", "repeat", "retype", "yeni", "tekrar", "onay")
    private val USERNAME_WORDS = listOf(
        "username", "user", "login", "email", "e-mail", "mail",
        "kullanıcı", "kullanici", "e-posta", "eposta", "kimlik", "tckn",
    )

    // Anlamı belirsiz: para gönderme ekranındaki "hesap numarası" da tutar.
    // Kimlikte geçse de zayıf kanıttır.
    private val AMBIGUOUS_USERNAME_WORDS = listOf("hesap", "account", "müşteri", "musteri", "customer")
    private val OTP_WORDS = listOf(
        "otp", "2fa", "totp", "mfa", "one-time", "onetime", "verification code",
        "authcode", "auth code", "doğrulama kodu", "dogrulama kodu",
        "tek kullanımlık", "sms kodu", "sms şifre", "sms sifre",
    )
    private val IGNORED_WORDS = listOf("search", "captcha", "arama")

    // Sözcükle tahmini kapatır (parola ve e-posta türünü kapatmaz). Üç harfli
    // ve daha kısa olanlar yalnızca tam kelimeyle tutar. "adres" yok:
    // "E-posta adresi" kullanıcı adıdır; posta adresini giriş türü yakalar.
    private val NEGATIVE_WORDS = listOf(
        "mesaj", "message", "yorum", "comment", "yanıt", "yanit", "reply", "cevap",
        "açıklama", "aciklama", "caption", "bio", "not", "note", "ara",
        "kupon", "coupon", "promo", "iban", "tutar", "amount", "hesapla",
        "konu", "subject", "sohbet", "chat",
    )

    fun classify(field: FieldInfo): FieldKind? = guess(field)?.kind

    /**
     * Alanın türü ve kanıtın gücü. Güçlü kanıt: geliştirici ipucu, parola ya
     * da e-posta giriş türü, HTML `type` ve `autocomplete`, kutunun
     * kimliğinde (`idEntry`, HTML `name`, `id`) geçen sözcük. Yalnızca görünen
     * yazıda (ipucu, `placeholder`) geçen sözcük zayıftır: o yazı uygulamanın
     * dilindedir ve içinde başka insanların adları olabilir.
     */
    fun guess(field: FieldInfo): FieldGuess? {
        val guess = guessKind(field) ?: return null
        // Düz çok satırlı kutu (EditText'in varsayılanı) giriş kutusu
        // olabilir ama sohbet kutusu da olabilir: kanıtı zayıftır.
        return if (isBareMultiLine(field)) guess.copy(strong = false) else guess
    }

    private fun guessKind(field: FieldInfo): FieldGuess? {
        if (field.autofillType != FieldInfo.AUTOFILL_TYPE_TEXT) return null
        if (!field.isVisible || !field.isEnabled) return null
        if (field.htmlTag != null && field.htmlTag.lowercase(Locale.ROOT) != "input") return null
        // Mesaj, yorum ve arama kutuları geliştirici ipucundan önce elenir:
        // sohbet kutusuna yanlış ipucu veren uygulamalar var.
        if (isFreeText(field)) return null

        // Geliştirici ipucu verdiyse ona güvenilir; ipucu başka bir şeyse
        // (adres, kart numarası) alan doldurulmaz.
        val allHints = field.autofillHints.map { it.lowercase(Locale.ROOT) }
        val systemPassword = SYSTEM_PASSWORD_HINT in allHints
        val hints = allHints.filterNot { it == SYSTEM_PASSWORD_HINT }
        if (hints.isNotEmpty()) {
            fromHints(hints)?.let { return FieldGuess(it, strong = true) }
            if (hints.none { it == "off" || it == "on" }) return null
        }

        val html = field.htmlAttributes.mapKeys { it.key.lowercase(Locale.ROOT) }
        val htmlType = html["type"]?.lowercase(Locale.ROOT)
        if (htmlType in setOf("hidden", "submit", "button", "checkbox", "radio", "search")) {
            return null
        }
        html["autocomplete"]?.let { fromHints(it.lowercase(Locale.ROOT).split(' ')) }
            ?.let { return FieldGuess(it, strong = true) }

        val ids = Words(listOfNotNull(field.idEntry, html["name"], html["id"]))
        val shown = Words(listOfNotNull(field.hint, html["placeholder"]))
        fun anyOf(words: List<String>) = ids.has(words) || shown.has(words)
        if (ids.hasWord(IGNORED_WORDS) || shown.hasWord(IGNORED_WORDS)) return null

        // OTP sözcükleri önce: bankaların maskeli SMS kodu kutusu parola
        // sayılırsa hesap parolası oraya yazılır, kod da parola diye saklanırdı.
        if (anyOf(OTP_WORDS)) return FieldGuess(FieldKind.OTP, strong = false)
        val passwordLike = systemPassword || htmlType == "password" ||
            isPasswordInputType(field.inputType)
        if (passwordLike) return FieldGuess(passwordKind(anyOf(NEW_WORDS)), strong = true)
        val emailType = htmlType == "email" || isEmailInputType(field.inputType)
        // Olumsuz sözcük ("mesaj", "yorum") yalnızca sözcükle tahmini kapatır.
        // Kimlikte geçiyorsa bütün sözcük tahminini, yalnızca görünen yazıda
        // geçiyorsa görünen yazıdan gelen tahmini: `name="username"` ve
        // "Username (not your email)" yine kullanıcı adıdır.
        if (ids.hasWord(NEGATIVE_WORDS)) return if (emailType) FieldGuess(FieldKind.USERNAME, strong = true) else null
        val shownNegative = shown.hasWord(NEGATIVE_WORDS)
        val idPassword = ids.has(PASSWORD_WORDS)
        if (idPassword || (!shownNegative && shown.has(PASSWORD_WORDS))) {
            return FieldGuess(passwordKind(anyOf(NEW_WORDS)), strong = idPassword)
        }
        if (emailType) return FieldGuess(FieldKind.USERNAME, strong = true)
        if (ids.has(USERNAME_WORDS)) return FieldGuess(FieldKind.USERNAME, strong = true)
        if (shownNegative) return null
        if (shown.has(USERNAME_WORDS) || anyOf(AMBIGUOUS_USERNAME_WORDS)) {
            return FieldGuess(FieldKind.USERNAME, strong = false)
        }
        return null
    }

    private fun passwordKind(new: Boolean) = if (new) FieldKind.NEW_PASSWORD else FieldKind.PASSWORD

    /**
     * Kimlik ya da görünen yazının kelimeleri. [has]: bir sözcük, bir kelimenin
     * ya da yan yana iki üç kelimenin birleşiminin başıysa tutar: "şifreniz"
     * "şifre"yi, `user_name` "username"i tutar, `superuser` "user"ı tutmaz.
     * Sözcüklerdeki ayırıcılar atılır (`e-posta` → `eposta`). [hasWord]
     * yalnızca tek kelimeye bakar; olumsuz ve yok sayılan sözcükler içindir,
     * çünkü birleşim yanlış tutar ("No" + "Telefon" → "note…").
     */
    private class Words(texts: List<String>) {
        private val tokens = texts.map { tokens(it) }
        private val candidates = tokens.flatMap { list ->
            list.indices.flatMap { i ->
                (1..3).mapNotNull { n ->
                    if (i + n <= list.size) list.subList(i, i + n).joinToString("") else null
                }
            }
        }
        private val single = tokens.flatten().toSet()

        fun has(words: List<String>): Boolean = words.any { word ->
            val compact = compact(word)
            candidates.any { it.startsWith(compact) }
        }

        /** Üç harfli ve daha kısa sözcük yalnızca tam kelimeyle tutar. */
        fun hasWord(words: List<String>): Boolean = words.any { word ->
            val compact = compact(word)
            if (compact.length <= 3) compact in single else single.any { it.startsWith(compact) }
        }
    }

    /**
     * Metni kelimelere böler: büyük harf geçişleri (`loginEmail`), harf ve
     * rakam olmayan her şey. `İ`, `I` ve `ı` `i` olur: büyük harfli Türkçe
     * yazıda `I` hangisi olduğunu söylemez. Sözcük listeleri de bu yoldan
     * geçtiği için iki yan aynı katlanır.
     */
    internal fun tokens(text: String): List<String> {
        val split = text.replace(Regex("(?<=\\p{Ll})(?=\\p{Lu})"), " ")
        return split.replace('İ', 'i').replace('I', 'i').lowercase(Locale.ROOT).replace('ı', 'i')
            .split(Regex("[^\\p{L}\\p{N}]+"))
            .filter { it.isNotEmpty() }
    }

    private fun compact(word: String): String = tokens(word).joinToString("")

    /**
     * Kutu serbest metin içindir: klavyeye mesaj, e-posta konusu, adres ya da
     * arama süzgeci olduğunu bildiriyor, çok satırlı ve cümle başı büyük harf
     * ya da otomatik düzeltme istiyor, ya da görsel kabul ediyor. Böyle bir
     * kutu hiçbir zaman giriş, parola ya da kart alanı değildir. Yalnızca çok
     * satırlı kutu bu değildir: `inputType` verilmemiş EditText'in varsayılanı
     * odur ([isBareMultiLine]). HTML alanlarını etiketleri ve `type`
     * nitelikleri belirler; sayfayı taşıyan görünümün görsel kabul etmesi web
     * kutusunu etkilemez.
     */
    fun isFreeText(field: FieldInfo): Boolean {
        if (field.htmlTag != null) return false
        if (field.acceptsRichContent) return true
        val inputType = field.inputType
        if (inputType and TYPE_MASK_CLASS != TYPE_CLASS_TEXT) return false
        if (inputType and TEXT_FLAG_IME_MULTI_LINE != 0) return true
        val prose = TEXT_FLAG_CAP_SENTENCES or TEXT_FLAG_AUTO_CORRECT
        if (inputType and TEXT_FLAG_MULTI_LINE != 0 && inputType and prose != 0) return true
        return inputType and TYPE_MASK_VARIATION in FREE_TEXT_VARIATIONS
    }

    /** Çok satırlı ama başka bir işareti yok (0x20001, EditText'in varsayılanı). */
    private fun isBareMultiLine(field: FieldInfo): Boolean =
        field.htmlTag == null &&
            field.inputType and TYPE_MASK_CLASS == TYPE_CLASS_TEXT &&
            field.inputType and TEXT_FLAG_MULTI_LINE != 0 &&
            !isFreeText(field)

    /** Alan sıradan bir metin kutusu mu; kullanıcı adı tahmini için. */
    fun isPlainText(field: FieldInfo): Boolean {
        if (field.autofillType != FieldInfo.AUTOFILL_TYPE_TEXT) return false
        if (!field.isVisible || !field.isEnabled) return false
        if (isFreeText(field)) return false
        val htmlType = field.htmlAttributes.entries
            .firstOrNull { it.key.equals("type", ignoreCase = true) }?.value?.lowercase(Locale.ROOT)
        if (field.htmlTag != null) {
            return field.htmlTag.equals("input", ignoreCase = true) &&
                (htmlType == null || htmlType in setOf("text", "email", "tel"))
        }
        return field.inputType and TYPE_MASK_CLASS == TYPE_CLASS_TEXT
    }

    private fun fromHints(hints: List<String>): FieldKind? = when {
        hints.any { it in NEW_PASSWORD_HINTS } -> FieldKind.NEW_PASSWORD
        hints.any { it in PASSWORD_HINTS } -> FieldKind.PASSWORD
        hints.any { it in OTP_HINTS } -> FieldKind.OTP
        hints.any { it in USERNAME_HINTS } -> FieldKind.USERNAME
        else -> null
    }

    internal fun isPasswordInputType(inputType: Int): Boolean {
        val variation = inputType and TYPE_MASK_VARIATION
        return when (inputType and TYPE_MASK_CLASS) {
            TYPE_CLASS_TEXT -> variation == TEXT_PASSWORD ||
                variation == TEXT_WEB_PASSWORD ||
                variation == TEXT_VISIBLE_PASSWORD
            TYPE_CLASS_NUMBER -> variation == NUMBER_PASSWORD
            else -> false
        }
    }

    internal fun isEmailInputType(inputType: Int): Boolean {
        val variation = inputType and TYPE_MASK_VARIATION
        return inputType and TYPE_MASK_CLASS == TYPE_CLASS_TEXT &&
            (variation == TEXT_EMAIL_ADDRESS || variation == TEXT_WEB_EMAIL_ADDRESS)
    }

    internal fun isUriInputType(inputType: Int): Boolean =
        inputType and TYPE_MASK_CLASS == TYPE_CLASS_TEXT &&
            inputType and TYPE_MASK_VARIATION == TEXT_URI

    /**
     * Küçük harfe çevirir; `İ` ve `I` Türkçe kurala göre değil, `i` olur.
     * Kimliklerdeki `_` ve `-` boşluk sayılır, `user_name` ile `username`
     * ayrıca aranır.
     */
    internal fun normalize(text: String): String {
        val lower = text.replace('İ', 'i').replace('I', 'i').lowercase(Locale.ROOT)
        return lower + " " + lower.replace('_', ' ').replace('-', ' ') + " " +
            lower.replace("_", "").replace("-", "")
    }
}

/**
 * Bir formun çözümü: her alan türü için alanların sırası.
 *
 * [unlabeledWide] adsız kart formunda birden çok geniş kutu varsa onların
 * yukarıdan aşağıya sırasını taşır; hangisinin numara hangisinin kart sahibi
 * olduğu bilinmediği için tür atanmaz ve doldurmadan önce kullanıcıya sorulur.
 */
data class ParsedForm(
    val fields: Map<FieldKind, List<Int>>,
    val unlabeledWide: List<Int> = emptyList(),
) {
    val hasCredentials: Boolean
        get() = listOf(FieldKind.USERNAME, FieldKind.PASSWORD, FieldKind.NEW_PASSWORD)
            .any { fields[it].orEmpty().isNotEmpty() }

    /**
     * "KeyKey ile doldur" bu formda bir şey doldurabilir mi. Yeni parola
     * alanları kullanıcıya bırakılır; yalnızca onları taşıyan formda öneri
     * çıkmaz, kaydetme yine önerilir.
     */
    val hasFillableCredentials: Boolean
        get() = listOf(FieldKind.USERNAME, FieldKind.PASSWORD)
            .any { fields[it].orEmpty().isNotEmpty() }

    /** Doldurulabilir kart alanlarının sırası, artan. PIN alanı girmez. */
    val cardIndices: List<Int>
        get() = fields.filterKeys { it.isCard && it != FieldKind.CARD_PIN }.values.flatten().sorted()

    val hasCard: Boolean
        get() = cardIndices.isNotEmpty()

    fun of(kind: FieldKind): List<Int> = fields[kind].orEmpty()
}

object FormParser {
    /**
     * Alanları gezinme sırasıyla alır, türlerini bulur.
     *
     * Önce kart alanları: formda güçlü bir kart kanıtı varsa ya da zayıf
     * kanıtlar numara, son kullanma ve güvenlik kodundan en az ikisini
     * kapsıyorsa form ödeme formudur ve kart alanları giriş tanımaya hiç
     * girmez. Böylece gizli rakam kutusu olan güvenlik kodu parola sayılmaz;
     * kart numarasıyla giriş yapılan bir banka formu ise giriş formu kalır.
     * Yalnızca zayıf kanıtla karar verilecekken formda kart dışı bir parola
     * kutusu ya da kart şifresi varsa form giriş formudur: çevrim içi ödeme
     * PIN istemez, "güvenlik kodu" ise banka girişinde captcha olabilir.
     * Aynı türde güçlü kanıtlı bir alan varsa zayıf tahmin geçersizdir; o
     * alan hiç doldurulmaz.
     *
     * Parola alanı olup kullanıcı adı bulunamadıysa, ilk parola alanından
     * hemen önceki sıradan metin kutusu kullanıcı adı sayılır; çoğu giriş
     * formu böyledir.
     */
    fun parse(fields: List<FieldInfo>): ParsedForm {
        // Serbest metin kutusu (sohbet, yorum) kart alanı da olamaz.
        val guesses = fields.map { if (FieldClassifier.isFreeText(it)) null else CardClassifier.classify(it) }
        val superseded = guesses.map { guess ->
            guess != null && !guess.strong &&
                guesses.any { it != null && it.strong && supersedes(it.kind, guess.kind) }
        }
        val cards = guesses.mapIndexed { index, guess -> guess.takeUnless { superseded[index] } }
        val guessed = fields.map { FieldClassifier.guess(it) }
        val logins = guessed.map { it?.kind }
        val paymentForm = cards.any { it?.strong == true } ||
            (
                cards.mapNotNull { it?.kind?.cardGroup }.toSet().size >= 2 &&
                    cards.none { it?.kind == FieldKind.CARD_PIN } &&
                    cards.indices.none { cards[it] == null && logins[it] in PASSWORD_KINDS }
                )
        val unlabeled = UnlabeledCardLayout.detect(fields)
        val kinds = fields.indices.map { index ->
            if (unlabeled != null && fields[index].group == unlabeled.group) {
                when {
                    index == unlabeled.securityCode -> FieldKind.CARD_SECURITY_CODE
                    index == unlabeled.month -> FieldKind.CARD_EXP_MONTH
                    index == unlabeled.year -> FieldKind.CARD_EXP_YEAR
                    index == unlabeled.expiry -> FieldKind.CARD_EXPIRY
                    unlabeled.wide.size == 1 && index == unlabeled.wide[0] -> FieldKind.CARD_NUMBER
                    else -> null
                }
            } else {
                val card = cards[index]
                when {
                    superseded[index] -> null
                    paymentForm && card != null -> card.kind
                    // Ödeme formu olmasa da "güvenlik kodu" diyen gizli kutu
                    // parola değildir: ne parola doldurulur ne kod kaydedilir.
                    card?.kind == FieldKind.CARD_SECURITY_CODE && logins[index] in PASSWORD_KINDS -> null
                    else -> logins[index]
                }
            }
        }.toMutableList()
        // Zayıf kanıtla (yalnızca görünen yazıdaki sözcükle) bulunan giriş
        // alanı, aynı çerçevede güçlü kanıtlı bir parola kutusu yoksa
        // doldurulmaz: sohbet kutusunun ipucunda "kullanıcı" geçebilir.
        fun frameOf(index: Int) = fields[index].frameDomain?.lowercase(Locale.ROOT)
        val strongPasswordFrames = kinds.indices
            .filter { kinds[it] in PASSWORD_KINDS && guessed[it]?.strong == true }
            .map { frameOf(it) }
            .toSet()
        for (index in kinds.indices) {
            val weak = kinds[index] in CREDENTIAL_KINDS && guessed[index]?.strong != true
            if (weak && frameOf(index) !in strongPasswordFrames) kinds[index] = null
        }
        val firstPassword = kinds.indexOfFirst {
            it == FieldKind.PASSWORD || it == FieldKind.NEW_PASSWORD
        }
        // Yalnızca parolanın çerçevesine bakılır: başka çerçevedeki (ana
        // sayfadaki bülten) bir e-posta kutusu tahmini kapatmasın; çerçeve
        // süzmesi onu sonra zaten atar.
        if (firstPassword > 0) {
            val frame = fields[firstPassword].frameDomain?.lowercase(Locale.ROOT)
            fun sameFrame(index: Int) = fields[index].frameDomain?.lowercase(Locale.ROOT) == frame
            val hasUsername = kinds.indices.any { kinds[it] == FieldKind.USERNAME && sameFrame(it) }
            if (!hasUsername) {
                val candidate = (firstPassword - 1 downTo 0).firstOrNull {
                    kinds[it] == null &&
                        sameFrame(it) &&
                        (unlabeled == null || fields[it].group != unlabeled.group) &&
                        FieldClassifier.isPlainText(fields[it])
                }
                if (candidate != null) kinds[candidate] = FieldKind.USERNAME
            }
        }
        val grouped = mutableMapOf<FieldKind, MutableList<Int>>()
        kinds.forEachIndexed { index, kind ->
            if (kind != null) grouped.getOrPut(kind) { mutableListOf() }.add(index)
        }
        val unlabeledWide = if (unlabeled != null && unlabeled.wide.size > 1) unlabeled.wide else emptyList()
        return ParsedForm(grouped, unlabeledWide)
    }

    private val PASSWORD_KINDS = setOf(FieldKind.PASSWORD, FieldKind.NEW_PASSWORD)
    private val CREDENTIAL_KINDS = PASSWORD_KINDS + FieldKind.USERNAME
    private val EXPIRY_PARTS = setOf(FieldKind.CARD_EXP_MONTH, FieldKind.CARD_EXP_YEAR)

    /** Güçlü kanıtlı [strong] türü, aynı yeri tutan zayıf [weak] tahmini geçersiz kılar mı. */
    private fun supersedes(strong: FieldKind, weak: FieldKind): Boolean = strong == weak ||
        (strong == FieldKind.CARD_EXPIRY && weak in EXPIRY_PARTS) ||
        (weak == FieldKind.CARD_EXPIRY && strong in EXPIRY_PARTS)
}
