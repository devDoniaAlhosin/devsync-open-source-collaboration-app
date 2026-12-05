plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

val hasGoogleServicesConfig =
    file("google-services.json").isFile ||
        fileTree("src").matching { include("**/google-services.json") }.files.isNotEmpty()

if (hasGoogleServicesConfig) {
    apply(plugin = "com.google.gms.google-services")
} else {
    logger.warn(
        "No google-services.json found; skipping the Google Services plugin. " +
            "The app will use its Dart Firebase options, but Google Services-generated " +
            "Android resources are unavailable.",
    )
}

android {
    namespace = "com.example.devsync_open_source_collaboration_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications (java.time APIs on older Android).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.devsync_open_source_collaboration_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // AGP 9 defaults resValues off; required for flavor resValue() app_name.
    buildFeatures {
        resValues = true
    }

    flavorDimensions += "tier"
    productFlavors {
        // No applicationIdSuffix: google-services.json only registers the base package.
        create("free") {
            dimension = "tier"
            resValue("string", "app_name", "DevSync")
        }
        create("pro") {
            dimension = "tier"
            resValue("string", "app_name", "DevSync Pro")
        }
    }

    // AGP 8+/9 can omit jni from the APK unless legacy packaging is used.
    // Without this, the device crashes with MissingLibraryException: libflutter.so.
    packaging {
        jniLibs {
            useLegacyPackaging = true
            // Huge debug-only Vulkan layer — skip to save disk/APK size.
            excludes += setOf("**/libVkLayer_khronos_validation.so")
        }
    }

    buildTypes {
        release {
            // Upload keystore still TODO — debug signing keeps `flutter run --release` working.
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
