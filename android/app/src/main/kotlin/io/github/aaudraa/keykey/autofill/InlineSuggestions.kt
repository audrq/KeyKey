package io.github.aaudraa.keykey.autofill

import android.service.autofill.FillRequest

/**
 * Satır içi (klavye şeridi) önerinin ne zaman verileceğine karar verir.
 *
 * Kullanıcı kutuya basılı tutup elle "Otomatik doldur" istediğinde
 * (`FLAG_MANUAL_REQUEST`) klavye çoğu zaman kapalıdır. Yanıtta satır içi
 * görünüm verilirse sistem kutunun yanındaki menüyü (RemoteViews) göstermez;
 * klavye de kapalı olduğu için ekranda hiçbir öneri çıkmaz. Elle isteklerde
 * satır içi görünüm hiç verilmez ki sistem menüyü göstersin.
 */
internal object InlineSuggestions {
    fun shouldOffer(requestFlags: Int): Boolean =
        requestFlags and FillRequest.FLAG_MANUAL_REQUEST == 0
}
