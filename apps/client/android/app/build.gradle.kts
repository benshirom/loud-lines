plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.benshirom.loudlines"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        // Needed for addFirebaseConfig, which adds the Firebase settings as resources.
        resValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Final app ID. It can never change after the app is published.
        applicationId = "com.benshirom.loudlines"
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
        addFirebaseConfig(this)
    }

    buildTypes {
        release {
            // Release signing is set up before the Play closed test (Phase 8). Debug keys for now.
            signingConfig = signingConfigs.getByName("debug")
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
    // Push messages that wake the home screen widget (spike S3, decision 0005).
    implementation(platform("com.google.firebase:firebase-bom:35.3.0"))
    implementation("com.google.firebase:firebase-messaging")
}

/**
 * Turns google-services.json into the string resources Firebase reads at start,
 * instead of the Google Services plugin. The file lives outside the repo
 * (default C:\dev\secrets, or the LL_GOOGLE_SERVICES path). Without it the app
 * still builds, as in CI, but has no push.
 */
fun addFirebaseConfig(config: com.android.build.api.dsl.ApplicationDefaultConfig) {
    val path = System.getenv("LL_GOOGLE_SERVICES") ?: "C:\\dev\\secrets\\google-services.json"
    val file = File(path)
    if (!file.exists()) {
        logger.warn("No $path: building without Firebase push.")
        return
    }
    @Suppress("UNCHECKED_CAST")
    val json = groovy.json.JsonSlurper().parse(file) as Map<String, Any>
    val project = json["project_info"] as Map<String, Any>
    val client = (json["client"] as List<Map<String, Any>>).first { entry ->
        val info = entry["client_info"] as Map<String, Any>
        val android = info["android_client_info"] as Map<String, Any>
        android["package_name"] == "com.benshirom.loudlines"
    }
    val info = client["client_info"] as Map<String, Any>
    val apiKey = (client["api_key"] as List<Map<String, Any>>).first()["current_key"] as String
    config.resValue("string", "google_app_id", info["mobilesdk_app_id"] as String)
    config.resValue("string", "gcm_defaultSenderId", project["project_number"] as String)
    config.resValue("string", "project_id", project["project_id"] as String)
    config.resValue("string", "google_api_key", apiKey)
}
