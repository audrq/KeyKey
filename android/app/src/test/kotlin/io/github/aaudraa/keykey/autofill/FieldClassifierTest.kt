package io.github.aaudraa.keykey.autofill

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FieldClassifierTest {
    // android.text.InputType değerleri.
    private val text = 0x1
    private val textPassword = 0x1 or 0x80
    private val textVisiblePassword = 0x1 or 0x90
    private val textWebPassword = 0x1 or 0xe0
    private val textEmail = 0x1 or 0x20
    private val numberPassword = 0x2 or 0x10
    private val number = 0x2

    private fun kind(field: FieldInfo) = FieldClassifier.classify(field)

    private fun guess(field: FieldInfo) = FieldClassifier.guess(field)

    private fun html(vararg attributes: Pair<String, String>) =
        FieldInfo(htmlTag = "input", htmlAttributes = attributes.toMap())

    @Test
    fun geliştiriciIpuçlarınaGüveniliyor() {
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(autofillHints = listOf("username"))))
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(autofillHints = listOf("emailAddress"))))
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(autofillHints = listOf("password"))))
        assertEquals(FieldKind.NEW_PASSWORD, kind(FieldInfo(autofillHints = listOf("newPassword"))))
        assertEquals(FieldKind.OTP, kind(FieldInfo(autofillHints = listOf("smsOTPCode"))))
        assertEquals(FieldKind.OTP, kind(FieldInfo(autofillHints = listOf("2faAppOTPCode"))))
    }

    @Test
    fun sisteminEklediğiParolaIpucuTanınıyor() {
        // Android 14+ parola alanlarına "passwordAuto" ekliyor; cihazda bulundu.
        assertEquals(
            FieldKind.PASSWORD,
            kind(FieldInfo(autofillHints = listOf("passwordAuto"), inputType = textPassword, hint = "Parola")),
        )
    }

    @Test
    fun başkaÇerçevedekiEpostaKullanıcıAdıTahmininiKapatmıyor() {
        // Ana sayfada bülten kutusu, giriş formu iframe'de ve kullanıcı adı
        // kutusunda anahtar sözcük yok.
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = 0x1 or 0x20, hint = "Bülten", frameDomain = "site.example"),
                FieldInfo(inputType = text, frameDomain = "giris.site.example"),
                FieldInfo(inputType = textPassword, frameDomain = "giris.site.example"),
            ),
        )
        assertEquals(listOf(0, 1), form.of(FieldKind.USERNAME))
        val scoped = CredentialFrame.restrict(
            form,
            listOf(
                FieldInfo(inputType = 0x1 or 0x20, hint = "Bülten", frameDomain = "site.example"),
                FieldInfo(inputType = text, frameDomain = "giris.site.example"),
                FieldInfo(inputType = textPassword, frameDomain = "giris.site.example"),
            ),
        ).form
        assertEquals(listOf(1), scoped.of(FieldKind.USERNAME))
    }

    @Test
    fun sisteminParolaIpucuYeniParolayıGizlemiyor() {
        // Sistem ipucu geliştiriciden gelmez; parola değiştirme formunda yeni
        // parola kutuları giriş parolası sayılırsa yeni parola kaydedilmezdi.
        assertEquals(
            FieldKind.NEW_PASSWORD,
            kind(FieldInfo(autofillHints = listOf("passwordAuto"), inputType = textPassword, hint = "Yeni şifre")),
        )
        assertEquals(
            FieldKind.NEW_PASSWORD,
            kind(FieldInfo(autofillHints = listOf("passwordAuto"), inputType = textPassword, hint = "Yeni şifre tekrar")),
        )
        assertEquals(
            FieldKind.PASSWORD,
            kind(FieldInfo(autofillHints = listOf("passwordAuto"), inputType = textPassword, hint = "Mevcut şifre")),
        )
        // Türü bildirilmemiş olsa da sistem ipucu tek başına parola demektir.
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(autofillHints = listOf("passwordAuto"))))
    }

    @Test
    fun büyükHarfliYazıdakiNoktasızIDaTutuyor() {
        // "I" küçülünce "i" olur; listedeki "ı" de "i" sayılmalı, yoksa büyük
        // harfli "TEK KULLANIMLIK" tek kullanımlık kod sanılmaz, parola sanılır.
        assertEquals(FieldKind.OTP, kind(FieldInfo(inputType = textPassword, hint = "TEK KULLANIMLIK ŞİFRE")))
        assertEquals(FieldKind.OTP, kind(FieldInfo(inputType = textPassword, hint = "Tek kullanımlık şifre")))
        assertEquals(FieldKind.OTP, kind(FieldInfo(inputType = textPassword, hint = "Tek kullanimlik sifre")))
    }

    @Test
    fun maskeliSmsKoduParolaSayılmıyor() {
        assertEquals(FieldKind.OTP, kind(FieldInfo(inputType = numberPassword, hint = "SMS kodu")))
        assertEquals(FieldKind.OTP, kind(FieldInfo(inputType = textPassword, hint = "Doğrulama kodu")))
        assertEquals(
            FieldKind.OTP,
            kind(FieldInfo(autofillHints = listOf("passwordAuto"), inputType = numberPassword, hint = "SMS kodu")),
        )
        assertEquals(FieldKind.OTP, kind(FieldInfo(inputType = text, hint = "SMS Şifresi")))
        assertEquals(FieldKind.OTP, kind(FieldInfo(inputType = numberPassword, hint = "SMS ŞİFRESİ")))
        // Bankaların sayısal internet şubesi şifresi yine parola.
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(inputType = numberPassword, hint = "Şifre")))
    }

    @Test
    fun başkaBirIpucuVarsaTahminEdilmiyor() {
        // Adres alanının kimliğinde "user" geçse bile doldurulmaz.
        assertNull(kind(FieldInfo(autofillHints = listOf("postalAddress"), idEntry = "user_address")))
        assertNull(kind(FieldInfo(autofillHints = listOf("creditCardNumber"), inputType = textPassword)))
    }

    @Test
    fun girişTüründenParolaVeEPosta() {
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(inputType = textPassword)))
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(inputType = textWebPassword)))
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(inputType = textVisiblePassword)))
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(inputType = numberPassword)))
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = textEmail)))
        assertNull(kind(FieldInfo(inputType = text)))
        assertNull(kind(FieldInfo(inputType = number)))
    }

    @Test
    fun yeniParolaSözcüklerdenAyrılıyor() {
        assertEquals(FieldKind.NEW_PASSWORD, kind(FieldInfo(inputType = textPassword, idEntry = "confirm_password")))
        assertEquals(FieldKind.NEW_PASSWORD, kind(FieldInfo(inputType = textPassword, hint = "Yeni şifre")))
        assertEquals(FieldKind.NEW_PASSWORD, kind(FieldInfo(inputType = textPassword, hint = "Parola tekrar")))
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(inputType = textPassword, idEntry = "password")))
    }

    @Test
    fun türkçeVeIngilizceAlanAdları() {
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = text, hint = "Kullanıcı adı")))
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = text, hint = "KULLANICI ADI")))
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = text, hint = "E-posta")))
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = text, hint = "T.C. Kimlik No")))
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = text, idEntry = "et_user_name")))
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = text, idEntry = "loginEmail")))
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(inputType = text, hint = "Şifre")))
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(inputType = text, hint = "ŞİFRE")))
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(inputType = text, idEntry = "user_password")))
        assertEquals(FieldKind.OTP, kind(FieldInfo(inputType = number, hint = "Doğrulama kodu")))
        assertEquals(FieldKind.OTP, kind(FieldInfo(inputType = number, idEntry = "otp_input")))
    }

    @Test
    fun aramaVeCaptchaDoldurulmuyor() {
        assertNull(kind(FieldInfo(inputType = text, hint = "Search users")))
        assertNull(kind(FieldInfo(inputType = text, idEntry = "captcha_login")))
    }

    @Test
    fun htmlNitelikleri() {
        assertEquals(FieldKind.PASSWORD, kind(html("type" to "password")))
        assertEquals(FieldKind.NEW_PASSWORD, kind(html("type" to "password", "autocomplete" to "new-password")))
        assertEquals(FieldKind.PASSWORD, kind(html("type" to "password", "autocomplete" to "current-password")))
        assertEquals(FieldKind.USERNAME, kind(html("type" to "email")))
        assertEquals(FieldKind.USERNAME, kind(html("type" to "text", "autocomplete" to "username")))
        assertEquals(FieldKind.USERNAME, kind(html("type" to "text", "name" to "login")))
        assertEquals(FieldKind.OTP, kind(html("type" to "text", "autocomplete" to "one-time-code")))
        assertEquals(FieldKind.NEW_PASSWORD, kind(html("type" to "password", "name" to "password_confirm")))
    }

    @Test
    fun doldurulmayanHtmlAlanları() {
        assertNull(kind(html("type" to "hidden", "name" to "password")))
        assertNull(kind(html("type" to "submit", "name" to "login")))
        assertNull(kind(html("type" to "checkbox", "name" to "remember_user")))
        assertNull(kind(FieldInfo(htmlTag = "select", htmlAttributes = mapOf("name" to "user"))))
    }

    @Test
    fun görünmeyenKapalıVeMetinOlmayanAlanlar() {
        assertNull(kind(FieldInfo(inputType = textPassword, isVisible = false)))
        assertNull(kind(FieldInfo(inputType = textPassword, isEnabled = false)))
        assertNull(kind(FieldInfo(inputType = textPassword, autofillType = 2)))
    }

    @Test
    fun formdaKullanıcıAdıParoladanÖnceTahminEdiliyor() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, idEntry = "field1"),
                FieldInfo(inputType = text, idEntry = "field2"),
                FieldInfo(inputType = textPassword),
            ),
        )
        assertEquals(listOf(1), form.of(FieldKind.USERNAME))
        assertEquals(listOf(2), form.of(FieldKind.PASSWORD))
        assertTrue(form.hasCredentials)
    }

    @Test
    fun açıkKullanıcıAdıVarsaTahminYapılmıyor() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = textEmail),
                FieldInfo(inputType = text, idEntry = "field2"),
                FieldInfo(inputType = textPassword),
            ),
        )
        assertEquals(listOf(0), form.of(FieldKind.USERNAME))
    }

    @Test
    fun kayıtFormundaYeniParolalar() {
        val form = FormParser.parse(
            listOf(
                html("type" to "email"),
                html("type" to "password", "autocomplete" to "new-password"),
                html("type" to "password", "name" to "confirm"),
            ),
        )
        assertEquals(listOf(0), form.of(FieldKind.USERNAME))
        assertEquals(listOf(1, 2), form.of(FieldKind.NEW_PASSWORD))
    }

    @Test
    fun yalnızcaKodAlanıOlanFormDoldurulmuyor() {
        val form = FormParser.parse(listOf(FieldInfo(inputType = number, hint = "SMS kodu")))
        assertEquals(listOf(0), form.of(FieldKind.OTP))
        assertFalse(form.hasCredentials)
    }

    @Test
    fun kartNumarasıylaGirişFormuGirişKalır() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Kart numarası"),
                FieldInfo(inputType = numberPassword, hint = "Şifre"),
            ),
        )
        assertFalse(form.hasCard)
        assertEquals(listOf(0), form.of(FieldKind.USERNAME))
        assertEquals(listOf(1), form.of(FieldKind.PASSWORD))
    }

    @Test
    fun cvvliFormÖdemeFormu() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Kart numarası"),
                FieldInfo(inputType = text, hint = "AA/YY"),
                FieldInfo(inputType = numberPassword, hint = "CVV"),
            ),
        )
        assertTrue(form.hasCard)
        assertFalse(form.hasCredentials)
        assertEquals(listOf(0), form.of(FieldKind.CARD_NUMBER))
        assertEquals(listOf(1), form.of(FieldKind.CARD_EXPIRY))
        assertEquals(listOf(2), form.of(FieldKind.CARD_SECURITY_CODE))
        assertEquals(emptyList<Int>(), form.of(FieldKind.PASSWORD))
    }

    @Test
    fun sisteminParolaIpucuOlanCvvParolaSayılmıyor() {
        // Android 17 emülatöründeki ipucusuz form: sistem CVV'ye "passwordAuto" ekledi.
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = number, hint = "Kart numarası"),
                FieldInfo(inputType = text, hint = "Son kullanma (AA/YY)"),
                FieldInfo(autofillHints = listOf("passwordAuto"), inputType = numberPassword, hint = "CVV"),
            ),
        )
        assertEquals(listOf(2), form.of(FieldKind.CARD_SECURITY_CODE))
        assertFalse(form.hasCredentials)
    }

    @Test
    fun zayıfSözcüklerİkiGruptaÖdemeFormuYapar() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Kart numarası"),
                FieldInfo(inputType = numberPassword, hint = "Güvenlik kodu"),
            ),
        )
        assertTrue(form.hasCard)
        assertFalse(form.hasCredentials)
        assertEquals(listOf(1), form.of(FieldKind.CARD_SECURITY_CODE))
    }

    @Test
    fun yalnızCvvKutusu() {
        val form = FormParser.parse(listOf(FieldInfo(inputType = numberPassword, idEntry = "cvv")))
        assertTrue(form.hasCard)
        assertFalse(form.hasCredentials)
    }

    @Test
    fun karışıkFormdaGirişVeKartAyrı() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = textEmail),
                FieldInfo(inputType = textPassword, idEntry = "password"),
                FieldInfo(autofillHints = listOf("creditCardNumber"), inputType = number),
                html("type" to "password", "autocomplete" to "cc-csc"),
            ),
        )
        assertEquals(listOf(0), form.of(FieldKind.USERNAME))
        assertEquals(listOf(1), form.of(FieldKind.PASSWORD))
        assertEquals(listOf(2), form.of(FieldKind.CARD_NUMBER))
        assertEquals(listOf(3), form.of(FieldKind.CARD_SECURITY_CODE))
        assertTrue(form.hasCredentials)
        assertTrue(form.hasCard)
        assertEquals(listOf(2, 3), form.cardIndices)
    }

    @Test
    fun ödemeFormundaKartAlanıKullanıcıAdıTahminiOlmuyor() {
        // Kart sahibi kutusu düz metin; parola kutusundan önce gelse de
        // kullanıcı adı sayılmamalı.
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Kart sahibi"),
                FieldInfo(autofillHints = listOf("creditCardNumber"), inputType = text),
                FieldInfo(inputType = textPassword),
            ),
        )
        assertEquals(listOf(0), form.of(FieldKind.CARD_HOLDER))
        assertEquals(emptyList<Int>(), form.of(FieldKind.USERNAME))
    }

    @Test
    fun ayVeYılSözcükleriTekBaşınaÖdemeFormuYapmaz() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Ay"),
                FieldInfo(inputType = text, hint = "Yıl"),
                FieldInfo(inputType = textPassword),
            ),
        )
        assertFalse(form.hasCard)
        assertEquals(listOf(2), form.of(FieldKind.PASSWORD))
    }

    @Test
    fun kartSahibiTekBaşınaÖdemeFormuYapmaz() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Kart sahibi"),
                FieldInfo(inputType = textPassword),
            ),
        )
        assertFalse(form.hasCard)
        assertEquals(listOf(0), form.of(FieldKind.USERNAME))
    }

    @Test
    fun ödemeFormundaGenelAyVeYılKutularıSonKullanma() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(autofillHints = listOf("creditCardNumber"), inputType = text),
                FieldInfo(idEntry = "month", autofillType = 3),
                FieldInfo(idEntry = "year", autofillType = 3),
            ),
        )
        assertEquals(listOf(1), form.of(FieldKind.CARD_EXP_MONTH))
        assertEquals(listOf(2), form.of(FieldKind.CARD_EXP_YEAR))
    }

    @Test
    fun kartNumarasıSahibiKutusunaGitmiyor() {
        // Gözden geçirme: numara "Kredi kartı sahibi" kutusuna yazılıyordu.
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Kredi kartı sahibi"),
                FieldInfo(inputType = number, hint = "Kart numarası"),
                FieldInfo(inputType = text, hint = "AA/YY"),
                FieldInfo(inputType = numberPassword, hint = "CVV"),
            ),
        )
        assertEquals(listOf(0), form.of(FieldKind.CARD_HOLDER))
        assertEquals(listOf(1), form.of(FieldKind.CARD_NUMBER))
    }

    @Test
    fun güçlüKanıtAynıTürdekiZayıfTahminiGeçersizKılar() {
        // İpuçlu numara kutusu varken sözcükle bulunan ikinci "numara"
        // kutusu (başka bir kartın, üyelik numarasının...) doldurulmaz.
        val numbers = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Kart no"),
                FieldInfo(autofillHints = listOf("creditCardNumber"), inputType = number),
            ),
        )
        assertEquals(listOf(1), numbers.of(FieldKind.CARD_NUMBER))
        assertFalse(numbers.hasCredentials)
        // Tek kutuda son kullanma varken "Ay" listesi (doğum ayı olabilir) doldurulmaz.
        val expiry = FormParser.parse(
            listOf(
                FieldInfo(autofillHints = listOf("creditCardNumber"), inputType = number),
                FieldInfo(autofillHints = listOf("creditCardExpirationDate"), inputType = text),
                FieldInfo(hint = "Ay", autofillType = 3),
                FieldInfo(hint = "Yıl", autofillType = 3),
            ),
        )
        assertEquals(listOf(1), expiry.of(FieldKind.CARD_EXPIRY))
        assertEquals(emptyList<Int>(), expiry.of(FieldKind.CARD_EXP_MONTH))
        assertEquals(emptyList<Int>(), expiry.of(FieldKind.CARD_EXP_YEAR))
        // Geliştirici yalnızca ayı işaretlediyse sözcükle bulunan yıl kalır.
        val monthOnly = FormParser.parse(
            listOf(
                FieldInfo(autofillHints = listOf("creditCardExpirationMonth"), autofillType = 3),
                FieldInfo(hint = "Yıl", autofillType = 3),
            ),
        )
        assertEquals(listOf(0), monthOnly.of(FieldKind.CARD_EXP_MONTH))
        assertEquals(listOf(1), monthOnly.of(FieldKind.CARD_EXP_YEAR))
    }

    @Test
    fun kartNumarasıylaGirişFormuGüvenlikKoduylaDaGirişKalır() {
        // Gözden geçirme: banka girişindeki captcha "Güvenlik kodu" formu
        // ödeme formu yapıyor, kullanıcı adı kayboluyordu.
        val withPassword = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Kart numarası"),
                FieldInfo(inputType = textPassword, hint = "Şifre"),
                FieldInfo(inputType = text, hint = "Güvenlik kodu"),
            ),
        )
        assertFalse(withPassword.hasCard)
        assertEquals(listOf(0), withPassword.of(FieldKind.USERNAME))
        assertEquals(listOf(1), withPassword.of(FieldKind.PASSWORD))
        // Kart şifresiyle giriş: çevrim içi ödeme PIN istemez.
        val withPin = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Kart numarası"),
                FieldInfo(inputType = numberPassword, hint = "Kart şifresi"),
                FieldInfo(inputType = text, hint = "Güvenlik kodu"),
            ),
        )
        assertFalse(withPin.hasCard)
        assertTrue(withPin.hasCredentials)
        assertEquals(listOf(0), withPin.of(FieldKind.USERNAME))
        assertEquals(listOf(1), withPin.of(FieldKind.PASSWORD))
    }

    @Test
    fun tekBaşınaGüvenlikKoduKutusuParolaSayılmıyor() {
        // Kayıtlı kartın kodunu yeniden soran ekran: kutuya parola
        // doldurulmamalı, kod parola diye kaydedilmemeli.
        for (hint in listOf("Güvenlik kodu", "Security code")) {
            val form = FormParser.parse(
                listOf(FieldInfo(inputType = numberPassword, hint = hint, maxLength = 3)),
            )
            assertEquals(emptyList<Int>(), form.of(FieldKind.PASSWORD))
            assertFalse(form.hasCredentials)
        }
    }

    @Test
    fun boşForm() {
        assertFalse(FormParser.parse(emptyList()).hasCredentials)
        assertFalse(FormParser.parse(listOf(FieldInfo(inputType = text, hint = "Ad soyad"))).hasCredentials)
    }

    @Test
    fun tikTokMesajKutusuKullanıcıAdıDeğil() {
        // 2026-12-06, telefonda tanı: çok satırlı, ipucunda karşı tarafın adı.
        val field = FieldInfo(inputType = 0x24001, hint = "flying v enjoyer adlı kullanıcıya mesaj gönder...")
        assertNull(kind(field))
        assertFalse(FormParser.parse(listOf(field)).hasCredentials)
    }

    @Test
    fun serbestMetinKutularıHiçbirŞeySayılmıyor() {
        assertNull(kind(FieldInfo(inputType = 0x2c001, idEntry = "reply_bar_edittext", hint = "user'e yanıt ver")))
        assertNull(kind(FieldInfo(inputType = 0x1 or 0x40, hint = "E-posta"))) // kısa mesaj türü
        assertNull(kind(FieldInfo(inputType = 0x1 or 0x50, idEntry = "username"))) // uzun mesaj türü
        assertNull(kind(FieldInfo(inputType = 0x1 or 0x30, hint = "Konu"))) // e-posta konusu
        assertNull(kind(FieldInfo(inputType = 0x1 or 0x70, hint = "Kullanıcı adresi"))) // posta adresi
        assertNull(kind(FieldInfo(inputType = 0xb1, hint = "Kullanıcı ara"))) // süzgeç
        assertNull(kind(FieldInfo(inputType = 0x1 or 0x40000, idEntry = "login"))) // IME çok satır
        assertNull(kind(FieldInfo(inputType = 0x1, idEntry = "username", acceptsRichContent = true)))
        // Geliştirici ipucu da ezilir: yanlış ipucu veren uygulamalar var.
        assertNull(kind(FieldInfo(inputType = 0x24001, autofillHints = listOf("username"))))
    }

    @Test
    fun çokSatırlıKutuKartSayılmıyor() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = 0x24001, hint = "Kart numaranı yaz"),
                FieldInfo(inputType = 0x24001, hint = "AA/YY"),
            ),
        )
        assertFalse(form.hasCard)
    }

    @Test
    fun parolaÖncesiTahminSerbestMetniAlmıyor() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = 0x24001, idEntry = "note"),
                FieldInfo(inputType = 0x1 or 0x80),
            ),
        )
        assertEquals(emptyList<Int>(), form.of(FieldKind.USERNAME))
    }

    @Test
    fun kanıtınGücü() {
        assertEquals(FieldGuess(FieldKind.USERNAME, true), guess(FieldInfo(autofillHints = listOf("username"))))
        assertEquals(FieldGuess(FieldKind.USERNAME, true), guess(FieldInfo(inputType = textEmail)))
        assertEquals(FieldGuess(FieldKind.USERNAME, true), guess(FieldInfo(inputType = text, idEntry = "et_user_name")))
        assertEquals(FieldGuess(FieldKind.USERNAME, true), guess(html("type" to "text", "name" to "login")))
        assertEquals(FieldGuess(FieldKind.PASSWORD, true), guess(FieldInfo(inputType = textPassword)))
        assertEquals(FieldGuess(FieldKind.USERNAME, false), guess(FieldInfo(inputType = text, hint = "Kullanıcı adı")))
        assertEquals(FieldGuess(FieldKind.USERNAME, false), guess(html("type" to "text", "placeholder" to "E-posta")))
        assertEquals(FieldGuess(FieldKind.PASSWORD, false), guess(FieldInfo(inputType = text, hint = "Şifre")))
        // Anlamı belirsiz sözcük kimlikte de zayıf.
        assertEquals(FieldGuess(FieldKind.USERNAME, false), guess(FieldInfo(inputType = text, idEntry = "account_number")))
        assertEquals(FieldGuess(FieldKind.USERNAME, false), guess(FieldInfo(inputType = text, idEntry = "musteri_no")))
    }

    @Test
    fun sözcüklerKelimeBaşındanAranıyor() {
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(inputType = text, hint = "Şifreniz")))
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = text, idEntry = "loginEmail")))
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = text, idEntry = "user_name")))
        // "hesap" "hesaplama"nın başı ama "hesapla" olumsuz sözcük.
        assertNull(kind(FieldInfo(inputType = text, hint = "Kredi hesaplama")))
        // Kelimenin ortasındaki parça tutmaz.
        assertNull(kind(FieldInfo(inputType = text, idEntry = "superuserx")))
    }

    @Test
    fun olumsuzSözcüklerSözcükTahmininiKapatıyor() {
        assertNull(kind(FieldInfo(inputType = text, hint = "Kullanıcıya mesaj gönder")))
        assertNull(kind(FieldInfo(inputType = text, idEntry = "comment_user_input")))
        assertNull(kind(FieldInfo(inputType = text, hint = "Hesap numarası veya IBAN")))
        assertNull(kind(FieldInfo(inputType = text, idEntry = "user_bio")))
        assertNull(kind(FieldInfo(inputType = text, hint = "Kullanıcı ara")))
    }

    @Test
    fun olumsuzSözcükParolaTürünüEzmiyor() {
        assertEquals(FieldKind.PASSWORD, kind(FieldInfo(inputType = textPassword, hint = "Şifre (not: en az 8 karakter)")))
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = textEmail, hint = "Mesajlar için e-posta")))
        // Adres olumsuz sözcük değil; posta adresini giriş türü yakalar.
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = text, hint = "E-posta adresi")))
    }

    @Test
    fun zayıfKimlikBilgisiParolaKutusuOlmadanKalmıyor() {
        // Instagram hikâye yanıtı: tek satır, ipucunda karşı tarafın adı.
        val story = FormParser.parse(
            listOf(FieldInfo(inputType = 0xc001, idEntry = "reply_message", hint = "mailci_user'e mesaj gönder…")),
        )
        assertFalse(story.hasCredentials)
        val lone = FormParser.parse(listOf(FieldInfo(inputType = text, hint = "Kullanıcı adı")))
        assertFalse(lone.hasCredentials)
        val transfer = FormParser.parse(listOf(FieldInfo(inputType = text, idEntry = "account_number")))
        assertFalse(transfer.hasCredentials)
        val onlyWordPassword = FormParser.parse(listOf(FieldInfo(inputType = text, hint = "Şifre")))
        assertFalse(onlyWordPassword.hasCredentials)
    }

    @Test
    fun güçlüTekKullanıcıAdıKalıyor() {
        assertEquals(listOf(0), FormParser.parse(listOf(FieldInfo(inputType = textEmail))).of(FieldKind.USERNAME))
        assertEquals(
            listOf(0),
            FormParser.parse(listOf(FieldInfo(inputType = text, idEntry = "username"))).of(FieldKind.USERNAME),
        )
        assertEquals(
            listOf(0),
            FormParser.parse(listOf(html("type" to "text", "autocomplete" to "username"))).of(FieldKind.USERNAME),
        )
    }

    @Test
    fun zayıfKutularGüçlüParolanınYanındaKalıyor() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Müşteri numarası"),
                FieldInfo(inputType = numberPassword, hint = "Şifre"),
            ),
        )
        assertEquals(listOf(0), form.of(FieldKind.USERNAME))
        assertEquals(listOf(1), form.of(FieldKind.PASSWORD))
    }

    @Test
    fun parolaBaşkaÇerçevedeyseZayıfKullanıcıAdıKalmıyor() {
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = text, hint = "Kullanıcı adı", frameDomain = "reklam.example"),
                FieldInfo(inputType = textPassword, frameDomain = "giris.example"),
            ),
        )
        assertEquals(emptyList<Int>(), form.of(FieldKind.USERNAME))
    }

    // Son incelemenin bulguları (2026-12-06).

    @Test
    fun düzEditTextGirişKutusuOlarakKalıyor() {
        // inputType verilmemiş EditText'in varsayılanı TEXT | MULTI_LINE.
        val plain = 0x20001
        val byId = FormParser.parse(
            listOf(FieldInfo(inputType = plain, idEntry = "username"), FieldInfo(inputType = textPassword)),
        )
        assertEquals(listOf(0), byId.of(FieldKind.USERNAME))
        val bare = FormParser.parse(listOf(FieldInfo(inputType = plain), FieldInfo(inputType = textPassword)))
        assertEquals(listOf(0), bare.of(FieldKind.USERNAME))
        // Yanında parola yoksa düz çok satırlı kutu tek başına giriş değil.
        val lone = FormParser.parse(listOf(FieldInfo(inputType = plain, idEntry = "username")))
        assertFalse(lone.hasCredentials)
        // TikTok'un mesaj ve yorum kutuları (0x20001) yine öneri almıyor.
        assertNull(kind(FieldInfo(inputType = plain, hint = "Mesaj...")))
        assertNull(kind(FieldInfo(inputType = plain, hint = "Yorum ekleyin...")))
        // İpucunda yalnızca "kullanıcı" geçiyorsa tahmin zayıf; formda öneri yok.
        assertFalse(FormParser.parse(listOf(FieldInfo(inputType = plain, hint = "furkan adlı kullanıcıya yaz"))).hasCredentials)
    }

    @Test
    fun olumsuzSözcükBirleşikKelimedeAranmıyor() {
        // "No" + "Telefon" birleşince "note" ile başlıyordu.
        val form = FormParser.parse(
            listOf(
                FieldInfo(inputType = number, hint = "TC Kimlik No / Telefon"),
                FieldInfo(inputType = textPassword),
            ),
        )
        assertEquals(listOf(0), form.of(FieldKind.USERNAME))
        assertEquals(FieldKind.USERNAME, kind(FieldInfo(inputType = text, hint = "Kimlik No / Telefon / E-posta")))
    }

    @Test
    fun görünenYazıdakiOlumsuzSözcükKimliğiEzmiyor() {
        assertEquals(
            FieldGuess(FieldKind.USERNAME, true),
            guess(html("type" to "text", "name" to "username", "placeholder" to "Username (not your email)")),
        )
        // Kimlikteki olumsuz sözcük yine kapatıyor.
        assertNull(kind(html("type" to "text", "name" to "comment_user", "placeholder" to "Kullanıcı")))
    }

    @Test
    fun webKutusundaGörselKabulİşaretiSayılmıyor() {
        val field = html("type" to "password").copy(acceptsRichContent = true)
        assertEquals(FieldKind.PASSWORD, kind(field))
    }

    // Adsız kart formu (Migros ölçümü, Android 13).

    private fun migrosFormFields(): List<FieldInfo> = listOf(
        FieldInfo(left = 42, top = 289, width = 996, height = 168, className = "android.widget.EditText"),
        FieldInfo(left = 42, top = 478, width = 996, height = 168, className = "android.widget.EditText"),
        FieldInfo(left = 42, top = 667, width = 996, height = 168, className = "android.widget.EditText"),
        FieldInfo(
            left = 734,
            top = 856,
            width = 304,
            height = 168,
            className = "android.widget.EditText",
            inputType = textPassword,
        ),
        FieldInfo(left = 388, top = 856, width = 304, height = 168, className = null),
        FieldInfo(left = 42, top = 856, width = 304, height = 168, className = null),
    )

    @Test
    fun adsızMigrosFormundaCvvGüvenlikKoduParolaYok() {
        val form = FormParser.parse(migrosFormFields())

        assertTrue(form.hasCard)
        assertFalse(form.hasCredentials)
        assertEquals(listOf(3), form.of(FieldKind.CARD_SECURITY_CODE))
        assertEquals(emptyList<Int>(), form.of(FieldKind.CARD_EXP_MONTH))
        assertEquals(emptyList<Int>(), form.of(FieldKind.CARD_EXP_YEAR))
        assertEquals(emptyList<Int>(), form.of(FieldKind.CARD_NUMBER))
        assertEquals(listOf(0, 1, 2), form.unlabeledWide)
        // SaveInfo kurulmaz: parola ve yeni parola alanı kalmamalı.
        assertEquals(emptyList<Int>(), form.of(FieldKind.PASSWORD))
        assertEquals(emptyList<Int>(), form.of(FieldKind.NEW_PASSWORD))
        assertEquals(emptyList<Int>(), form.of(FieldKind.USERNAME))
        assertEquals(listOf(3), form.cardIndices)
    }

    @Test
    fun adsızFormdaTekGenişAlanKartNumarasıOlur() {
        val fields = listOf(
            FieldInfo(left = 42, top = 400, width = 996, height = 168, className = "android.widget.EditText"),
            FieldInfo(left = 42, top = 600, width = 477, height = 168, className = "android.widget.EditText"),
            FieldInfo(
                left = 561,
                top = 600,
                width = 477,
                height = 168,
                className = "android.widget.EditText",
                inputType = numberPassword,
            ),
        )
        val form = FormParser.parse(fields)

        assertTrue(form.hasCard)
        assertFalse(form.hasCredentials)
        assertEquals(listOf(0), form.of(FieldKind.CARD_NUMBER))
        assertEquals(listOf(1), form.of(FieldKind.CARD_EXPIRY))
        assertEquals(listOf(2), form.of(FieldKind.CARD_SECURITY_CODE))
        assertEquals(emptyList<Int>(), form.unlabeledWide)
    }

    @Test
    fun adsızFormdaYazılabilirAyVeYılTanınıyor() {
        val fields = migrosFormFields().toMutableList()
        fields[4] = fields[4].copy(className = "android.widget.EditText")
        fields[5] = fields[5].copy(className = "android.widget.EditText")

        val form = FormParser.parse(fields)

        assertEquals(listOf(5), form.of(FieldKind.CARD_EXP_MONTH))
        assertEquals(listOf(4), form.of(FieldKind.CARD_EXP_YEAR))
        assertEquals(listOf(3), form.of(FieldKind.CARD_SECURITY_CODE))
        assertEquals(listOf(0, 1, 2), form.unlabeledWide)
        assertFalse(form.hasCredentials)
    }

    @Test
    fun adsızGirişFormlarıEskiDavranışınıKoruyor() {
        val vertical = FormParser.parse(
            listOf(
                FieldInfo(left = 42, top = 200, width = 996, height = 168, className = "android.widget.EditText", inputType = text),
                FieldInfo(left = 42, top = 400, width = 996, height = 168, className = "android.widget.EditText", inputType = textPassword),
            ),
        )
        assertFalse(vertical.hasCard)
        assertTrue(vertical.hasCredentials)
        assertEquals(listOf(0), vertical.of(FieldKind.USERNAME))
        assertEquals(listOf(1), vertical.of(FieldKind.PASSWORD))
        assertEquals(emptyList<Int>(), vertical.unlabeledWide)

        val sideBySide = FormParser.parse(
            listOf(
                FieldInfo(left = 42, top = 400, width = 477, height = 168, className = "android.widget.EditText", inputType = text),
                FieldInfo(left = 561, top = 400, width = 477, height = 168, className = "android.widget.EditText", inputType = textPassword),
            ),
        )
        assertFalse(sideBySide.hasCard)
        assertEquals(listOf(0), sideBySide.of(FieldKind.USERNAME))
        assertEquals(listOf(1), sideBySide.of(FieldKind.PASSWORD))

        val doublePassword = FormParser.parse(
            listOf(
                FieldInfo(left = 42, top = 200, width = 996, height = 168, className = "android.widget.EditText", inputType = text),
                FieldInfo(left = 42, top = 400, width = 477, height = 168, className = "android.widget.EditText", inputType = textPassword),
                FieldInfo(left = 561, top = 400, width = 477, height = 168, className = "android.widget.EditText", inputType = textPassword),
            ),
        )
        assertFalse(doublePassword.hasCard)
        assertEquals(listOf(0), doublePassword.of(FieldKind.USERNAME))
        assertEquals(listOf(1, 2), doublePassword.of(FieldKind.PASSWORD))

        val nameRowThenLogin = FormParser.parse(
            listOf(
                FieldInfo(left = 42, top = 200, width = 477, height = 168, className = "android.widget.EditText", inputType = text),
                FieldInfo(left = 561, top = 200, width = 477, height = 168, className = "android.widget.EditText", inputType = text),
                FieldInfo(left = 42, top = 400, width = 996, height = 168, className = "android.widget.EditText", inputType = text),
                FieldInfo(left = 42, top = 600, width = 996, height = 168, className = "android.widget.EditText", inputType = textPassword),
            ),
        )
        assertFalse(nameRowThenLogin.hasCard)
        assertEquals(listOf(2), nameRowThenLogin.of(FieldKind.USERNAME))
        assertEquals(listOf(3), nameRowThenLogin.of(FieldKind.PASSWORD))

        // Geniş "ad" + [e-posta | parola] satırı kart sayılmaz; parola PASSWORD kalır.
        val wideNameEmailPasswordRow = FormParser.parse(
            listOf(
                FieldInfo(left = 42, top = 400, width = 996, height = 168, className = "android.widget.EditText", inputType = text),
                FieldInfo(left = 42, top = 600, width = 477, height = 168, className = "android.widget.EditText", inputType = textEmail),
                FieldInfo(left = 561, top = 600, width = 477, height = 168, className = "android.widget.EditText", inputType = textPassword),
            ),
        )
        assertFalse(wideNameEmailPasswordRow.hasCard)
        assertTrue(wideNameEmailPasswordRow.hasCredentials)
        assertEquals(listOf(1), wideNameEmailPasswordRow.of(FieldKind.USERNAME))
        assertEquals(listOf(2), wideNameEmailPasswordRow.of(FieldKind.PASSWORD))
        assertEquals(emptyList<Int>(), wideNameEmailPasswordRow.unlabeledWide)

        // Geniş e-posta + [düz | parola] satırı kart sayılmaz; parola PASSWORD kalır.
        val wideEmailPlainPasswordRow = FormParser.parse(
            listOf(
                FieldInfo(left = 42, top = 400, width = 996, height = 168, className = "android.widget.EditText", inputType = textEmail),
                FieldInfo(left = 42, top = 600, width = 477, height = 168, className = "android.widget.EditText", inputType = text),
                FieldInfo(left = 561, top = 600, width = 477, height = 168, className = "android.widget.EditText", inputType = textPassword),
            ),
        )
        assertFalse(wideEmailPlainPasswordRow.hasCard)
        assertTrue(wideEmailPlainPasswordRow.hasCredentials)
        assertEquals(listOf(0), wideEmailPlainPasswordRow.of(FieldKind.USERNAME))
        assertEquals(listOf(2), wideEmailPlainPasswordRow.of(FieldKind.PASSWORD))
        assertEquals(emptyList<Int>(), wideEmailPlainPasswordRow.unlabeledWide)

        // Alt alta 3 alanlı adsız giriş/kayıt formu (düz, düz, parola) kart sayılmaz.
        val threeStackedLogin = FormParser.parse(
            listOf(
                FieldInfo(left = 42, top = 200, width = 996, height = 168, className = "android.widget.EditText", inputType = text),
                FieldInfo(left = 42, top = 400, width = 996, height = 168, className = "android.widget.EditText", inputType = text),
                FieldInfo(left = 42, top = 600, width = 996, height = 168, className = "android.widget.EditText", inputType = textPassword),
            ),
        )
        assertFalse(threeStackedLogin.hasCard)
        assertTrue(threeStackedLogin.hasCredentials)
        assertEquals(listOf(1), threeStackedLogin.of(FieldKind.USERNAME))
        assertEquals(listOf(2), threeStackedLogin.of(FieldKind.PASSWORD))
        assertEquals(emptyList<Int>(), threeStackedLogin.unlabeledWide)
    }

    @Test
    fun başkaGruptaGirişVarkenAdsızKartKutusuKullanıcıAdıOlmaz() {
        val fields = migrosFormFields().map { it.copy(group = 1, inputType = if (it.inputType == 0) text else it.inputType) } +
            listOf(
                FieldInfo(inputType = textPassword, group = 2),
            )
        val form = FormParser.parse(fields)

        assertEquals(emptyList<Int>(), form.of(FieldKind.USERNAME))
        assertEquals(listOf(6), form.of(FieldKind.PASSWORD))
        assertEquals(listOf(3), form.of(FieldKind.CARD_SECURITY_CODE))
        assertEquals(listOf(0, 1, 2), form.unlabeledWide)
        // Çerçeve süzmesi unlabeledWide'ı düşürmemeli.
        assertEquals(listOf(0, 1, 2), CredentialFrame.restrict(form, fields).form.unlabeledWide)
    }

    @Test
    fun yalnızYeniParolaİsteyenFormdaGirişÖnerilmez() {
        // Doldurulan yalnızca kullanıcı adı ve giriş parolasıdır; yeni parola
        // alanında öneri çıksa dokununca hiçbir şey dolmazdı.
        val onlyNew = FormParser.parse(listOf(FieldInfo(autofillHints = listOf("newPassword"))))
        assertTrue(onlyNew.hasCredentials)
        assertFalse(onlyNew.hasFillableCredentials)

        val signUp = FormParser.parse(
            listOf(
                FieldInfo(autofillHints = listOf("username")),
                FieldInfo(autofillHints = listOf("newPassword")),
            ),
        )
        assertTrue(signUp.hasFillableCredentials)

        val login = FormParser.parse(listOf(FieldInfo(autofillHints = listOf("password"))))
        assertTrue(login.hasFillableCredentials)
    }
}
