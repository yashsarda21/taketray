import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing (D-239). The owner's upload key is described by
// app/android/key.properties (git-ignored, with the keystore outside the
// repository): storeFile, storePassword, keyAlias, keyPassword. See
// docs/dev-setup.md, "Release signing and uploads".
// The Gradle property taketrayKeyProperties points at another file; the
// release signing test (tool/android_test) uses it so it never touches a
// real key.properties.
val keyPropertiesFile = providers.gradleProperty("taketrayKeyProperties").orNull
    ?.let { file(it) } ?: rootProject.file("key.properties")
val hasUploadKey = keyPropertiesFile.isFile
val uploadKeyProperties = Properties().apply {
    if (hasUploadKey) keyPropertiesFile.inputStream().use { load(it) }
}
// Only tool/check_release_permissions sets this: it builds a release to read
// its manifest and dex, which no one installs, and has no upload key.
val releaseCheckOnly = System.getenv("TAKETRAY_RELEASE_CHECK_ONLY") == "1"
val uploadKeyFields = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")

android {
    namespace = "app.taketray"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        // BuildConfig.DEBUG: the quiet rule's debug log line (D-110) is
        // guarded by it, so it is not in the release build.
        buildConfig = true
    }

    defaultConfig {
        applicationId = "app.taketray"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 30 // Android 11 is the minimum supported version
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Launcher name for release and profile; the debug build type overrides it.
        // (Set here, not on release: Flutter's profile type does not inherit it.)
        manifestPlaceholders["appLabel"] = "TakeTray"
        // Patrol on-device tests (docs/dev-setup.md).
        testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"
        testInstrumentationRunnerArguments["clearPackageData"] = "true"
    }

    testOptions {
        execution = "ANDROIDX_TEST_ORCHESTRATOR"
        // Robolectric unit tests (tool/test_android, D-67) read the merged
        // manifest and resources.
        unitTests.isIncludeAndroidResources = true
    }

    signingConfigs {
        if (hasUploadKey) {
            // A missing field is reported when a release is built (below), by
            // name; configuring leniently keeps debug builds and
            // tool/test_android working with a half-written file.
            create("upload") {
                uploadKeyProperties.getProperty("storeFile")?.let { storeFile = rootProject.file(it) }
                storePassword = uploadKeyProperties.getProperty("storePassword")
                keyAlias = uploadKeyProperties.getProperty("keyAlias")
                keyPassword = uploadKeyProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            // Debug builds (flutter run, Patrol) are a second app, so Patrol's
            // clearPackageData can never wipe the real app.taketray data (D-52).
            applicationIdSuffix = ".dev"
            manifestPlaceholders["appLabel"] = "TakeTray Dev"
        }
        release {
            // The upload key signs a release. Without it, only the release
            // permission check signs with the debug key; any other release
            // build fails first (preReleaseBuild, below). Debug and TakeTray
            // Dev keep the debug key (D-239).
            signingConfig = when {
                hasUploadKey -> signingConfigs.getByName("upload")
                releaseCheckOnly -> signingConfigs.getByName("debug")
                else -> null
            }
        }
    }
}

// Every release APK and bundle task (package*Release, bundle*Release,
// sign*Release and AGP's signReleaseBundle) depends on preReleaseBuild, so the
// rule runs there, first, and never at configuration time: debug builds,
// tool/test_android and Patrol need no upload key (D-239, pre-flight F15).
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        if (hasUploadKey) {
            val missing = uploadKeyFields.filter { uploadKeyProperties.getProperty(it).isNullOrBlank() }
            if (missing.isNotEmpty()) {
                throw GradleException(
                    "app/android/key.properties is missing: ${missing.joinToString(", ")}. " +
                        "It needs storeFile, storePassword, keyAlias and keyPassword; " +
                        "see docs/dev-setup.md, \"Release signing and uploads\"."
                )
            }
        } else if (releaseCheckOnly) {
            // Only the release check's APK may be debug-signed: a bundle is
            // what goes to Play, so the variable never signs one (even when it
            // is left in the owner's shell and flutter build appbundle is run
            // by hand).
            val bundleTasks = setOf("bundleRelease", "signReleaseBundle")
            if (gradle.taskGraph.allTasks.any { it.name in bundleTasks }) {
                throw GradleException(
                    "TAKETRAY_RELEASE_CHECK_ONLY=1 never signs a bundle with the debug key; " +
                        "a bundle needs app/android/key.properties (storeFile, storePassword, keyAlias, keyPassword); " +
                        "see docs/dev-setup.md, \"Release signing and uploads\" (D-239)."
                )
            }
            println("Release signed with the debug key for tool/check_release_permissions only (D-239)")
        } else {
            throw GradleException(
                "Release signing needs app/android/key.properties (storeFile, storePassword, keyAlias, keyPassword); " +
                    "see docs/dev-setup.md, \"Release signing and uploads\". " +
                    "TakeTray never signs a release with the debug key (D-239)."
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// `tool/test_android -ProbolectricSdks=35` runs the Robolectric tests on one
// SDK level only, for quick iterations (robolectric.properties lists all four).
tasks.withType<Test>().configureEach {
    providers.gradleProperty("robolectricSdks").orNull?.let { systemProperty("robolectric.enabledSdks", it) }
}

// With unitTests.isIncludeAndroidResources, the unit-test package reads the
// merged assets folder, which Flutter's copyFlutterAssets<Variant> task also
// writes without declaring it; Gradle 9 refuses that, so order the two.
tasks.configureEach {
    val variant = Regex("package(\\w+)UnitTestForUnitTest").matchEntire(name)?.groupValues?.get(1)
    if (variant != null) dependsOn("copyFlutterAssets$variant")
}

dependencies {
    // The Pigeon code launches its async handlers on Dispatchers.Main, which
    // lives in this artifact. It already arrives through the Flutter embedding;
    // declared so the bridge never depends on that by accident.
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")

    // The launch splash (D-137): Theme.SplashScreen, installSplashScreen and
    // the exit listener. The compat library gives Android 11 the same look
    // (a still icon); Android 12+ animates it.
    implementation("androidx.core:core-splashscreen:1.0.1")

    // The files provider (D-147): androidx.core's FileProvider. It already
    // arrives through the Flutter embedding at this version; declared so the
    // bridge never depends on that by accident.
    implementation("androidx.core:core:1.13.1")

    // Google Play Billing Library (D-226): the subscription (D-170) is bought
    // and read through it, behind Pigeon. 8.3.0 is the newest 8.x; Play needs
    // PBL 8 or newer for new apps and updates from 31 Aug 2026. It merges one
    // permission, com.android.vending.BILLING (D-226).
    implementation("com.android.billingclient:billing-ktx:8.3.0")

    androidTestUtil("androidx.test:orchestrator:1.5.1")

    // Android unit tests on the JVM (tool/test_android, D-67). The SDK levels
    // they run on are in src/test/resources/robolectric.properties.
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.17")
    testImplementation("androidx.test:core:1.7.0")
}
