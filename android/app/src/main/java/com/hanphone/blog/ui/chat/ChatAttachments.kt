package com.hanphone.blog.ui.chat

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.InsertDriveFile
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.outlined.AudioFile
import androidx.compose.material.icons.outlined.BrokenImage
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.Download
import androidx.compose.material.icons.outlined.FolderZip
import androidx.compose.material.icons.outlined.Image
import androidx.compose.material.icons.outlined.VideoFile
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil.compose.AsyncImage
import coil.request.ImageRequest
import com.hanphone.blog.data.auth.TokenRefresher
import com.hanphone.blog.data.auth.TokenStore
import com.hanphone.blog.data.cache.ImageCaches
import com.hanphone.blog.data.chat.CallMessageMeta
import com.hanphone.blog.data.chat.ChatFiles
import com.hanphone.blog.ui.components.rememberToast
import com.hanphone.blog.util.Jwt
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import okhttp3.Headers
import java.util.Locale
import kotlin.math.roundToInt

private enum class ImageLoadState { LOADING, SUCCESS, ERROR }

private val MAX_IMAGE_WIDTH = 210.dp
private val MAX_IMAGE_HEIGHT = 240.dp
private val MIN_IMAGE_SIDE = 72.dp

/** 文件大小文案（对齐 Web：B / KB / MB） */
internal fun formatFileSize(bytes: Long): String {
    if (bytes < 0) return ""
    if (bytes < 1024) return "$bytes B"
    val kb = bytes / 1024.0
    if (kb < 1024) {
        return if (kb < 10) String.format(Locale.US, "%.1f KB", kb) else "${kb.roundToInt()} KB"
    }
    val mb = kb / 1024.0
    return if (mb < 10) String.format(Locale.US, "%.1f MB", mb) else "${mb.roundToInt()} MB"
}

/**
 * 私信图片附件：带 Authorization 加载 `/preview`（复用 CHAT 图片缓存分区），
 * 点击全屏预览，可下载原图到系统「下载」。
 */
@Composable
internal fun FileImageAttachment(
    meta: CallMessageMeta,
    modifier: Modifier = Modifier
) {
    val fileId = meta.fileId?.takeIf { it.isNotBlank() } ?: return
    val context = LocalContext.current
    val toast = rememberToast()
    val placeholderColor = MaterialTheme.colorScheme.surfaceContainerHigh
    val fgColor = MaterialTheme.colorScheme.onSurfaceVariant
    val scope = rememberCoroutineScope()
    val currentToken by TokenStore.token.collectAsState()
    var authToken by remember(fileId) {
        mutableStateOf(currentToken?.takeIf { !Jwt.isExpired(it, skewSeconds = 120) })
    }
    var reloadTick by remember(fileId) { mutableIntStateOf(0) }
    var retrying by remember(fileId) { mutableStateOf(false) }

    LaunchedEffect(fileId, currentToken) {
        val t = currentToken
        if (t == null) {
            authToken = null
            return@LaunchedEffect
        }
        authToken = if (Jwt.isExpired(t, skewSeconds = 120)) {
            TokenRefresher.refresh(t) ?: t
        } else {
            t
        }
    }

    // 重试：token 可能被服务端判过期（时钟偏差/提前失效），先强制续期一次再重建请求
    fun retryLoad() {
        if (retrying) return
        retrying = true
        scope.launch {
            try {
                val t = TokenStore.token.value
                if (t != null) {
                    authToken = TokenRefresher.refresh(t) ?: t
                }
                reloadTick++
            } finally {
                retrying = false
            }
        }
    }

    val request = remember(fileId, authToken, reloadTick) {
        authToken?.let { tk ->
            ImageRequest.Builder(context.applicationContext)
                .data(ChatFiles.previewUrl(fileId))
                .headers(Headers.Builder().add("Authorization", "Bearer $tk").build())
                .crossfade(180)
                .build()
        }
    }
    var loadState by remember(fileId, authToken, reloadTick) { mutableStateOf(ImageLoadState.LOADING) }
    val (imgWidth, imgHeight) = remember(meta.width, meta.height) {
        chatImageSize(meta.width, meta.height)
    }
    var showPreview by remember(fileId) { mutableStateOf(false) }
    var downloading by remember(fileId) { mutableStateOf(false) }

    fun downloadOriginal() {
        if (downloading) return
        downloading = true
        scope.launch {
            try {
                val saved = ChatFiles.downloadOriginal(
                    context = context,
                    fileId = fileId,
                    fileName = meta.name?.takeIf { it.isNotBlank() } ?: "图片",
                    mimeType = meta.mime
                )
                toast("已保存到下载：$saved")
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                toast("下载失败：${e.message ?: "请稍后重试"}")
            } finally {
                downloading = false
            }
        }
    }

    Box(
        modifier = modifier
            .size(imgWidth, imgHeight)
            .clip(RoundedCornerShape(10.dp))
            .background(placeholderColor),
        contentAlignment = Alignment.Center
    ) {
        val error = loadState == ImageLoadState.ERROR
        if (error) {
            Column(
                Modifier.fillMaxSize().clickable(enabled = !retrying) { retryLoad() }.padding(8.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center
            ) {
                Icon(
                    Icons.Outlined.BrokenImage,
                    contentDescription = null,
                    tint = fgColor,
                    modifier = Modifier.size(24.dp)
                )
                Text(
                    "图片加载失败",
                    style = MaterialTheme.typography.labelSmall,
                    color = fgColor,
                    modifier = Modifier.padding(top = 4.dp)
                )
                Text(
                    if (retrying) "重试中…" else "点击重试",
                    style = MaterialTheme.typography.labelSmall,
                    color = fgColor.copy(alpha = 0.72f)
                )
            }
        } else if (request == null) {
            CircularProgressIndicator(
                modifier = Modifier.size(22.dp),
                strokeWidth = 2.dp,
                color = fgColor
            )
        } else {
            AsyncImage(
                model = request,
                imageLoader = ImageCaches.loader(ImageCaches.Feature.CHAT),
                contentDescription = meta.name?.takeIf { it.isNotBlank() } ?: "图片",
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxSize()
                    .clickable(enabled = loadState == ImageLoadState.SUCCESS) { showPreview = true },
                onLoading = { loadState = ImageLoadState.LOADING },
                onSuccess = { loadState = ImageLoadState.SUCCESS },
                onError = { loadState = ImageLoadState.ERROR }
            )
            if (loadState == ImageLoadState.LOADING) {
                CircularProgressIndicator(
                    modifier = Modifier.size(22.dp),
                    strokeWidth = 2.dp,
                    color = fgColor
                )
            }
        }
    }

    if (showPreview && request != null) {
        ChatImagePreviewDialog(
            meta = meta,
            request = request,
            downloading = downloading,
            onDownload = { downloadOriginal() },
            onDismiss = { if (!downloading) showPreview = false }
        )
    }
}

/** 全屏图片预览：深色背景、可关闭，底部显示文件名与下载原图 */
@Composable
private fun ChatImagePreviewDialog(
    meta: CallMessageMeta,
    request: ImageRequest,
    downloading: Boolean,
    onDownload: () -> Unit,
    onDismiss: () -> Unit
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Box(Modifier.fillMaxSize().background(Color(0xFF0B0B0C))) {
            Column(
                Modifier
                    .fillMaxSize()
                    .statusBarsPadding()
                    .navigationBarsPadding()
                    .padding(12.dp)
            ) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    IconButton(onClick = onDismiss, enabled = !downloading) {
                        Icon(
                            Icons.Filled.Close,
                            contentDescription = "关闭",
                            tint = Color.White,
                            modifier = Modifier.size(22.dp)
                        )
                    }
                }
                Box(
                    Modifier.fillMaxWidth().weight(1f),
                    contentAlignment = Alignment.Center
                ) {
                    var state by remember(request) { mutableStateOf(ImageLoadState.LOADING) }
                    AsyncImage(
                        model = request,
                        imageLoader = ImageCaches.loader(ImageCaches.Feature.CHAT),
                        contentDescription = meta.name?.takeIf { it.isNotBlank() } ?: "图片预览",
                        contentScale = ContentScale.Fit,
                        modifier = Modifier.fillMaxSize(),
                        onLoading = { state = ImageLoadState.LOADING },
                        onSuccess = { state = ImageLoadState.SUCCESS },
                        onError = { state = ImageLoadState.ERROR }
                    )
                    when (state) {
                        ImageLoadState.LOADING -> CircularProgressIndicator(
                            modifier = Modifier.size(28.dp),
                            strokeWidth = 2.dp,
                            color = Color.White
                        )
                        ImageLoadState.ERROR -> Text(
                            "图片加载失败，请关闭后重试",
                            style = MaterialTheme.typography.bodyMedium,
                            color = Color.White.copy(alpha = 0.82f)
                        )
                        ImageLoadState.SUCCESS -> Unit
                    }
                }
                Row(
                    Modifier.fillMaxWidth().padding(top = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text(
                        meta.name?.takeIf { it.isNotBlank() } ?: "图片",
                        style = MaterialTheme.typography.labelMedium,
                        color = Color.White.copy(alpha = 0.85f),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                    Surface(
                        shape = RoundedCornerShape(8.dp),
                        color = Color.White.copy(alpha = 0.16f),
                        contentColor = Color.White,
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .clickable(enabled = !downloading, onClick = onDownload)
                    ) {
                        Row(
                            Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            if (downloading) {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(14.dp),
                                    strokeWidth = 2.dp,
                                    color = Color.White
                                )
                            } else {
                                Icon(
                                    Icons.Outlined.Download,
                                    contentDescription = null,
                                    tint = Color.White,
                                    modifier = Modifier.size(16.dp)
                                )
                            }
                            Text(
                                if (downloading) "下载中…" else "下载原图",
                                style = MaterialTheme.typography.labelMedium,
                                color = Color.White
                            )
                        }
                    }
                }
            }
        }
    }
}

/**
 * 私信非图片附件卡片：独立中性卡片（不跟发送/接收气泡共用底色）。
 * 类型图标（按类别着色）+ 文件名 + 大小 + 圆形下载按钮，整卡点击下载原文件。
 */
@Composable
internal fun FileAttachmentCard(
    meta: CallMessageMeta,
    modifier: Modifier = Modifier
) {
    val fileId = meta.fileId?.takeIf { it.isNotBlank() } ?: return
    val context = LocalContext.current
    val toast = rememberToast()
    val scope = rememberCoroutineScope()
    var downloading by remember(fileId) { mutableStateOf(false) }
    val density = LocalDensity.current
    val hairline = with(density) { 1.toDp() }
    val scheme = MaterialTheme.colorScheme
    val tint = fileTint(meta.name ?: "", meta.mime ?: "")
    val shape = RoundedCornerShape(10.dp)

    fun download() {
        if (downloading) return
        downloading = true
        scope.launch {
            try {
                val saved = ChatFiles.downloadOriginal(
                    context = context,
                    fileId = fileId,
                    fileName = meta.name?.takeIf { it.isNotBlank() } ?: "文件",
                    mimeType = meta.mime
                )
                toast("已保存到下载：$saved")
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                toast("下载失败：${e.message ?: "请稍后重试"}")
            } finally {
                downloading = false
            }
        }
    }

    Row(
        modifier = modifier
            .widthIn(min = 196.dp, max = 268.dp)
            .clip(shape)
            .background(scheme.surface)
            .border(BorderStroke(hairline, scheme.outlineVariant.copy(alpha = 0.7f)), shape)
            .clickable(enabled = !downloading, onClick = { download() })
            .padding(horizontal = 10.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Box(
            Modifier
                .size(40.dp)
                .clip(RoundedCornerShape(6.dp))
                .background(tint.copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                fileIcon(meta.name ?: "", meta.mime ?: ""),
                contentDescription = null,
                tint = tint,
                modifier = Modifier.size(22.dp)
            )
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                meta.name?.takeIf { it.isNotBlank() } ?: "未命名文件",
                style = MaterialTheme.typography.bodyMedium,
                color = scheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                formatFileSize(meta.size),
                style = MaterialTheme.typography.labelSmall,
                color = scheme.onSurfaceVariant,
                maxLines = 1
            )
        }
        Box(
            Modifier.size(32.dp).clip(CircleShape).background(scheme.surfaceContainerHigh),
            contentAlignment = Alignment.Center
        ) {
            if (downloading) {
                CircularProgressIndicator(
                    modifier = Modifier.size(16.dp),
                    strokeWidth = 2.dp,
                    color = scheme.primary
                )
            } else {
                Icon(
                    Icons.Outlined.Download,
                    contentDescription = "下载",
                    tint = scheme.onSurfaceVariant,
                    modifier = Modifier.size(18.dp)
                )
            }
        }
    }
}

private fun fileTint(name: String, mime: String): Color {
    val ext = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
    val lowerMime = mime.lowercase(Locale.ROOT)
    return when {
        ext == "pdf" || lowerMime == "application/pdf" -> Color(0xFFE5484D)
        ext in setOf("doc", "docx") || lowerMime.contains("word") -> Color(0xFF3B82F6)
        ext in setOf("xls", "xlsx", "csv") || lowerMime.contains("excel") ||
            lowerMime.contains("spreadsheet") -> Color(0xFF2E9E5B)
        ext in setOf("ppt", "pptx") || lowerMime.contains("presentation") -> Color(0xFFE07A2F)
        ext in setOf("zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz") ||
            lowerMime.contains("zip") || lowerMime.contains("compressed") -> Color(0xFFC98A1B)
        lowerMime.startsWith("audio/") || lowerMime.startsWith("video/") ||
            ext in setOf("mp3", "wav", "flac", "aac", "ogg", "m4a", "mp4", "mov", "mkv", "avi", "webm") ->
            Color(0xFF8B5CF6)
        ext in setOf("png", "jpg", "jpeg", "gif", "webp", "bmp", "avif", "heic") ||
            lowerMime.startsWith("image/") -> Color(0xFF12A594)
        else -> Color(0xFF6B7280)
    }
}

private fun chatImageSize(width: Int?, height: Int?): Pair<Dp, Dp> {
    val w = width?.takeIf { it > 0 } ?: 4
    val h = height?.takeIf { it > 0 } ?: 3
    val ratio = w.toFloat() / h.toFloat()
    var boxWidth: Dp
    var boxHeight: Dp
    if (ratio >= 1f) {
        boxWidth = MAX_IMAGE_WIDTH
        boxHeight = MAX_IMAGE_WIDTH / ratio
    } else {
        boxHeight = MAX_IMAGE_HEIGHT
        boxWidth = MAX_IMAGE_HEIGHT * ratio
    }
    boxWidth = boxWidth.coerceAtLeast(MIN_IMAGE_SIDE)
    boxHeight = boxHeight.coerceAtLeast(MIN_IMAGE_SIDE)
    return boxWidth to boxHeight
}

internal fun fileIcon(name: String, mime: String): ImageVector {
    val lower = name.lowercase(Locale.ROOT)
    val ext = lower.substringAfterLast('.', "")
    val lowerMime = mime.lowercase(Locale.ROOT)
    return when {
        ext in setOf("zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz") -> Icons.Outlined.FolderZip
        lowerMime.startsWith("image/") ||
            ext in setOf("png", "jpg", "jpeg", "gif", "webp", "bmp", "avif", "heic") -> Icons.Outlined.Image
        lowerMime.startsWith("video/") ||
            ext in setOf("mp4", "mov", "mkv", "avi", "webm") -> Icons.Outlined.VideoFile
        lowerMime.startsWith("audio/") ||
            ext in setOf("mp3", "wav", "flac", "aac", "ogg", "m4a") -> Icons.Outlined.AudioFile
        ext in setOf("pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "md", "csv", "json", "xml", "html", "htm", "epub") ->
            Icons.Outlined.Description
        else -> Icons.AutoMirrored.Outlined.InsertDriveFile
    }
}
