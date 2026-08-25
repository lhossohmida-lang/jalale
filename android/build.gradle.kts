allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

// 🔒 توحيد compileSdk على كل إضافات Flutter.
//
// العطب الذي يعالجه: إضافةٌ تُترجم على android-34 بينما إضافة أخرى تشترط 36،
// فيفشل البناء برسالة `checkDebugAarMetadata` **تسمّي إضافة بريئة**
// (file_picker) بينما الشرط جاء من ثالثة (flutter_plugin_android_lifecycle).
// تتبّع الرسالة يقود إلى المكان الخطأ ويضيع وقتاً طويلاً.
//
// ⚠️ موضع هذه الكتلة **قبل** `evaluationDependsOn` إلزامي: تلك تُجبر تقييم
// المشاريع فوراً، وبعدها يرمي `afterEvaluate` بـ
// «Cannot run Project.afterEvaluate when the project is already evaluated».
// و`plugins.withId` تعمل لحظة تطبيق الإضافة فلا تعاني من هذا الترتيب.
subprojects {
    plugins.withId("com.android.library") {
        extensions.configure<com.android.build.gradle.LibraryExtension>(
            "android",
        ) {
            if (compileSdk == null || compileSdk!! < 36) {
                compileSdk = 36
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
