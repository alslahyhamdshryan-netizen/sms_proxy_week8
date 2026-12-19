plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

android {
    namespace = "com.sms_proxy.sms_proxy_app"
    // المطلوب في واجب الأسبوع الثامن: compileSdk = 37 (Android 17)
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.sms_proxy.sms_proxy_app"
        // Firebase Android BoM 35 يتطلب minSdk 24 كحد أدنى
        minSdk = 24
        // خطوة الترحيل الآمنة الموصى بها من Android: compileSdk = 37 مع targetSdk = 36
        // لتجنب تقييد بث SMS_RECEIVED/OTP لمدة 3 ساعات في API 37 عند استلام رسائل تحقق
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.core:core-ktx:1.15.0")
}
