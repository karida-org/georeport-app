import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing is optional: CI writes the upload key's details and
// passwords to android/key.properties, and tool/build_android_release.sh
// passes the password through the environment. Without a password the build
// falls back to debug signing (installable for early testers, not accepted
// by app stores); both callers check the signer afterwards.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

fun keystoreProperty(name: String): String =
    keystoreProperties.getProperty(name)
        ?: error("android/key.properties is missing '$name'")

val uploadStorePassword: String? =
    keystoreProperties.getProperty("storePassword")
        ?: System.getenv("GEOREPORT_UPLOAD_STORE_PASSWORD")?.ifEmpty { null }

android {
    namespace = "org.georeport"
    // flutter_secure_storage 11 needs a newer compile SDK and minSdk than
    // Flutter's defaults.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications uses java.time; desugaring backports
        // it below API 26.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Final: Google Play never lets an app change it.
        applicationId = "org.georeport"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (uploadStorePassword != null && keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword") ?: uploadStorePassword
                storeFile = file(keystoreProperty("storeFile"))
                storePassword = uploadStorePassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
