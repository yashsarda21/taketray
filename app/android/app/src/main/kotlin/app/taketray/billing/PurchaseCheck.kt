package app.taketray.billing

import java.security.KeyFactory
import java.security.PublicKey
import java.security.Signature
import java.security.spec.X509EncodedKeySpec
import java.util.Base64

/** Whether Google Play really signed a purchase (D-229). */
fun interface PurchaseCheck {
    fun verify(
        originalJson: String,
        signature: String,
    ): Boolean
}

/**
 * Google Play's purchase signature: RSA with SHA1withRSA over the purchase's
 * JSON, checked with the app's Play licence public key (X.509, Base64,
 * [PlayLicenceKey]). Any failure (bad key, bad Base64, bad signature) is
 * false, never a throw. The placeholder key parses as no key, so it verifies
 * nothing.
 */
class SignatureCheck(
    publicKeyBase64: String,
) : PurchaseCheck {
    private val key: PublicKey? =
        try {
            KeyFactory.getInstance("RSA").generatePublic(X509EncodedKeySpec(Base64.getDecoder().decode(publicKeyBase64.trim())))
        } catch (e: Exception) {
            null
        }

    override fun verify(
        originalJson: String,
        signature: String,
    ): Boolean {
        val publicKey = key ?: return false
        if (signature.isEmpty()) return false
        return try {
            val verifier = Signature.getInstance("SHA1withRSA")
            verifier.initVerify(publicKey)
            verifier.update(originalJson.toByteArray(Charsets.UTF_8))
            verifier.verify(Base64.getDecoder().decode(signature))
        } catch (e: Exception) {
            false
        }
    }
}
