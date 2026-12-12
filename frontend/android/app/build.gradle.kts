import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Kunci upload untuk build release, dibaca dari android/key.properties
// (tidak di-commit; format di README). Tanpa file itu, release ditandatangani
// dengan debug key: bisa dipasang untuk uji, tetapi ditolak Play Store.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}
val hasReleaseKeystore = keystorePropertiesFile.exists()

// Nilai --dart-define dari `flutter build`/`flutter run` (dikirim Flutter
// sebagai daftar base64 dipisah koma).
val dartDefines: Map<String, String> =
    (project.findProperty("dart-defines") as String?)
        ?.split(",")
        ?.filter { it.isNotBlank() }
        ?.associate { encoded ->
            val pair = String(Base64.getDecoder().decode(encoded), Charsets.UTF_8)
                .split("=", limit = 2)
            pair[0] to pair.getOrElse(1) { "" }
        }
        ?: emptyMap()

// HTTP tanpa enkripsi (cleartext) hanya untuk pengembangan. Aturannya sama
// dengan ApiConstants.allowCustomBaseUrl: build release dengan SERFIX_API_URL
// HTTPS (build produksi, alamat server terkunci) melarang cleartext, sehingga
// token dan password tidak pernah terkirim tanpa enkripsi. Debug/profile, dan
// release tanpa SERFIX_API_URL (uji di HP lewat IP LAN), tetap mengizinkannya.
val serfixApiUrl = dartDefines["SERFIX_API_URL"].orEmpty().trim()
val releaseAllowsCleartext = serfixApiUrl.isEmpty() ||
    dartDefines["SERFIX_ALLOW_CUSTOM_API"] == "true" ||
    !serfixApiUrl.startsWith("https://", ignoreCase = true)
if (serfixApiUrl.startsWith("http://", ignoreCase = true)) {
    logger.warn(
        "SerFix: SERFIX_API_URL memakai HTTP tanpa enkripsi. " +
            "Gunakan HTTPS untuk build yang dipakai pengguna.",
    )
}

fun requireKeystoreProperty(name: String): String =
    keystoreProperties.getProperty(name)?.takeIf { it.isNotBlank() }
        ?: throw GradleException("android/key.properties tidak berisi '$name'.")

android {
    namespace = "id.serfix.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "id.serfix.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Debug & profile: cleartext diizinkan (server lokal Laragon/LAN).
        manifestPlaceholders["usesCleartextTraffic"] = "true"
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = file(requireKeystoreProperty("storeFile"))
                storePassword = requireKeystoreProperty("storePassword")
                keyAlias = requireKeystoreProperty("keyAlias")
                keyPassword = requireKeystoreProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            manifestPlaceholders["usesCleartextTraffic"] = releaseAllowsCleartext.toString()
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "SerFix: android/key.properties tidak ditemukan; build release " +
                        "ditandatangani dengan debug key (tidak dapat diunggah ke Play Store).",
                )
                signingConfigs.getByName("debug")
            }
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
