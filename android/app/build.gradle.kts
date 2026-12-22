plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.aaudraa.keykey"
    // androidx.biometric 1.4.0, Android 36.1 API'leriyle derlenmeyi istiyor;
    // Flutter'ın varsayılanı 36. Hedef SDK değişmiyor (targetSdk aşağıda).
    compileSdk {
        version = release(36) { minorApiLevel = 1 }
    }
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.aaudraa.keykey"
        minSdk = 30
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Yayın derlemesi yerelde hata ayıklama anahtarıyla imzalanır (emülatöre
    // kurulabilsin diye). Yayın iş akışı KEYKEY_IMZASIZ=1 ile imzasız derler;
    // AAB'yi ardından yükleme anahtarıyla imzalar (resources/scripts/imzala.sh).
    // Anahtarlar repoya girmez; bkz. resources/docs/yayin.md
    val unsignedRelease = System.getenv("KEYKEY_IMZASIZ") == "1"

    buildTypes {
        release {
            // R8 kullanılmayan kodu ve kaynakları atar, adları kısaltır. Flutter
            // eklentisi bunu zaten açıyor; burada açıkça yazılı ki kapanırsa
            // fark edilsin. check-release-apk.sh de denetler. Gereken keep
            // kuralları kütüphanelerin kendi kurallarından ve Flutter'dan geliyor.
            isMinifyEnabled = true
            isShrinkResources = true
            signingConfig = if (unsignedRelease) null else signingConfigs.getByName("debug")
        }
    }

    // AGP bağımlılık listesini Google'ın açık anahtarıyla şifreleyip AAB'ye
    // gömer; Play Console onu bilinen açıklı kütüphane sürümlerini uyarmak için
    // okur. APK'ya konmaz: Play APK'ları AAB'den kendisi üretir.
    dependenciesInfo {
        includeInApk = false
        includeInBundle = true
    }

    // KeePass içe aktarmanın Argon2'si (C başvuru uygulaması).
    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
        }
    }

    packaging {
        resources {
            // kotlinx-coroutines'in hata ayıklama aracı dosyası; uygulamada işe yaramaz.
            excludes += "DebugProbesKt.bin"
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Kararlı son sürüm; daha yenileri henüz beta.
    implementation("androidx.biometric:biometric:1.4.0")
    // Google Drive senkronu: AuthorizationClient (resources/docs/google-drive.md).
    implementation("com.google.android.gms:play-services-auth:22.0.0")
    // pigeon'un ürettiği köprü coroutine kullanıyor.
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")
    // Otomatik doldurmanın klavye şeridindeki (satır içi) öneri görünümü.
    implementation("androidx.autofill:autofill:1.3.0")
    // Passkey sağlayıcısı (Android 14+). Google Play hizmetleri gerektirmez;
    // credentials-play-services-auth eklenmez.
    implementation("androidx.credentials:credentials:1.6.0")

    constraints {
        // CameraX eklentisi 33.5.0'ı getiriyor; GHSA-xxph-c9ww-hj94 33.7.2'de
        // düzeltildi. KeyKey Java serileştirmesi kullanmadığı için açık
        // tetiklenemez, ama düzeltilmiş sürüm kullanılır.
        implementation("com.google.guava:guava:33.8.0-android")
    }

    // Otomatik doldurmanın saf Kotlin kısımları (alan tespiti, eşleştirme) JVM'de sınanır.
    testImplementation("junit:junit:4.13.2")
    // Android'in org.json'u JVM testlerinde sahte; gerçeği yalnızca testlerde.
    testImplementation("org.json:json:20261213")
}

flutter {
    source = "../.."
}
