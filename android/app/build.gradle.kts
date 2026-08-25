import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
    // يقرأ google-services.json — بدونه لا يجد Firebase مشروعه على أندرويد.
    id("com.google.gms.google-services")
}

// 🔒 توقيع الإصدار: مفتاح المالك إن وُجد، وإلا مفتاح debug.
//
// لماذا لا يُكسر البناء عند غياب الملف؟ لأن مطوّراً على حاسوب جديد يجب أن
// يبني ويجرّب فوراً. لكن **بمفتاح debug يختلف توقيع كل حاسوب**، فيرفض
// أندرويد تحديث التطبيق فوق نسخة موقّعة بمفتاح آخر ويضطر المستخدم إلى
// حذفه — وحذفه يفقد إعداداته المحلّية (الطابعة، اللغة، الثيم).
// لذلك: نسخ التوزيع الحقيقية توقَّع بـ key.properties دائماً.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKey = keystorePropertiesFile.exists()
if (hasReleaseKey) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    // مطابق لاسم الحزمة في google-services.json.
    // أحرف صغيرة تقليدية عمداً: الأحرف الكبيرة في معرّف التطبيق تسبّب
    // متاعب توافق مع أدوات البناء ولا مبرّر لها.
    namespace = "jalale.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "jalale.app"
        // Firestore وFirebase Auth يتطلّبان 23 على الأقلّ.
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = keystoreProperties["storeFile"]?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKey) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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
