import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing comes from an owner-held keystore described by
// frontend/android/key.properties (git-ignored; see key.properties.example).
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "dev.ladob.lado_b"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.ladob.lado_b"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                // Only reachable with LADOB_ALLOW_DEBUG_SIGNING=1 (see the check below).
                signingConfigs.getByName("debug")
            }
        }
    }
}

// A release package must never be signed with the public debug key by accident.
// Without key.properties the build fails, unless LADOB_ALLOW_DEBUG_SIGNING=1 is
// set for a local-only smoke build that will not be distributed.
gradle.taskGraph.whenReady {
    val packagesRelease = allTasks.any {
        it.name.matches(Regex("(assemble|bundle|package)(.*)Release"))
    }
    if (packagesRelease && !hasReleaseKeystore && System.getenv("LADOB_ALLOW_DEBUG_SIGNING") != "1") {
        throw GradleException(
            "Release signing is not configured. Create frontend/android/key.properties " +
                "(copy key.properties.example) pointing at your keystore. " +
                "For a local-only smoke build, set LADOB_ALLOW_DEBUG_SIGNING=1."
        )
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
