plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val labSigningStore = providers.environmentVariable("SWL_LAB_SIGNING_STORE").orNull

val requireLabSigning = providers.environmentVariable("SWL_REQUIRE_LAB_SIGNING").orNull == "true"
val requireOfficialSigning = providers.environmentVariable("SWL_REQUIRE_OFFICIAL_SIGNING").orNull == "true"
val officialSigningStore = providers.environmentVariable("SWL_OFFICIAL_SIGNING_STORE").orNull

check(!(requireLabSigning && requireOfficialSigning)) { "Selecciona una sola firma." }
if (requireLabSigning) {
    check(!labSigningStore.isNullOrBlank()) { "Falta el almacén persistente de firma LAB." }
}
if (requireOfficialSigning) {
    check(labSigningStore == null) { "Retira el almacén LAB del entorno de compilación oficial." }
    check(!officialSigningStore.isNullOrBlank()) { "Falta el almacén de firma oficial." }
}

android {
    namespace = "com.softballworld.lineup.softball_world_lineup"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.softballworld.lineup.softball_world_lineup"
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

    if (labSigningStore != null) {
        signingConfigs.create("swlLab") {
            storeFile = file(labSigningStore)
            storePassword = providers.environmentVariable("SWL_LAB_SIGNING_STORE_PASSWORD").get()
            keyAlias = providers.environmentVariable("SWL_LAB_SIGNING_KEY_ALIAS").get()
            keyPassword = providers.environmentVariable("SWL_LAB_SIGNING_KEY_PASSWORD").get()
        }
    }

    if (requireOfficialSigning) {
        signingConfigs.create("swlOfficial") {
            storeFile = file(checkNotNull(officialSigningStore))
            storePassword = providers.environmentVariable("SWL_OFFICIAL_SIGNING_STORE_PASSWORD").get()
            keyAlias = providers.environmentVariable("SWL_OFFICIAL_SIGNING_KEY_ALIAS").get()
            keyPassword = providers.environmentVariable("SWL_OFFICIAL_SIGNING_KEY_PASSWORD").get()
        }
    }

    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
            signingConfig = signingConfigs.getByName(
                when {
                    requireOfficialSigning -> "swlOfficial"
                    labSigningStore != null -> "swlLab"
                    else -> "debug"
                }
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
