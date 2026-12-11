package cn.hanphone.hanphone_blog

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * 应用内更新：Dart 侧只负责下载 APK，拉起系统安装器与「安装未知应用」授权在这里。
 *
 * 通道 `hanphone/updater`：
 * - canInstall        -> Boolean   是否已允许本应用安装 APK（Android 8+ 需要授权一次）
 * - openInstallSettings -> null    跳系统「安装未知应用」授权页
 * - install(path)     -> Boolean   用 FileProvider 把缓存里的 APK 交给系统安装器
 *
 * 安装确认仍由系统 UI 负责，这是 Android 的安全要求；这里只是把文件递过去。
 */
class MainActivity : AudioServiceActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hanphone/updater")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstall" -> result.success(canInstall())
                    "openInstallSettings" -> {
                        runCatching { startActivity(installPermissionIntent()) }
                            .onFailure { result.error("no_settings", it.message, null) }
                        result.success(null)
                    }
                    "install" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("bad_args", "path 为空", null)
                        } else {
                            try {
                                installApk(File(path))
                                result.success(true)
                            } catch (t: Throwable) {
                                result.error("install_failed", t.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun canInstall(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            packageManager.canRequestPackageInstalls()

    private fun installPermissionIntent(): Intent = Intent(
        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
        Uri.parse("package:$packageName")
    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    private fun installApk(file: File) {
        require(file.exists()) { "安装包不存在：${file.path}" }
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(intent)
    }
}
