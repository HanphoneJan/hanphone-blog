package com.hanphone.blog.data.update

import com.hanphone.blog.AppDomains

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.hanphone.blog.BuildConfig
import com.hanphone.blog.core.autoCheckUpdate
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONException
import org.json.JSONObject
import java.io.EOFException
import java.io.File
import java.io.IOException
import java.io.InterruptedIOException
import java.net.ConnectException
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import java.security.MessageDigest
import java.util.concurrent.TimeUnit
import javax.net.ssl.SSLException

/**
 * App 内更新：检查 GitHub Release、直接下载 APK，再交给系统安装器。
 *
 * 下载放在应用级协程里（不随设置页销毁而中断），进度通过 [state] 暴露给 UI。
 * 首次安装需要在系统设置里允许「安装未知应用」，[canInstall] / [openInstallPermission] 处理这一步。
 *
 * 更新提示（发现新版本弹窗）由根界面统一渲染（[com.hanphone.blog.ui.components.UpdateDialogs]），
 * 手动检查与启动检查都只是把结果写进 [offer]，避免两处各弹一个对话框。
 */
object AppUpdateManager {

    /**
     * 一次「有新版」的检查结果：版本号（如 v1.3.0）、Release 说明、APK 直链。
     *
     * [force] 来自站点的 `update-policy.json`：当前版本低于 `minVersion` 时弹窗不可关闭。
     */
    data class UpdateInfo(
        val version: String,
        val body: String,
        val apkUrl: String,
        val force: Boolean = false,
        /** Release 网页（应用内下载失败时用浏览器打开） */
        val htmlUrl: String = ""
    )

    /** Release 正文里的更新说明区间：正文还包含自动生成的下载表，弹窗只展示 changelog。 */
    fun releaseChangelog(body: String): String {
        val begin = "<!-- hanphone:changelog:begin -->"
        val end = "<!-- hanphone:changelog:end -->"
        val start = body.indexOf(begin)
        val stop = body.indexOf(end)
        return if (start >= 0 && stop > start) {
            body.substring(start + begin.length, stop).trim()
        } else {
            body.trim()
        }
    }

    enum class FailureStage { DOWNLOAD, VERIFY }

    sealed interface State {
        data object Idle : State
        data class Downloading(
            val version: String,
            val percent: Int,
            val downloaded: Long,
            val total: Long
        ) : State

        data class Ready(val version: String, val file: File) : State
        data class Failed(
            val version: String,
            val message: String,
            val stage: FailureStage = FailureStage.DOWNLOAD
        ) : State
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var job: Job? = null
    @Volatile
    private var activeCall: okhttp3.Call? = null

    /**
     * 下载代号：取消/替换后旧任务的收尾结果（含 socket 被关掉抛出的 IOException）不能再改 UI 状态，
     * 否则取消下载会误弹「下载失败」。
     */
    @Volatile
    private var generation = 0

    private val client = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(60, TimeUnit.SECONDS)
        .followRedirects(true)
        .followSslRedirects(true)
        .build()

    /** `releases/latest` 的 302 要自己读 Location，所以不跟随重定向 */
    private val redirectClient = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .followRedirects(false)
        .followSslRedirects(false)
        .build()

    private val _state = MutableStateFlow<State>(State.Idle)
    val state: StateFlow<State> = _state.asStateFlow()

    /**
     * 下载是否已经「转入后台」：true 时下载弹窗不再渲染、完成后也不自动拉起安装器，
     * 进度与安装入口交给通知栏（[UpdateDownloadService]）。
     */
    private val _backgrounded = MutableStateFlow(false)
    val backgrounded: StateFlow<Boolean> = _backgrounded.asStateFlow()

    /** 待提示的新版本（手动检查或启动检查发现后由根界面弹窗消费） */
    private val _offer = MutableStateFlow<UpdateInfo?>(null)
    val offer: StateFlow<UpdateInfo?> = _offer.asStateFlow()

    /** 本进程是否已经做过启动检查（避免旋转屏幕 / 页面重建时重复请求） */
    @Volatile
    private var startupChecked = false

    /** 把检查结果显示成「发现新版本」弹窗 */
    fun offerUpdate(info: UpdateInfo) {
        _offer.value = info
    }

    /** 关掉「发现新版本」弹窗（选择稍后 / 已开始下载） */
    fun dismissOffer() {
        _offer.value = null
    }

    /**
     * 启动时自动检查更新：受设置项「启动时检查更新」控制（默认开启），
     * 每个进程只查一次，网络失败静默忽略（不打扰启动），发现新版写进 [offer]。
     */
    fun checkOnStartup(context: Context) {
        if (startupChecked) return
        startupChecked = true
        val app = context.applicationContext
        scope.launch {
            if (!app.autoCheckUpdate.first()) return@launch
            val info = runCatching { fetchLatest() }.getOrNull() ?: return@launch
            if (_offer.value == null) _offer.value = info
        }
    }

    /** 拉取 GitHub 最新 Release：比当前版本新且带 APK 资产时返回信息，否则 null；网络/解析失败抛异常 */
    suspend fun fetchLatest(): UpdateInfo? = withContext(Dispatchers.IO) {
        // 优先走 API（有正文和资产列表）；API 挂了或限流时退回网页跳转拿 tag。
        // 2026-12 实测：批量删除 Release 后列表/最新接口都可能返回空，但
        // releases/latest 的 302 跳转仍然可靠，按 tag 拼下载地址即可。
        val apiResult = runCatching { fetchLatestJson() }
        val json = apiResult.getOrNull()
        if (json != null) {
            return@withContext try {
                parseUpdate(json)
            } catch (e: JSONException) {
                throw UpdateFailure("检查更新失败：返回数据格式异常")
            }
        }
        val redirectResult = runCatching { latestTagViaRedirect() }
        val tag = redirectResult.getOrNull() ?: throw UpdateFailure(
            "检查更新失败：${describeCheckFailure(apiResult.exceptionOrNull(), redirectResult.exceptionOrNull())}"
        )
        if (!isNewerVersion(tag, BuildConfig.VERSION_NAME)) return@withContext null
        UpdateInfo(version = tag, body = "", apkUrl = apkUrlForTag(tag))
    }

    private fun fetchLatestJson(): String {
        val request = Request.Builder()
            .url(RELEASE_API)
            .header("Accept", "application/vnd.github+json")
            .header("User-Agent", "hanphone-blog-android/${BuildConfig.VERSION_NAME}")
            .build()
        return client.newCall(request).execute().use { response ->
            if (!response.isSuccessful) throw UpdateFailure("HTTP ${response.code}")
            response.body?.string() ?: throw UpdateFailure("空响应")
        }
    }

    private fun parseUpdate(json: String): UpdateInfo? {
        val obj = JSONObject(json)
        val tag = obj.optString("tag_name", "").trim()
        if (tag.isBlank()) throw UpdateFailure("检查更新失败：Release 数据缺少版本号")
        if (!isNewerVersion(tag, BuildConfig.VERSION_NAME)) return null
        val body = obj.optString("body", "")
        val htmlUrl = obj.optString("html_url", "")
        var apkUrl = ""
        val assets = obj.optJSONArray("assets")
        if (assets != null) {
            for (i in 0 until assets.length()) {
                val a = assets.getJSONObject(i)
                if (a.optString("name", "").endsWith(".apk", ignoreCase = true)) {
                    apkUrl = a.optString("browser_download_url", "")
                    break
                }
            }
        }
        if (apkUrl.isBlank()) {
            throw UpdateFailure("检查更新失败：版本 $tag 缺少 Android 安装包")
        }
        return UpdateInfo(
            version = tag,
            body = body,
            apkUrl = apkUrl,
            force = forceUpdateRequired(),
            htmlUrl = htmlUrl
        )
    }

    private fun describeCheckFailure(apiError: Throwable?, redirectError: Throwable?): String {
        val error = redirectError ?: apiError ?: return "未知错误"
        networkFailureReason(error)?.let { return it }
        if (error is JSONException) return "返回数据格式异常"
        val message = error.message?.trim().orEmpty()
        return message.ifEmpty { "未知错误" }.removePrefix("检查更新失败：")
    }

    /**
     * 读站点的 `update-policy.json`，判断当前版本是否已低于最低可用版本。
     *
     * 读不到一律返回 false（网络问题不该把用户锁在弹窗里）；只有明确
     * `android.minVersion` 高于当前版本时才强制。
     */
    private fun forceUpdateRequired(): Boolean {
        return try {
            val request = Request.Builder()
                .url(UPDATE_POLICY)
                .header("User-Agent", "hanphone-blog-android/${BuildConfig.VERSION_NAME}")
                .build()
            val body = client.newCall(request).execute().use { response ->
                if (!response.isSuccessful) return false
                response.body?.string() ?: return false
            }
            val minVersion = JSONObject(body).optJSONObject("android")?.optString("minVersion", "")
                ?: ""
            minVersion.isNotBlank() && isNewerVersion(minVersion, BuildConfig.VERSION_NAME)
        } catch (e: Exception) {
            false
        }
    }

    /** 读 `github.com/.../releases/latest` 的 302 Location，不消耗 API 配额 */
    private fun latestTagViaRedirect(): String? {
        val request = Request.Builder()
            .url(LATEST_PAGE)
            .header("User-Agent", "hanphone-blog-android/${BuildConfig.VERSION_NAME}")
            .build()
        return redirectClient.newCall(request).execute().use { response ->
            val location = response.header("Location") ?: return null
            val segments = Uri.parse(location).pathSegments
            val index = segments.indexOf("tag")
            if (index < 0 || index + 1 >= segments.size) return null
            segments[index + 1]
        }
    }

    /** 下载指定版本的 APK；重复调用会取消上一次下载 */
    fun download(context: Context, url: String, version: String) {
        job?.cancel()
        // 每次下载一个代号：旧任务（被取消/被替换）的收尾结果不能再改 UI 状态
        val gen = ++generation
        val app = context.applicationContext
        _backgrounded.value = false
        _state.value = State.Downloading(version, 0, 0, 0)
        // 一起手就用前台服务兜住：用户不点「后台下载」也可能直接按 Home 键离开，
        // 没有前台服务的话下载会被系统回收。
        startDownloadService(app)
        job = scope.launch {
            try {
                val file = downloadInternal(app, url, version)
                if (gen == generation) _state.value = State.Ready(version, file)
            } catch (e: CancellationException) {
                cleanup(app, version)
                if (gen == generation) _state.value = State.Idle
                throw e
            } catch (e: Exception) {
                cleanup(app, version)
                // 取消时底层 socket 被关掉会抛 "Socket closed"，这不是失败，静默回到空闲
                if (gen == generation) {
                    _state.value = if (e is UpdateFailure) {
                        State.Failed(version, e.message ?: "更新失败", e.stage)
                    } else {
                        State.Failed(version, describeDownloadFailure(e))
                    }
                }
            }
        }
    }

    /** 「后台下载」：保留下载、把进度交给通知栏，App 内弹窗让位给正常使用 */
    fun sendToBackground(context: Context) {
        _backgrounded.value = true
        startDownloadService(context.applicationContext)
    }

    /** 从设置页重新打开下载弹窗 */
    fun bringToForeground() {
        _backgrounded.value = false
    }

    fun cancel() {
        generation++
        job?.cancel()
        job = null
        activeCall?.cancel()
        activeCall = null
        _backgrounded.value = false
        _state.value = State.Idle
    }

    fun reset() {
        _backgrounded.value = false
        _state.value = State.Idle
    }

    private fun startDownloadService(context: Context) {
        runCatching {
            ContextCompat.startForegroundService(
                context,
                Intent(context, UpdateDownloadService::class.java)
            )
        }
    }

    /** 停掉前台服务并清掉进度通知（取消 / 回到 App 内安装时用） */
    fun stopDownloadService(context: Context) {
        context.applicationContext.stopService(
            Intent(context.applicationContext, UpdateDownloadService::class.java)
        )
        androidx.core.app.NotificationManagerCompat.from(context.applicationContext)
            .cancel(UpdateNotifications.NOTIFICATION_PROGRESS)
    }

    /** 系统是否允许本应用安装 APK（Android 8+ 需要用户授权） */
    fun canInstall(context: Context): Boolean =
        android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.O ||
            context.packageManager.canRequestPackageInstalls()

    /** 「安装未知应用」授权页的 Intent（用 launcher 启动时可在返回后继续安装） */
    fun installPermissionIntent(context: Context): Intent = Intent(
        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
        Uri.parse("package:${context.packageName}")
    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    /** 直接打开「安装未知应用」授权页 */
    fun openInstallPermission(context: Context) {
        runCatching { context.startActivity(installPermissionIntent(context)) }
    }

    /** 安装器的 Intent（通知栏的 PendingIntent 也要用同一份，所以抽出来） */
    fun installIntent(context: Context, file: File): Intent {
        val uri = FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            file
        )
        return Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
    }

    /** 调起系统安装器（安装确认仍是系统 UI，这是 Android 的安全要求）；文件不存在返回 false */
    fun install(context: Context, file: File): Boolean {
        if (!file.exists()) return false
        context.startActivity(installIntent(context, file))
        return true
    }

    private suspend fun downloadInternal(context: Context, url: String, version: String): File {
        val dir = File(context.cacheDir, "updates").apply { mkdirs() }
        val target = File(dir, "hanphone-$version.apk")
        val tmp = File(dir, "hanphone-$version.apk.part")
        if (tmp.exists()) tmp.delete()

        val request = Request.Builder()
            .url(url)
            .header("User-Agent", "hanphone-blog-android/${version}")
            .build()

        val call = client.newCall(request)
        activeCall = call
        try {
            call.execute().use { response ->
                if (!response.isSuccessful) throw UpdateFailure("下载失败：HTTP ${response.code}")
                val body = response.body ?: throw UpdateFailure("下载失败：空响应")
                val total = body.contentLength()
                var downloaded = 0L
                var lastPercent = -1

                body.byteStream().use { input ->
                    tmp.outputStream().use { output ->
                        val buffer = ByteArray(64 * 1024)
                        while (true) {
                            kotlin.coroutines.coroutineContext.ensureActive()
                            val read = input.read(buffer)
                            if (read < 0) break
                            output.write(buffer, 0, read)
                            downloaded += read
                            val percent = if (total > 0) {
                                ((downloaded * 100) / total).toInt().coerceIn(0, 100)
                            } else {
                                0
                            }
                            if (percent != lastPercent) {
                                lastPercent = percent
                                _state.value = State.Downloading(version, percent, downloaded, total)
                            }
                        }
                    }
                }
            }
        } finally {
            activeCall = null
        }

        if (tmp.length() < 1_000_000L) {
            tmp.delete()
            throw UpdateFailure("安装包不完整（${tmp.length()} 字节）")
        }

        // 校验：Release 里的 SHA256SUMS-<版本>.txt 必须能对上。
        // 拿不到清单或摘要不一致都删包 —— 不给用户一个可能被替换过的安装包（M-08）。
        val fileName = url.substringAfterLast('/')
        val expected = try {
            fetchExpectedSha256(url, version, fileName)
        } catch (e: UpdateFailure) {
            tmp.delete()
            throw e
        }
        if (!sha256Hex(tmp).equals(expected, ignoreCase = true)) {
            tmp.delete()
            throw UpdateFailure(
                "安装包校验失败（SHA-256 不一致），已删除",
                FailureStage.VERIFY
            )
        }

        if (target.exists()) target.delete()
        if (!tmp.renameTo(target)) {
            tmp.copyTo(target, overwrite = true)
            tmp.delete()
        }
        return target
    }

    /** 从 `SHA256SUMS-<版本>.txt` 里取指定 APK 的摘要；失败时抛出带真实原因的异常 */
    private fun fetchExpectedSha256(apkUrl: String, version: String, fileName: String): String {
        val sumsUrl = apkUrl.substringBeforeLast('/') + "/" + checksumFileName(version)
        val request = Request.Builder()
            .url(sumsUrl)
            .header("User-Agent", "hanphone-blog-android/$version")
            .build()
        try {
            client.newCall(request).execute().use { response ->
                if (!response.isSuccessful) {
                    throw UpdateFailure(
                        "获取校验和失败：HTTP ${response.code}",
                        FailureStage.VERIFY
                    )
                }
                val body = response.body?.string()
                if (body == null) {
                    throw UpdateFailure("获取校验和失败：空响应", FailureStage.VERIFY)
                }
                if (body.isBlank()) {
                    throw UpdateFailure("校验和清单为空，已拒绝安装", FailureStage.VERIFY)
                }
                val entries = parseChecksumManifest(body)
                if (entries.isEmpty()) {
                    throw UpdateFailure("校验和清单格式异常，已拒绝安装", FailureStage.VERIFY)
                }
                return entries.firstOrNull { it.second == fileName }?.first
                    ?: throw UpdateFailure(
                        "校验和清单中没有 $fileName 的摘要，已拒绝安装",
                        FailureStage.VERIFY
                    )
            }
        } catch (e: UpdateFailure) {
            throw e
        } catch (e: IOException) {
            throw UpdateFailure(describeChecksumFailure(e), FailureStage.VERIFY)
        }
    }

    private fun sha256Hex(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    private fun cleanup(context: Context, version: String) {
        runCatching {
            File(context.cacheDir, "updates/hanphone-$version.apk.part").delete()
        }
    }
}

/** GitHub 发布仓库 */
private const val REPO = "HanphoneJan/hanphone-blog"

/** GitHub 最新 Release（取自发布仓库） */
private const val RELEASE_API = "https://api.github.com/repos/$REPO/releases/latest"

/** 网页版 latest 的 302 跳转；API 限流或索引异常时的兜底 */
private const val LATEST_PAGE = "https://github.com/$REPO/releases/latest"

/** 站点下发的最低可用版本（强制更新开关） */
private const val UPDATE_POLICY = AppDomains.UPDATE_POLICY

private class UpdateFailure(
    message: String,
    val stage: AppUpdateManager.FailureStage = AppUpdateManager.FailureStage.DOWNLOAD
) : IOException(message)

/** 常见网络异常对应的可读原因；不是这些异常时返回 null */
internal fun networkFailureReason(error: Throwable): String? = when {
    error is SocketTimeoutException ||
        error is InterruptedIOException ||
        error.message?.contains("timeout", ignoreCase = true) == true -> "网络连接超时，请重试"
    error is UnknownHostException -> "无法解析服务器地址，请检查网络"
    error is ConnectException -> "无法连接服务器，请检查网络"
    error is SSLException -> "安全连接失败，请检查网络或系统时间"
    error is SocketException -> "网络连接中断，请检查网络"
    error is EOFException -> "连接被中断，请重试"
    else -> null
}

private fun rawDetail(error: Throwable): String =
    error.message?.trim()?.takeIf { it.isNotEmpty() } ?: "网络异常"

/** 下载阶段异常 → 用户可读提示 */
internal fun describeDownloadFailure(error: Throwable): String {
    val reason = networkFailureReason(error)
    if (reason != null) return "下载失败：$reason"
    val detail = error.message?.trim().orEmpty()
    return if (detail.isEmpty()) "下载失败" else "下载失败：$detail"
}

/** 校验和获取阶段异常 → 用户可读提示 */
internal fun describeChecksumFailure(error: Throwable): String =
    "获取校验和失败：${networkFailureReason(error) ?: rawDetail(error)}"

/** 解析 `SHA256SUMS-<版本>.txt` 的合法条目（hash 小写 to 文件名） */
internal fun parseChecksumManifest(body: String): List<Pair<String, String>> =
    body.lineSequence()
        .map { it.trim() }
        .filter { it.isNotEmpty() && !it.startsWith("#") }
        .mapNotNull { line ->
            val match = Regex("^([0-9a-fA-F]{64})\\s+\\*?(.+)$").find(line) ?: return@mapNotNull null
            match.groupValues[1].lowercase() to match.groupValues[2].trim()
        }
        .toList()

/** 启动系统安装器失败时的可读提示 */
internal fun installErrorMessage(error: Throwable): String {
    val reason = when (error) {
        is ActivityNotFoundException -> "未找到系统安装器"
        else -> error.message?.trim()?.takeIf { it.isNotEmpty() }
    }
    return if (reason == null) "无法启动安装器" else "无法启动安装器：$reason"
}

/** 原生 APK 的固定命名：hanphone-<版本>-android.apk */
internal fun nativeApkName(tag: String): String =
    "hanphone-${tag.trim().removePrefix("v")}-android.apk"

/**
 * 校验和清单名：`SHA256SUMS-<版本>.txt`，版本不带 `v` 前缀。
 *
 * Release API 的 `tag_name` 是 `v1.5.1` 这种带前缀形式，`UpdateInfo.version` 会保留它用于展示；
 * 直接拼进清单名会请求 `SHA256SUMS-v1.5.1.txt`（GitHub 上不存在），表现为「缺少安装包校验和」。
 */
internal fun checksumFileName(version: String): String =
    "SHA256SUMS-${version.trim().removePrefix("v")}.txt"

private fun apkUrlForTag(tag: String): String =
    "https://github.com/$REPO/releases/download/$tag/${nativeApkName(tag)}"

/** 语义化版本比较：latest 是否比 current 新（支持 v 前缀与可不齐的段） */
internal fun isNewerVersion(latest: String, current: String): Boolean {
    fun parse(v: String): List<Int> = v.trim().removePrefix("v").split('.').map { it.toIntOrNull() ?: 0 }
    val l = parse(latest)
    val c = parse(current)
    for (i in 0 until maxOf(l.size, c.size)) {
        val a = l.getOrElse(i) { 0 }
        val b = c.getOrElse(i) { 0 }
        if (a != b) return a > b
    }
    return false
}
