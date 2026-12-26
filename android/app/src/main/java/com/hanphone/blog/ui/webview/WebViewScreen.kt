package com.hanphone.blog.ui.webview

import android.annotation.SuppressLint
import android.content.Intent
import android.net.Uri
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.BackHandler
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.MoreVert
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import com.hanphone.blog.BuildConfig
import com.hanphone.blog.core.AuthBridge
import com.hanphone.blog.core.AuthData
import com.hanphone.blog.core.WebViewFixes
import com.hanphone.blog.core.auth
import com.hanphone.blog.data.cache.ContentStore
import com.hanphone.blog.ui.components.AppBackBar
import com.hanphone.blog.ui.components.EmptyBox
import com.hanphone.blog.ui.docs.DOC_TEXT_TTL_MS
import com.hanphone.blog.ui.docs.DocFileActionButtons
import com.hanphone.blog.ui.docs.docCacheKey
import com.hanphone.blog.ui.docs.docMimeType
import com.hanphone.blog.ui.docs.loadDocProgress
import com.hanphone.blog.ui.docs.saveDocProgress
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.URL
import java.nio.charset.Charset
import com.hanphone.blog.ui.theme.AppButtonShape

/**
 * 通用 WebView 页：App 内打开链接。
 *
 * 两种加载模式：
 * - loadAsHtml=false：直接 loadUrl（用于项目链接等普通网页）；
 * - loadAsHtml=true：先 fetch 文件原文再用 loadDataWithBaseURL 渲染（用于文库 .html 文档）。
 *   文件服务对文件类响应带 `Content-Disposition: attachment`，直接 loadUrl 会被当成下载
 *   而跳转 about:blank——必须取文本后注入渲染（与网页版 docLoader 的 fetch 做法一致）。
 *
 * 顶部进度条、返回键回退页面历史、右上角菜单可在浏览器打开；
 * 加载失败显示「重试 / 在浏览器打开」错误层。
 */
@SuppressLint("SetJavaScriptEnabled")
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WebViewScreen(
    url: String,
    title: String,
    onBack: () -> Unit,
    loadAsHtml: Boolean = false,
    injectAuth: Boolean = true,
    docId: String = "",
    docType: String = ""
) {
    val uriHandler = LocalUriHandler.current
    val context = LocalContext.current
    var progress by remember { mutableIntStateOf(0) }
    var webView by remember { mutableStateOf<WebView?>(null) }
    var menuOpen by remember { mutableStateOf(false) }
    var loadFailed by remember { mutableStateOf(false) }
    val docProgressRef = remember(docId) {
        mutableFloatStateOf(if (docId.isNotBlank()) loadDocProgress(context, docId) else 0f)
    }
    var lastSavedDocProgress by remember(docId) {
        mutableFloatStateOf(docProgressRef.floatValue)
    }

    // 网页里的 <input type="file">（后台头像/文件上传）需要宿主接住 onShowFileChooser，
    // 否则点击「上传」毫无反应。用系统文件选择器，结果解析成 Uri 数组回给网页。
    var pendingFileCallback by remember { mutableStateOf<ValueCallback<Array<Uri>>?>(null) }
    val fileChooserLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { result ->
        val callback = pendingFileCallback
        pendingFileCallback = null
        callback?.onReceiveValue(
            WebChromeClient.FileChooserParams.parseResult(result.resultCode, result.data)
        )
    }

    fun handleBack() {
        val wv = webView
        if (wv != null && wv.canGoBack()) wv.goBack() else onBack()
    }

    // 第一方页面（照片墙等）共用 App 登录态：把 DataStore 里的登录态注入其 localStorage。
    //
    // initial 必须是 null 而不是 AuthData()：null 表示「还没从 DataStore 读到」，
    // 非 null 才表示「读到了（可能是空 = 未登录）」。若用 AuthData() 兜底，首帧就会
    // 按「未登录」生成脚本并立刻 loadUrl，页面带着清除登录态的脚本加载完成，
    // 照片墙会显示未登录——必须等读到真实登录态再注入、再加载。
    val loadedAuth by context.auth.collectAsState(initial = null)
    val currentAuth = loadedAuth ?: AuthData()
    val authResolved = loadedAuth != null

    // 系统返回：先回退 WebView 内历史，退无可退再离开页面
    BackHandler { handleBack() }

    if (url.isBlank()) {
        EmptyBox("链接为空")
        return
    }

    // 实际加载：html 模式拉文本注入；否则直接 loadUrl
    val wv = webView

    // 注入登录态。必须在 loadUrl 之前完成，且要等 DataStore 真的读到登录态。
    // 两个 LaunchedEffect 按声明顺序启动，且 install() 是同步调用，
    // 所以「先注入后加载」的顺序成立。
    LaunchedEffect(wv, authResolved, currentAuth.token, currentAuth.userId) {
        if (injectAuth && wv != null && authResolved) AuthBridge.install(wv, currentAuth)
    }

    // 视口高度修正（WebView 的 100vh 会算成 0，后台页 h-screen 容器整页不可见）
    LaunchedEffect(wv, authResolved) {
        if (wv != null && authResolved) WebViewFixes.install(wv)
    }

    // App 登录/退出后，已打开的 WebView 会重新挂一次脚本，
    // 页面内的后续导航（含刷新）就会带上最新登录态。
    LaunchedEffect(wv, url, loadAsHtml, authResolved) {
        if (wv == null || !authResolved) return@LaunchedEffect
        loadFailed = false
        if (loadAsHtml) {
            val baseUrl = url.substringBeforeLast('/') + "/"
            // 磁盘缓存秒显（24h 内重复打开不再重新下载；避免每次进页白屏等 fetch）
            val cacheKey = docCacheKey(url, "html")
            val cached = ContentStore.readRawText(cacheKey, maxAgeMs = DOC_TEXT_TTL_MS)
            if (cached != null) {
                wv.loadDataWithBaseURL(baseUrl, cached, "text/html", "utf-8", null)
            } else {
                val html = runCatching {
                    withContext(Dispatchers.IO) {
                        URL(url).openStream().bufferedReader(Charset.forName("UTF-8")).use { it.readText() }
                    }
                }.getOrNull()
                if (html == null) {
                    loadFailed = true
                    progress = 0
                } else {
                    ContentStore.writeRawText(cacheKey, html)
                    // baseUrl 指向文件所在目录，页内相对资源/锚点可正常解析
                    wv.loadDataWithBaseURL(baseUrl, html, "text/html", "utf-8", null)
                }
            }
        } else {
            wv.loadUrl(url)
        }
    }

    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.surface)) {
        AppBackBar(
            title = title.ifBlank { "网页" },
            onBack = { handleBack() },
            actions = {
                if (docId.isNotBlank()) {
                    val ext = docType.removePrefix(".").ifBlank { "html" }
                    DocFileActionButtons(
                        docId = docId,
                        fileName = "${title.ifBlank { docId }}.$ext",
                        mimeType = docMimeType(ext)
                    )
                }
                IconButton(onClick = { menuOpen = true }) { Icon(Icons.Outlined.MoreVert, "更多") }
                DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                    DropdownMenuItem(
                        text = { Text("在浏览器打开") },
                        onClick = {
                            menuOpen = false
                            uriHandler.openUri(url)
                        }
                    )
                }
            }
        )

        if (progress in 1..99) {
            LinearProgressIndicator(
                progress = { progress / 100f },
                modifier = Modifier.fillMaxWidth(),
                color = MaterialTheme.colorScheme.primary
            )
        }

        Box(Modifier.weight(1f)) {
            AndroidView(
                factory = { ctx ->
                    // 便于真机调试（仅 debug 包生效）
                    WebView.setWebContentsDebuggingEnabled(BuildConfig.DEBUG)
                    WebView(ctx).apply {
                        settings.javaScriptEnabled = true
                        settings.domStorageEnabled = !loadAsHtml
                        if (loadAsHtml) {
                            // 文库 HTML 文档不注入登录态，也禁止访问本地文件
                            settings.allowFileAccess = false
                            settings.allowContentAccess = false
                        }
                        settings.loadWithOverviewMode = true
                        settings.useWideViewPort = true
                        settings.builtInZoomControls = true
                        settings.displayZoomControls = false
                        // 注意：这里不要注入登录态。factory 执行时 DataStore 大概率还没读到
                        // 登录态（首帧只有 initial 兜底值），此时注入等于按未登录处理。
                        // 注入统一放到下面的 LaunchedEffect，等 authResolved 再做。
                        if (loadAsHtml && docId.isNotBlank()) {
                            setOnScrollChangeListener { v, _, _, _, _ ->
                                if (v is WebView) {
                                    val max = (v.contentHeight * v.scale) - v.height
                                    if (max > 0) {
                                        val p = (v.scrollY.toFloat() / max).coerceIn(0f, 1f)
                                        if (kotlin.math.abs(p - lastSavedDocProgress) >= 0.01f) {
                                            lastSavedDocProgress = p
                                            saveDocProgress(context, docId, p)
                                        }
                                    }
                                }
                            }
                        }
                        webViewClient = object : WebViewClient() {
                            override fun onPageFinished(view: WebView?, url: String?) {
                                super.onPageFinished(view, url)
                                if (!loadAsHtml || docId.isBlank() || view == null) return
                                val target = docProgressRef.floatValue
                                if (target <= 0f) return
                                view.postDelayed({
                                    val max = (view.contentHeight * view.scale) - view.height
                                    if (max > 0) view.scrollTo(0, (max * target).toInt())
                                }, 150)
                            }

                            // 仅主框架失败才进入错误态（子资源错误忽略，避免误报）
                            override fun onReceivedError(
                                view: WebView?,
                                request: WebResourceRequest?,
                                error: WebResourceError?
                            ) {
                                if (request?.isForMainFrame == true) {
                                    loadFailed = true
                                    progress = 0
                                }
                            }

                            override fun onReceivedHttpError(
                                view: WebView?,
                                request: WebResourceRequest?,
                                errorResponse: android.webkit.WebResourceResponse?
                            ) {
                                if (request?.isForMainFrame == true) {
                                    loadFailed = true
                                    progress = 0
                                }
                            }
                        }
                        webChromeClient = object : WebChromeClient() {
                            override fun onProgressChanged(view: WebView?, newProgress: Int) {
                                progress = newProgress
                            }

                            /** 后台页的头像 / 文件上传：把网页的文件选择请求转给系统选择器 */
                            override fun onShowFileChooser(
                                view: WebView?,
                                filePathCallback: ValueCallback<Array<Uri>>?,
                                fileChooserParams: FileChooserParams?
                            ): Boolean {
                                pendingFileCallback?.onReceiveValue(null)
                                pendingFileCallback = filePathCallback
                                return try {
                                    val intent = fileChooserParams?.createIntent()
                                        ?: Intent(Intent.ACTION_GET_CONTENT).apply {
                                            addCategory(Intent.CATEGORY_OPENABLE)
                                            type = "*/*"
                                        }
                                    fileChooserLauncher.launch(intent)
                                    true
                                } catch (e: Exception) {
                                    pendingFileCallback = null
                                    false
                                }
                            }
                        }
                    }.also { webView = it }
                },
                modifier = Modifier.fillMaxSize()
            )

            // 加载失败：错误层覆盖在 WebView 上方（保留实例，重试走重新加载）
            if (loadFailed) {
                Surface(
                    modifier = Modifier.fillMaxSize(),
                    color = MaterialTheme.colorScheme.background
                ) {
                    Column(
                        Modifier.fillMaxSize().padding(32.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center
                    ) {
                        Icon(
                            Icons.Outlined.Warning, null,
                            tint = MaterialTheme.colorScheme.error,
                            modifier = Modifier.padding(bottom = 12.dp)
                        )
                        Text("页面加载失败", style = MaterialTheme.typography.bodyLarge)
                        Text(
                            url,
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            textAlign = TextAlign.Center,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.padding(top = 8.dp)
                        )
                        Row(
                            Modifier.padding(top = 20.dp),
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Button(shape = AppButtonShape, onClick = { loadFailed = false; webView?.reload() }) { Text("重试") }
                            TextButton(onClick = { uriHandler.openUri(url) }) { Text("在浏览器打开") }
                        }
                    }
                }
            }
        }
    }
}