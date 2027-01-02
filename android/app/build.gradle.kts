plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Apply Firebase's Google Services plugin ONLY when the config file is present,
// so the app still builds before FCM is set up. To activate push notifications,
// drop android/app/google-services.json in (Firebase Console -> Android app).
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// Google Play's copy (v1.12.44), built with
//   flutter build appbundle --android-project-arg=playStore=true
//     --dart-define=PLAY_STORE=true
// (.github/workflows/android-release.yml, docs/play-release.md). It is
// signed with the Play upload key. Every other build is for a phone of one's
// own, signed with the team's debug key; it goes to nobody else (v2.0.18).
val playStore = (project.findProperty("playStore") as String?) == "true"
val uploadKeystore = System.getenv("UPLOAD_KEYSTORE_PATH")?.takeIf { it.isNotBlank() }

android {
    namespace = "com.m2stz.replit"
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
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.m2stz.replit"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Firebase Cloud Messaging requires API 23+.
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        uploadKeystore?.let { path ->
            create("upload") {
                storeFile = file(path)
                storePassword = System.getenv("UPLOAD_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("UPLOAD_KEY_ALIAS")
                keyPassword = System.getenv("UPLOAD_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            // Google Play's copy: the upload key; Play then signs what it hands
            // out with its own. Any other: the team's debug key, so that a trial
            // build installs over the last one (android-release.yml checks it).
            signingConfig =
                if (playStore) {
                    signingConfigs.findByName("upload")
                        ?: throw GradleException(
                            "The Google Play build needs the upload key: set UPLOAD_KEYSTORE_PATH " +
                                "and its passwords (docs/play-release.md).",
                        )
                } else {
                    signingConfigs.getByName("debug")
                }
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // NotificationManagerCompat and NotificationCompat (MainActivity.kt,
    // AlertService.kt).
    implementation("androidx.core:core-ktx:1.16.0")
    // AlertService.kt extends the messaging plugin's service. The version is
    // the plugin's own (firebase_core's FirebaseSDKVersion), which it does not
    // pass on to the app; if they ever differ, Gradle takes the newer.
    implementation(platform("com.google.firebase:firebase-bom:34.15.0"))
    implementation("com.google.firebase:firebase-messaging")
}
