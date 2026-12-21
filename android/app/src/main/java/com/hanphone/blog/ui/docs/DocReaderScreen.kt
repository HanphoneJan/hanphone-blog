package com.hanphone.blog.ui.docs

import android.annotation.SuppressLint
import android.graphics.Bitmap
import android.graphics.Color as AndroidColor
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Remove
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SmallFloatingActionButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import com.hanphone.blog.data.model.DocRender
import com.hanphone.blog.data.repo.BlogRepository
import com.hanphone.blog.ui.components.AppBackBar
import com.hanphone.blog.ui.components.DocPreviewSkeleton
import com.hanphone.blog.ui.components.ErrorBox
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.util.Locale
import kotlin.math.roundToInt

/**
 * 文库统一阅读页：
 * - docx / md：拉取服务端统一渲染的清洗后 HTML，无 JS 的 WebView 展示（带主题排版样式）；
 * - pdf：下载到缓存目录后使用系统 PdfRenderer 逐页渲染，支持缩放。
 * HTML 文档走 WebViewScreen（loadAsHtml + 不注入登录态），保留交互/样式。
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun DocReaderScreen(
    docId: String,
    title: String,
    docType: String,
    onBack: () -> Unit
) {
    val normalizedType = docType.removePrefix(".").lowercase(Locale.ROOT)
    val ext = normalizedType.ifBlank { "bin" }
    val fileName = "${title.ifBlank { docId }}.$ext"
    val context = LocalContext.current
    var prefs by remember { mutableStateOf(loadReaderPrefs(context)) }
    var showSettings by remember { mutableStateOf(false) }
    var progress by remember(docId) { mutableFloatStateOf(loadDocProgress(context, docId)) }

    Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.surface)) {
        AppBackBar(
            title = title.ifBlank { "文档" },
            onBack = onBack,
            actions = {
                if (normalizedType != "pdf") {
                    TextButton(onClick = { showSettings = true }) {
                        Text("Aa", fontWeight = FontWeight.SemiBold)
                    }
                }
                DocFileActionButtons(
                    docId = docId,
                    fileName = fileName,
                    mimeType = docMimeType(ext)
                )
            }
        )
        LinearProgressIndicator(
            progress = { progress.coerceIn(0f, 1f) },
            modifier = Modifier.fillMaxWidth().height(2.dp),
            color = MaterialTheme.colorScheme.primary,
            trackColor = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.35f)
        )
        if (normalizedType == "pdf") {
            PdfReader(
                docId = docId,
                initialProgress = progress,
                onProgress = { p ->
                    progress = p
                    saveDocProgress(context, docId, p)
                }
            )
        } else {
            TextDocReader(
                docId = docId,
                prefs = prefs,
                initialProgress = progress,
                onProgress = { p ->
                    progress = p
                    saveDocProgress(context, docId, p)
                }
            )
        }
    }
    if (showSettings) {
        DocReaderSettingsSheet(
            prefs = prefs,
            onChange = { next ->
                prefs = next
                saveReaderPrefs(context, next)
            },
            onDismiss = { showSettings = false }
        )
    }
}

@Composable
private fun TextDocReader(
    docId: String,
    prefs: DocReaderPrefs,
    initialProgress: Float,
    onProgress: (Float) -> Unit
) {
    val repo = remember { BlogRepository() }
    val uriHandler = LocalUriHandler.current
    val progressRef = remember(docId) { mutableFloatStateOf(initialProgress) }
    var lastReported by remember(docId) { mutableFloatStateOf(initialProgress) }
    var render by remember(docId) { mutableStateOf<DocRender?>(null) }
    var loading by remember(docId) { mutableStateOf(true) }
    var error by remember(docId) { mutableStateOf<String?>(null) }
    var attempt by remember(docId) { mutableIntStateOf(0) }

    LaunchedEffect(docId, attempt) {
        loading = true
        error = null
        runCatching { repo.docRender(docId) }
            .onSuccess { res ->
                val data = res.data
                if (res.flag && data != null) {
                    render = data
                    error = null
                } else {
                    error = res.message.ifBlank { "加载失败" }
                }
            }
            .onFailure { error = it.message ?: "加载失败" }
        loading = false
    }

    val scheme = MaterialTheme.colorScheme
    var webView by remember { mutableStateOf<WebView?>(null) }
    val html = remember(render?.html, scheme, prefs) {
        render?.html?.let { wrapReaderHtml(it, scheme, prefs) } ?: ""
    }

    Box(Modifier.fillMaxSize()) {
        when {
            loading && render == null -> DocPreviewSkeleton(Modifier.padding(top = 8.dp))
            error != null && render == null -> ErrorBox(error!!, onRetry = { attempt++ })
            render != null -> {
                LaunchedEffect(html) {
                    webView?.loadDataWithBaseURL(null, html, "text/html", "utf-8", null)
                }
                AndroidView(
                    factory = { ctx ->
                        WebView(ctx).apply {
                            settings.javaScriptEnabled = false
                            settings.domStorageEnabled = false
                            settings.allowFileAccess = false
                            settings.allowContentAccess = false
                            settings.builtInZoomControls = true
                            settings.displayZoomControls = false
                            settings.loadWithOverviewMode = true
                            settings.useWideViewPort = true
                            setBackgroundColor(AndroidColor.TRANSPARENT)
                            setOnScrollChangeListener { v, _, _, _, _ ->
                                if (v is WebView) {
                                    val max = (v.contentHeight * v.scale) - v.height
                                    if (max > 0) {
                                        val p = (v.scrollY.toFloat() / max).coerceIn(0f, 1f)
                                        progressRef.floatValue = p
                                        if (kotlin.math.abs(p - lastReported) >= 0.004f || p <= 0f || p >= 1f) {
                                            lastReported = p
                                            onProgress(p)
                                        }
                                    }
                                }
                            }
                            webViewClient = object : WebViewClient() {
                                override fun shouldOverrideUrlLoading(
                                    view: WebView?,
                                    request: WebResourceRequest?
                                ): Boolean {
                                    val uri = request?.url?.toString() ?: return false
                                    if (uri.startsWith("#")) return false
                                    if (uri.startsWith("http://") || uri.startsWith("https://")) {
                                        runCatching { uriHandler.openUri(uri) }
                                        return true
                                    }
                                    return false
                                }

                                override fun onPageFinished(view: WebView?, url: String?) {
                                    super.onPageFinished(view, url)
                                    val target = progressRef.floatValue
                                    if (view == null || target <= 0f) return
                                    view.postDelayed({
                                        val max = (view.contentHeight * view.scale) - view.height
                                        if (max > 0) view.scrollTo(0, (max * target).toInt())
                                    }, 120)
                                }
                            }
                            loadDataWithBaseURL(null, html, "text/html", "utf-8", null)
                        }.also { webView = it }
                    },
                    modifier = Modifier.fillMaxSize()
                )
            }
            else -> Text(
                "暂无内容",
                style = MaterialTheme.typography.bodyMedium,
                color = scheme.outline,
                modifier = Modifier.padding(24.dp)
            )
        }
    }
}

private fun hex(color: androidx.compose.ui.graphics.Color): String =
    String.format(Locale.US, "#%06X", 0xFFFFFF and color.toArgb())

private fun wrapReaderHtml(html: String, scheme: ColorScheme, prefs: DocReaderPrefs): String {
    val colors = readerColors(prefs.theme, scheme)
    val text = colors.text
    val surface = colors.background
    val muted = colors.muted
    val primary = colors.primary
    val border = colors.border
    val codeBg = colors.codeBg
    val fs = prefs.fontSize
    val lh = prefs.lineHeight
    return """
        <!DOCTYPE html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=5">
        <style>
          html,body { margin:0; padding:0; background:$surface; color:$text; }
          body { padding:16px 16px 40px; font-size:${fs}px; line-height:$lh;
                 font-family:-apple-system,"PingFang SC","Noto Sans SC",Roboto,sans-serif;
                 word-wrap:break-word; overflow-wrap:anywhere; }
          h1 { font-size:${(fs * 1.625f).toInt()}px; line-height:1.35; font-weight:700; margin:0 0 12px; }
          h2 { font-size:${(fs * 1.375f).toInt()}px; line-height:1.4; font-weight:600; margin:26px 0 10px; }
          h3 { font-size:${(fs * 1.1875f).toInt()}px; font-weight:600; margin:20px 0 8px; }
          h4,h5,h6 { font-size:${(fs * 1.0625f).toInt()}px; font-weight:600; margin:16px 0 6px; }
          p { margin:0 0 14px; }
          a { color:$primary; text-decoration:none; }
          strong,b { font-weight:600; }
          blockquote { margin:14px 0; padding:8px 14px; border-left:3px solid $primary;
                       background:$codeBg; color:$muted; border-radius:4px; }
          code { font-family:monospace; font-size:0.9em; background:$codeBg; padding:2px 4px; border-radius:4px; }
          pre { background:$codeBg; padding:12px 14px; border-radius:8px; overflow-x:auto; line-height:1.55; }
          pre code { background:transparent; padding:0; }
          img { max-width:100%; height:auto; border-radius:6px; display:block; margin:10px auto; }
          table { border-collapse:collapse; width:100%; margin:14px 0; display:block; overflow-x:auto; }
          th,td { border:1px solid $border; padding:6px 10px; text-align:left; }
          th { background:$codeBg; font-weight:600; }
          ul,ol { padding-left:22px; margin:0 0 14px; }
          li { margin:4px 0; }
          hr { border:none; border-top:1px solid $border; margin:20px 0; }
        </style></head><body>$html</body></html>
    """.trimIndent()
}

@Composable
private fun PdfReader(
    docId: String,
    initialProgress: Float,
    onProgress: (Float) -> Unit
) {
    val context = LocalContext.current
    val repo = remember { BlogRepository() }
    val scope = rememberCoroutineScope()
    val cacheFile = remember(docId) {
        File(context.cacheDir, "doc_pdf_${docId.hashCode().toUInt().toString(16)}.pdf")
    }
    var file by remember(docId) { mutableStateOf<File?>(null) }
    var pageSizes by remember(docId) { mutableStateOf<List<Pair<Int, Int>>>(emptyList()) }
    var loading by remember(docId) { mutableStateOf(true) }
    var error by remember(docId) { mutableStateOf<String?>(null) }
    var attempt by remember(docId) { mutableIntStateOf(0) }
    var zoom by remember(docId) { mutableFloatStateOf(1f) }
    val listState = rememberLazyListState()
    val initialPageProgress = remember(docId) { initialProgress }
    val currentPage by remember {
        derivedStateOf {
            if (pageSizes.isEmpty()) 1
            else (listState.firstVisibleItemIndex + 1).coerceIn(1, pageSizes.size)
        }
    }

    // 页数就绪后恢复上次阅读页码
    LaunchedEffect(file, pageSizes.size) {
        if (file != null && pageSizes.isNotEmpty() && initialPageProgress > 0f) {
            val target = ((pageSizes.size - 1) * initialPageProgress).roundToInt()
                .coerceIn(0, pageSizes.lastIndex)
            if (target > 0) listState.scrollToItem(target)
        }
    }
    // 当前页变化 → 记录阅读进度
    LaunchedEffect(currentPage, pageSizes.size) {
        if (pageSizes.isNotEmpty()) {
            val p = if (pageSizes.size > 1) {
                (currentPage - 1).toFloat() / (pageSizes.size - 1)
            } else 0f
            onProgress(p)
        }
    }

    LaunchedEffect(docId, attempt) {
        loading = true
        error = null
        try {
            val target = if (cacheFile.isFile && cacheFile.length() > 0) {
                cacheFile
            } else {
                val response = repo.docFile(docId)
                if (!response.isSuccessful) error("下载 PDF 失败（${response.code()}）")
                val body = response.body()
                if (response.isSuccessful && body != null) {
                    withContext(Dispatchers.IO) {
                        cacheFile.outputStream().use { out -> body.byteStream().use { it.copyTo(out) } }
                    }
                    cacheFile
                } else null
            }
            if (target != null) {
                val sizes = withContext(Dispatchers.IO) {
                    ParcelFileDescriptor.open(target, ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
                        PdfRenderer(pfd).use { renderer ->
                            (0 until renderer.pageCount).map { i ->
                                renderer.openPage(i).use { page -> page.width to page.height }
                            }
                        }
                    }
                }
                file = target
                pageSizes = sizes
                error = null
            } else if (error == null) {
                error = "下载 PDF 失败"
            }
        } catch (e: Exception) {
            error = e.message ?: "加载 PDF 失败"
        }
        loading = false
    }

    Box(Modifier.fillMaxSize()) {
        when {
            loading && file == null -> Column(
                Modifier.fillMaxSize(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center
            ) {
                CircularProgressIndicator()
                Text(
                    "正在加载 PDF…",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(top = 12.dp)
                )
            }
            error != null && file == null -> ErrorBox(error!!, onRetry = { attempt++ })
            file != null -> {
                val pdfFile = file!!
                BoxWithConstraints(Modifier.fillMaxSize()) {
                    val baseWidth = maxWidth
                    val viewportHeight = maxHeight
                    val hScroll = rememberScrollState()
                    Box(
                        Modifier.fillMaxSize()
                            .horizontalScroll(hScroll)
                            .clipToBounds()
                    ) {
                        LazyColumn(
                            state = listState,
                            modifier = Modifier
                                .width(baseWidth * zoom)
                                .height(viewportHeight),
                            contentPadding = PaddingValues(vertical = 12.dp)
                        ) {
                            items(pageSizes.size) { index ->
                                val size = pageSizes[index]
                                PdfPageImage(
                                    file = pdfFile,
                                    index = index,
                                    aspect = size.first.toFloat() / size.second.toFloat()
                                )
                                if (index != pageSizes.lastIndex) {
                                    Box(Modifier.height(10.dp))
                                }
                            }
                        }
                    }
                }
                // 当前页 / 总页数
                if (pageSizes.isNotEmpty()) {
                    Surface(
                        modifier = Modifier.align(Alignment.BottomStart).padding(16.dp),
                        shape = RoundedCornerShape(24.dp),
                        tonalElevation = 3.dp,
                        shadowElevation = 4.dp
                    ) {
                        Text(
                            "$currentPage / ${pageSizes.size}",
                            style = MaterialTheme.typography.labelMedium,
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp)
                        )
                    }
                }
                // 缩放按钮
                Surface(
                    modifier = Modifier.align(Alignment.BottomEnd).padding(16.dp),
                    shape = RoundedCornerShape(24.dp),
                    tonalElevation = 3.dp,
                    shadowElevation = 4.dp
                ) {
                    Row(
                        Modifier.padding(horizontal = 4.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        SmallFloatingActionButton(
                            onClick = { zoom = (zoom - 0.25f).coerceAtLeast(0.75f) },
                            containerColor = MaterialTheme.colorScheme.surfaceVariant
                        ) { Icon(Icons.Outlined.Remove, "缩小") }
                        Text(
                            "${(zoom * 100).toInt()}%",
                            style = MaterialTheme.typography.labelMedium,
                            modifier = Modifier.padding(horizontal = 10.dp)
                        )
                        SmallFloatingActionButton(
                            onClick = { zoom = (zoom + 0.25f).coerceAtMost(3f) },
                            containerColor = MaterialTheme.colorScheme.surfaceVariant
                        ) { Icon(Icons.Outlined.Add, "放大") }
                    }
                }
            }
        }
    }
}

@Composable
private fun PdfPageImage(file: File, index: Int, aspect: Float) {
    val bitmap by produceState<Bitmap?>(initialValue = null, key1 = file, key2 = index) {
        value = withContext(Dispatchers.IO) {
            renderPdfPage(file, index)
        }
    }
    Box(
        Modifier.fillMaxWidth().padding(horizontal = 12.dp),
        contentAlignment = Alignment.Center
    ) {
        val bmp = bitmap
        if (bmp == null) {
            Box(
                Modifier.fillMaxWidth().height(420.dp),
                contentAlignment = Alignment.Center
            ) { CircularProgressIndicator() }
        } else {
            Image(
                bitmap = bmp.asImageBitmap(),
                contentDescription = "第 ${index + 1} 页",
                contentScale = ContentScale.FillWidth,
                modifier = Modifier.fillMaxWidth().aspectRatio(aspect)
            )
        }
    }
}

private fun renderPdfPage(file: File, index: Int): Bitmap? {
    return runCatching {
        ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
            PdfRenderer(pfd).use { renderer ->
                renderer.openPage(index).use { page ->
                    val targetWidth = (page.width * 2).coerceIn(600, 1600)
                    val scale = targetWidth.toFloat() / page.width
                    val targetHeight = (page.height * scale).toInt().coerceAtLeast(1)
                    val bitmap = Bitmap.createBitmap(targetWidth, targetHeight, Bitmap.Config.ARGB_8888)
                    bitmap.eraseColor(AndroidColor.WHITE)
                    page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    bitmap
                }
            }
        }
    }.getOrNull()
}
