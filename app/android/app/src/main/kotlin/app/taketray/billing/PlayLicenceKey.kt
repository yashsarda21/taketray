package app.taketray.billing

/**
 * The app's Google Play licence public key (Play Console › Monetize ›
 * Monetization setup › Licensing), X.509 in Base64. It is public, so it is
 * committed (Task 17, R15-18).
 *
 * Until then [BASE64] is a placeholder, which [SignatureCheck] cannot parse,
 * so a build with it verifies no purchase and unlocks no one. Task 14's
 * release check fails on the placeholder's full name. That name appears in
 * main code only here, as [BASE64]'s value; [isPlaceholder] finds it by its
 * prefix, so no second copy stays in the release dex once the real key is in
 * (pre-flight F14).
 */
object PlayLicenceKey {
    const val BASE64 = "TAKETRAY_PLACEHOLDER_PLAY_LICENCE_KEY"

    val isPlaceholder: Boolean = BASE64.startsWith("TAKETRAY_PLACEHOLDER_")
}
