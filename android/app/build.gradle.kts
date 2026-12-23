import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Signature de publication : android/key.properties (jamais commité) indique la
// clé d'envoi (storeFile, storePassword, keyAlias, keyPassword). Sans ce fichier,
// la version release est signée avec la clé de debug (APK de test uniquement).
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.hdeveloppement.nexabrowser"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // Identifiant définitif : il ne pourra plus changer une fois l'app publiée
        applicationId = "com.hdeveloppement.nexabrowser"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Tous les schémas de signature : certains installateurs (anciens Huawei
        // EMUI) refusent un APK signé avec le seul schéma v2.
        getByName("debug") {
            enableV1Signing = true
            enableV2Signing = true
            enableV3Signing = true
        }
        if (keystorePropertiesFile.exists()) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                enableV1Signing = true
                enableV2Signing = true
                enableV3Signing = true
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(
                if (keystorePropertiesFile.exists()) "release" else "debug",
            )
        }
    }

    packaging {
        // Bibliothèques natives compressées dans l'APK : fichier presque deux fois
        // plus léger à télécharger (données mobiles), extraites à l'installation.
        jniLibs {
            useLegacyPackaging = true
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // NotificationCompat, ServiceCompat, FileProvider (téléchargements)
    implementation("androidx.core:core-ktx:1.13.1")
    // Tests JVM du moteur de téléchargement : ./gradlew :app:testDebugUnitTest
    testImplementation("junit:junit:4.13.2")
}
