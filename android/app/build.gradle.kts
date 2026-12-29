import java.io.File

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.ksp)
    alias(libs.plugins.hilt)
    alias(libs.plugins.google.services) apply false
}

// Google 服务插件（FCM）：仅在放置 android/app/google-services.json 时启用。
// 官方文档是无条件 apply，但 missing 该文件会直接让构建失败；此处做存在性判断，
// 缺失时构建照常成功，FCM 相关代码在运行时自动禁用（BuildConfig.FCM_CONFIGURED / PushRegistrar）。
// 放好 google-services.json 后本插件会自动生效；若要强制（缺失即报错），把下面 if 去掉即可。
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}


// ---- 正式签名（自管离线 keystore）----
//
// 优先级：环境变量 HANPHONE_KEYSTORE → 本机 ~/.hanphone-keys/。CI 里由 workflow 还原并注入。
// **绝不回退到 debug keystore**：debug key 口令是公开的 android、文件同机可读，
// 用它签正式包等于把「谁能发更新」交给任何拿到那台机器的人（2026-12 安全评估 M-07）。
// 没有 keystore 时 release 任务直接失败，宁可不出包，也不出一个证书不对的包。
val releaseKeystore: File? = run {
    val fromEnv = System.getenv("HANPHONE_KEYSTORE")?.let { File(it) }
    val fallback = File(System.getProperty("user.home"), ".hanphone-keys/hanphone-release.jks")
    listOfNotNull(fromEnv, fallback).firstOrNull { it.exists() }
}

fun signingValue(env: String, fileName: String, default: String? = null): String? =
    System.getenv(env)
        ?: File(System.getProperty("user.home"), ".hanphone-keys/$fileName")
            .takeIf { it.exists() }?.readText()?.trim()
        ?: default

android {
    namespace = "com.hanphone.blog"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.hanphone.blog"
        minSdk = 26
        targetSdk = 37
        versionCode = 51
        versionName = "1.5.6"
        // 对外文件域唯一配置入口，可用 -PFILE_BASE_URL=... 覆盖
        val fileBaseUrl = (project.findProperty("FILE_BASE_URL") as String?) ?: "https://file.hanphone.cn"
        buildConfigField("String", "FILE_BASE_URL", "\"${fileBaseUrl.trimEnd('/')}\"")
    }

    buildFeatures {
        compose = true
        buildConfig = true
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
            // 调试包独立包名：与正式包 com.hanphone.blog 并存，互不覆盖
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-debug"
            // debug 变体不写入 google-services.json 所属的正式包名，FCM 自动禁用
            buildConfigField("boolean", "FCM_CONFIGURED", "false")
            buildConfigField("String", "API_BASE_URL", "\"https://hanphone.cn/api/\"")
            // 局域网真机联调可改成： http://<电脑IP>:8090/api/ （需在 debug manifest 开明文流量）
        }
        release {
            isMinifyEnabled = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // 是否放置了 Firebase 配置（android/app/google-services.json）；缺失时 FCM 自动禁用
            buildConfigField("boolean", "FCM_CONFIGURED", file("google-services.json").exists().toString())
            buildConfigField("String", "API_BASE_URL", "\"https://hanphone.cn/api/\"")
            signingConfig = releaseKeystore?.let { signingConfigs.getByName("release") }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

// debug 变体用 .debug 包名，google-services.json 只登记了正式包名 com.hanphone.blog：
// 跳过 debug 的 google-services 资源生成（FCM 在 debug 自动禁用，release 不受影响）。
tasks.matching { it.name == "processDebugGoogleServices" }.configureEach {
    enabled = false
}

// KGP 2.2+ 起 kotlinOptions 已废弃，改用 compilerOptions（AGP 的 kotlinOptions 块会告警）
kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation(libs.core.ktx)
    implementation(libs.webkit)
    implementation(libs.lifecycle.runtime.ktx)
    implementation(libs.lifecycle.viewmodel.compose)
    implementation(libs.activity.compose)

    implementation(libs.hilt.android)
    ksp(libs.hilt.compiler)
    implementation(libs.hilt.navigation.compose)

    implementation(libs.paging.compose)
    implementation(libs.markdown.renderer.m3)
    implementation(libs.markdown.renderer.coil2)
    implementation(libs.markdown.renderer.code)

    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.graphics)
    implementation(libs.compose.ui.tooling.preview)
    implementation(libs.compose.material3)
    implementation(libs.compose.material.icons.extended)
    implementation(libs.navigation.compose)
    debugImplementation(libs.compose.ui.tooling)

    implementation(libs.retrofit)
    implementation(libs.retrofit.converter.moshi)
    implementation(libs.moshi.kotlin)
    implementation(libs.okhttp.logging)
    implementation(libs.coil.compose)
    implementation(libs.coil.video)
    // 后台管理：富文本编辑（Markdown 导入/导出）+ 图表 + 图片 EXIF
    implementation(libs.richeditor.compose)
    implementation(libs.vico.compose.m3)
    implementation(libs.exifinterface)
    implementation(libs.datastore.preferences)
    implementation(libs.socketio.client)

    // 音乐库后台播放：ExoPlayer + MediaSession（前台服务、通知栏/锁屏控制）
    implementation(libs.media3.exoplayer)
    implementation(libs.media3.session)
    // 1:1 通话 WebRTC（org.webrtc）
    implementation(libs.stream.webrtc.android)

    testImplementation(libs.junit)

    implementation(platform(libs.firebase.bom))
    implementation(libs.firebase.messaging)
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
