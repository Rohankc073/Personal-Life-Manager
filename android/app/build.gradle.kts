import java.net.URI
import java.security.MessageDigest

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val cactusVersion = "4.2.2"
val cactusAndroidArm64Sha256 = "c46f6455475f7af2c03490ad4f2723f5fe928c90096e1b23aaec4b00493b59ea"
val cactusAndroidArm64Url =
    "https://huggingface.co/Cactus-Compute/cactus/resolve/main/releases/$cactusVersion/android-arm64/libcactus.a"
val cactusAndroidArm64File =
    rootProject.file("../third_party/cactus/android-arm64/libcactus.a")

val fetchCactusAndroid by tasks.registering {
    outputs.file(cactusAndroidArm64File)
    onlyIf {
        if (!cactusAndroidArm64File.exists()) return@onlyIf true
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(cactusAndroidArm64File.readBytes())
            .joinToString("") { "%02x".format(it) }
        digest != cactusAndroidArm64Sha256
    }
    doLast {
        cactusAndroidArm64File.parentFile.mkdirs()
        val tmp = file("${cactusAndroidArm64File.absolutePath}.part")
        URI(cactusAndroidArm64Url).toURL().openStream().use { input ->
            tmp.outputStream().use { output -> input.copyTo(output) }
        }
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(tmp.readBytes())
            .joinToString("") { "%02x".format(it) }
        if (digest != cactusAndroidArm64Sha256) {
            tmp.delete()
            throw GradleException(
                "Cactus libcactus.a checksum mismatch: got $digest, expected $cactusAndroidArm64Sha256"
            )
        }
        tmp.renameTo(cactusAndroidArm64File)
    }
}

android {
    namespace = "com.anmolkhatiwada.personal_life_manager"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.anmolkhatiwada.personal_life_manager"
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

        externalNativeBuild {
            cmake {
                arguments += listOf("-DANDROID_STL=c++_static")
            }
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
        }
    }

    buildTypes {
        release {
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro")
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    lint {
        // AGP 9 lint crashes on image_picker_android's Java comments in release.
        // It does not affect app behavior; run lint separately when needed.
        checkReleaseBuilds = false
        abortOnError = false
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Hindi (Devanagari) OCR model for ML Kit.
    implementation("com.google.mlkit:text-recognition-devanagari:16.0.1")
}

tasks.matching {
    it.name.startsWith("configureCMake") || it.name == "preBuild"
}.configureEach {
    dependsOn(fetchCactusAndroid)
}
