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

// --------------------------------------------------------------------------
// Bloqueur de publicités : bibliothèque Rust (native/adblock, adblock-rust de
// Brave) compilée pour chaque architecture avec cargo-ndk, puis embarquée comme
// bibliothèque native (libnexa_adblock.so). Gradle ne la recompile que si le
// code Rust a changé.
// Prérequis : Rust (rustup), les cibles Android et cargo-ndk, voir le README.
val rustCrateDir = rootProject.file("../native/adblock")
val rustJniLibsDir = layout.buildDirectory.dir("rustJniLibs")

val buildRustAdblock by tasks.registering(Exec::class) {
    description = "Compile le moteur de blocage Rust pour Android"
    val home = System.getProperty("user.home")
    val cargo = file("$home/.cargo/bin/cargo").takeIf { it.exists() }?.path ?: "cargo"
    workingDir = rustCrateDir
    inputs.dir(rustCrateDir.resolve("src"))
    inputs.file(rustCrateDir.resolve("Cargo.toml"))
    inputs.file(rustCrateDir.resolve("Cargo.lock"))
    outputs.dir(rustJniLibsDir)
    doFirst {
        environment("ANDROID_NDK_HOME", android.ndkDirectory.absolutePath)
        environment("PATH", "$home/.cargo/bin" + File.pathSeparator + System.getenv("PATH"))
    }
    commandLine(
        cargo, "ndk",
        "-t", "arm64-v8a", "-t", "armeabi-v7a", "-t", "x86_64",
        "-P", "24",
        "-o", rustJniLibsDir.get().asFile.absolutePath,
        "build", "--release", "--lib",
    )
}

android.sourceSets.getByName("main").jniLibs.srcDir(rustJniLibsDir)
tasks.named("preBuild") { dependsOn(buildRustAdblock) }

flutter {
    source = "../.."
}

dependencies {
    // NotificationCompat, ServiceCompat, FileProvider (téléchargements)
    implementation("androidx.core:core-ktx:1.13.1")
    // Tests JVM du moteur de téléchargement : ./gradlew :app:testDebugUnitTest
    testImplementation("junit:junit:4.13.2")
}
