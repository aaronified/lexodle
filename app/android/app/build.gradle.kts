plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.aaronified.lexodle"
    // flutter_local_notifications and androidx.core 1.19 compile against API 37
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // ota_update's own build needs core library desugaring of the app
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "io.github.aaronified.lexodle"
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

    packaging {
        jniLibs {
            // native libraries are deflated in the APK, so the download is smaller;
            // Android unpacks them when it installs
            useLegacyPackaging = true
            // CI and release build for ARM only (--target-platform), but the Flutter
            // plugin's abiFilters still keep the x86_64 libraries of plugins, and such
            // an APK would install on an x86_64 device and crash for want of Flutter's.
            // Excluded only when the build leaves x86_64 out, so `flutter run` on an
            // x86_64 emulator keeps them.
            val targets = (project.findProperty("target-platform") as String?)?.split(",")
            if (targets != null && "android-x64" !in targets) {
                excludes += listOf("lib/x86/**", "lib/x86_64/**")
            }
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            // The code shrinker (R8) stays off: with it on, the release build lost a
            // method of the shared_preferences plugin (getAll), so nothing was ever
            // saved or read and all progress was gone at the next start. Debug
            // builds do not shrink, which is why only the release build failed.
            isMinifyEnabled = false
            isShrinkResources = false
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.2.0")
}
