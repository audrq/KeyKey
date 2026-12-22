package io.github.aaudraa.keykey.autofill

/**
 * Doldurma isteğinin güvenilir bir çağırandan gelip gelmediği.
 *
 * Doldurma ekranını açan `PendingIntent` değiştirilebilir olmak zorundadır
 * (sistem kimlik doğrulama sonucunu niyete ekler) ve içindeki yapıyı
 * (`AssistStructure`) sistem değil, ekranı başlatan uygulama taşır. O uygulama
 * yapının paket adını ve site alanını istediği gibi yazabilir: bir sahte
 * uygulama IntentSender'ı tutup kendi etkinliğinden, yapıyı Chrome ya da bir
 * banka uygulaması gibi göstererek gönderirse KeyKey gerçek uygulamanın
 * imzasını doğrular ve kayıtlı parolayı sahte uygulamaya doldurur.
 *
 * Sistemin bildirdiği çağıran paket ([callingPackage]) ise sonucu alacak
 * etkinliğindir ve uygulama bunu değiştiremez. Bu yüzden forma ancak çağıran
 * paket formun paketiyle ([formPackage]) aynıysa güvenilir.
 *
 * [callingPackage] null ya da boşsa güvenilmez: olağan doldurma akışı ekranı
 * her zaman `startIntentSenderForResult` ile açar, dolayısıyla çağıran paket
 * dolu olur. Boş paketler de eşit sayılmaz.
 */
internal object AutofillCaller {
    fun trusted(callingPackage: String?, formPackage: String): Boolean =
        !callingPackage.isNullOrEmpty() && callingPackage == formPackage
}
