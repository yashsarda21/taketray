package app.taketray.billing

import java.security.KeyFactory
import java.security.interfaces.RSAPublicKey
import java.security.spec.X509EncodedKeySpec
import java.util.Base64
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume
import org.junit.Test

/**
 * The committed Play licence key (D-229). Until Task 17 it is the
 * placeholder, which verifies nothing, so a release build that still holds it
 * unlocks no one; Task 14's release check finds it by its full name.
 */
class PlayLicenceKeyTest {
    @Test
    fun `the committed key parses as an RSA public key`() {
        // Skipped until Task 17 commits the real key (R15-18).
        Assume.assumeFalse("the placeholder key is still committed", PlayLicenceKey.isPlaceholder)

        val key = KeyFactory.getInstance("RSA").generatePublic(X509EncodedKeySpec(Base64.getDecoder().decode(PlayLicenceKey.BASE64.trim())))
        assertTrue(key is RSAPublicKey)
        assertTrue("Play's licence keys are 2048-bit", (key as RSAPublicKey).modulus.bitLength() >= 2048)
    }

    @Test
    fun `the placeholder is named so the release check can find it`() {
        // F14: the main code holds only BASE64, and finds the placeholder by
        // its prefix, so the full name below (which the release check greps
        // the dex and the source for) is never in main code twice.
        assertEquals(PlayLicenceKey.BASE64.startsWith("TAKETRAY_PLACEHOLDER_"), PlayLicenceKey.isPlaceholder)
        if (PlayLicenceKey.isPlaceholder) {
            assertEquals("TAKETRAY_PLACEHOLDER_PLAY_LICENCE_KEY", PlayLicenceKey.BASE64)
        }
        // The placeholder verifies nothing: a release build with it unlocks no one.
        assertFalse(SignatureCheck("TAKETRAY_PLACEHOLDER_PLAY_LICENCE_KEY").verify("{}", "c2lnbmF0dXJl"))
    }
}
