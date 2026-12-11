plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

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

    // 自分发的固定签名：**不要**用 signingConfigs.getByName("debug")。
    // 走默认 debug 配置时，AGP 自己去猜 ~/.android/debug.keystore 的位置，
    // CI 里把文件还原到 $HOME/.android 之后实测仍被忽略（还原了 key，
    // 产出的 APK 却是另一把证书 → 装不上旧版本）。这里把路径写死成同一个文件：
    //   本机：$HOME/.android/debug.keystore
    //   CI  ：构建前把仓库 Secret 还原到同一位置
    // 于是本机与每个 runner 出的包证书一致，旧版本才能覆盖升级。
    signingConfigs {
        create("release") {
            val keystore = System.getenv("HANPHONE_KEYSTORE")
                ?: "${System.getProperty("user.home")}/.android/debug.keystore"
            storeFile = file(keystore)
            storePassword = System.getenv("HANPHONE_KEYSTORE_PASSWORD") ?: "android"
            keyAlias = System.getenv("HANPHONE_KEY_ALIAS") ?: "androiddebugkey"
            keyPassword = System.getenv("HANPHONE_KEY_PASSWORD") ?: "android"
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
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
