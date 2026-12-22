package io.github.aaudraa.keykey

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DocumentFilesTest {
    @Test
    fun `yazmadan önce boyutu 0 olan belge başarısız kayıtta silinir`() {
        assertTrue(DocumentFiles.shouldDeleteAfterFailedSave(0L))
    }

    @Test
    fun `önceden dolu olan belge başarısız kayıtta silinmez`() {
        assertFalse(DocumentFiles.shouldDeleteAfterFailedSave(1L))
        assertFalse(DocumentFiles.shouldDeleteAfterFailedSave(4096L))
        assertFalse(DocumentFiles.shouldDeleteAfterFailedSave(Long.MAX_VALUE))
    }

    @Test
    fun `boyutu bilinemeyen ya da negatif bildirilen belge silinmez`() {
        assertFalse(DocumentFiles.shouldDeleteAfterFailedSave(null))
        assertFalse(DocumentFiles.shouldDeleteAfterFailedSave(-1L))
    }
}
