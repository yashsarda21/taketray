package app.taketray.billing

import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.PrivateKey
import java.security.Signature
import java.util.Base64
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The purchase signature check (D-229): RSA, SHA1withRSA, an X.509 public key
 * in Base64, as Google Play signs a purchase's JSON with the app's licence
 * key. Any failure is false, never a throw. Plain JUnit: `java.security` and
 * `java.util.Base64` need no Android.
 */
class SignatureCheckTest {
    private val pair: KeyPair = rsaPair()
    private val other: KeyPair = rsaPair()
    private val publicKey = Base64.getEncoder().encodeToString(pair.public.encoded)
    private val json = """{"productId":"taketray_monthly","purchaseState":0,"purchaseToken":"t"}"""

    @Test
    fun `a signature made with the pair's private key verifies`() {
        assertTrue(SignatureCheck(publicKey).verify(json, sign(json, pair.private)))
        // The key may arrive with spaces or line breaks around it.
        assertTrue(SignatureCheck("  $publicKey\n").verify(json, sign(json, pair.private)))
    }

    @Test
    fun `changed JSON, another key, an empty or garbage signature - false`() {
        val check = SignatureCheck(publicKey)
        val signature = sign(json, pair.private)

        assertFalse("changed JSON", check.verify(json.replace("taketray_monthly", "taketray_yearly"), signature))
        assertFalse("one character more", check.verify("$json ", signature))
        assertFalse("signed with another key", check.verify(json, sign(json, other.private)))
        assertFalse("checked with another key", SignatureCheck(base64(other)).verify(json, signature))
        assertFalse("empty signature", check.verify(json, ""))
        assertFalse("not Base64", check.verify(json, "%%% not base64 %%%"))
        assertFalse("Base64 of garbage", check.verify(json, Base64.getEncoder().encodeToString(ByteArray(256) { 7 })))
        assertFalse("a cut signature", check.verify(json, signature.substring(0, signature.length / 2)))
    }

    @Test
    fun `a garbage key or bad Base64 - false, never a throw`() {
        val signature = sign(json, pair.private)
        for (key in listOf(
            "",
            "TAKETRAY_PLACEHOLDER_PLAY_LICENCE_KEY",
            "%%% not base64 %%%",
            Base64.getEncoder().encodeToString("not a key".toByteArray()),
            // The private key's bytes are valid Base64 but no X.509 public key.
            Base64.getEncoder().encodeToString(pair.private.encoded),
            // A key cut short.
            publicKey.substring(0, publicKey.length / 2),
        )) {
            assertFalse(key, SignatureCheck(key).verify(json, signature))
            assertFalse(key, SignatureCheck(key).verify("", ""))
        }
    }

    private fun base64(keyPair: KeyPair) = Base64.getEncoder().encodeToString(keyPair.public.encoded)

    private companion object {
        fun rsaPair(): KeyPair = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()

        fun sign(
            text: String,
            key: PrivateKey,
        ): String {
            val signer = Signature.getInstance("SHA1withRSA")
            signer.initSign(key)
            signer.update(text.toByteArray(Charsets.UTF_8))
            return Base64.getEncoder().encodeToString(signer.sign())
        }
    }
}
