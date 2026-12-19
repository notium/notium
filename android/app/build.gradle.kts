import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Clé de signature des versions publiées : android/key.properties (ignoré par
// git) donne storeFile, storePassword, keyAlias et keyPassword. Sans ce
// fichier (CI, développement), la version release est signée avec la clé de
// debug.
val releaseKey = rootProject.file("key.properties").takeIf { it.exists() }?.let { file ->
    Properties().apply { file.inputStream().use { load(it) } }
}

// Variante « Notium dev » (demande de Bertrand du 19/12/2026) : construite
// avec --dart-define=NOTIUM_CHANNEL=dev, elle prend un autre identifiant, un
// autre nom et un autre logo, et s'installe donc à côté de la version stable
// avec ses propres données. Flutter transmet les --dart-define à Gradle dans
// la propriété dart-defines, en base64 séparés par des virgules.
val dartDefines: Map<String, String> =
    (project.findProperty("dart-defines") as String?).orEmpty()
        .split(",")
        .filter { it.isNotBlank() }
        .map { String(Base64.getDecoder().decode(it)) }
        .mapNotNull { define ->
            define.split("=", limit = 2).takeIf { it.size == 2 }?.let { it[0] to it[1] }
        }
        .toMap()
val devChannel = dartDefines["NOTIUM_CHANNEL"] == "dev"

android {
    namespace = "org.notium.notium"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = if (devChannel) "org.notium.notium.dev" else "org.notium.notium"
        manifestPlaceholders["appLabel"] = if (devChannel) "Notium dev" else "Notium"
        manifestPlaceholders["appIcon"] =
            if (devChannel) "@mipmap/ic_launcher_dev" else "@mipmap/ic_launcher"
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
    }

    signingConfigs {
        if (releaseKey != null) {
            create("release") {
                storeFile = file(releaseKey.getProperty("storeFile"))
                storePassword = releaseKey.getProperty("storePassword")
                keyAlias = releaseKey.getProperty("keyAlias")
                keyPassword = releaseKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(
                if (releaseKey != null) "release" else "debug",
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
