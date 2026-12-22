package io.github.aaudraa.keykey.autofill

import android.service.autofill.FillRequest
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class InlineSuggestionsTest {
    @Test
    fun elleİstekteSatırİçiÖneriVerilmez() {
        assertFalse(InlineSuggestions.shouldOffer(FillRequest.FLAG_MANUAL_REQUEST))
        assertFalse(
            InlineSuggestions.shouldOffer(
                FillRequest.FLAG_MANUAL_REQUEST or FillRequest.FLAG_COMPATIBILITY_MODE_REQUEST,
            ),
        )
    }

    @Test
    fun olağanİstekteSatırİçiÖneriVerilir() {
        assertTrue(InlineSuggestions.shouldOffer(0))
        assertTrue(InlineSuggestions.shouldOffer(FillRequest.FLAG_COMPATIBILITY_MODE_REQUEST))
    }
}
