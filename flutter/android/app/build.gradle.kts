import java.io.File

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// 正式签名（自管离线 keystore）——顶层声明：末尾的 taskGraph 检查也要用。
//
// 优先级：环境变量 HANPHONE_KEYSTORE → 本机 ~/.hanphone-keys/。CI 里由 workflow
// 从 Secret 还原并注入环境变量。**不给 debug keystore 兜底**：那把 key 口令是公开的
// android、文件同机可读，用它签正式包等于把「谁能发更新」交出去（2026-12 评估 M-07）。
val releaseKeystore: File? = run {
    val fromEnv = System.getenv("HANPHONE_KEYSTORE")?.let { File(it) }
    val fallback = File(System.getProperty("user.home"), ".hanphone-keys/hanphone-release.jks")
    listOfNotNull(fromEnv, fallback).firstOrNull { it.exists() }
}

fun signingValue(env: String, fileName: String): String? =
    System.getenv(env)
        ?: File(System.getProperty("user.home"), ".hanphone-keys/$fileName")
            .takeIf { it.exists() }?.readText()?.trim()

android {
    namespace = "cn.hanphone.hanphone_blog"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "cn.hanphone.blog.app"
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

    signingConfigs {
        create("release") {
            if (releaseKeystore != null) {
                storeFile = releaseKeystore
                storePassword = signingValue("HANPHONE_KEYSTORE_PASSWORD", "password.txt")
                keyAlias = System.getenv("HANPHONE_KEY_ALIAS") ?: "hanphone"
                keyPassword = signingValue("HANPHONE_KEY_PASSWORD", "password.txt")
            }
        }
    }

    buildTypes {
        debug {
            // 调试包独立包名：与正式包 cn.hanphone.blog.app 并存，互不覆盖
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
        }
        release {
            signingConfig = releaseKeystore?.let { signingConfigs.getByName("release") }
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

// 只在真的要出 release 包时才报错，debug 构建不受影响
gradle.taskGraph.whenReady {
    val wantsRelease = allTasks.any { it.name.matches(Regex("^(assemble|bundle|package).*Release.*")) }
    if (wantsRelease && releaseKeystore == null) {
        throw GradleException(
            "缺少正式签名 keystore：设置 HANPHONE_KEYSTORE 指向 .jks，或放到 ~/.hanphone-keys/hanphone-release.jks"
        )
    }
}
