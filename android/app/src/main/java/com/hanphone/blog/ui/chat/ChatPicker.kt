package com.hanphone.blog.ui.chat

import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.webkit.MimeTypeMap
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.FolderOpen
import androidx.compose.material.icons.outlined.Image
import androidx.compose.material.icons.outlined.PhotoCamera
import androidx.compose.material.icons.outlined.PhotoLibrary
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil.compose.AsyncImage
import com.hanphone.blog.data.chat.ChatFiles
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import com.hanphone.blog.ui.theme.AppButtonShape

internal data class GalleryImage(
    val uri: Uri,
    val name: String,
    val size: Long,
    val dateModified: Long
)

internal data class LocalFileItem(
    val uri: Uri,
    val name: String,
    val mime: String,
    val size: Long,
    val dateModified: Long
)

internal enum class LocalFileCategory(val label: String) {
    ALL("全部"),
    DOCUMENT("文档"),
    ARCHIVE("压缩包"),
    MEDIA("音视频"),
    OTHER("其他")
}

private val IMAGE_EXTS = setOf("png", "jpg", "jpeg", "gif", "webp", "bmp", "heic", "heif", "avif")
private val DOC_EXTS = setOf(
    "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "md", "csv",
    "json", "xml", "html", "htm", "epub", "rtf"
)
private val ARCHIVE_EXTS = setOf("zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz")
private val MEDIA_EXTS = setOf(
    "mp3", "wav", "flac", "aac", "ogg", "m4a",
    "mp4", "mov", "mkv", "avi", "webm"
)

private fun extensionOf(name: String): String =
    name.substringAfterLast('.', "").lowercase(Locale.ROOT)

private fun isImageFile(name: String, mime: String): Boolean {
    val lowerMime = mime.lowercase(Locale.ROOT)
    return lowerMime.startsWith("image/") || extensionOf(name) in IMAGE_EXTS
}

internal fun fileCategoryOf(name: String, mime: String): LocalFileCategory {
    val ext = extensionOf(name)
    val lowerMime = mime.lowercase(Locale.ROOT)
    return when {
        ext in DOC_EXTS || lowerMime == "application/pdf" ||
            lowerMime.contains("word") || lowerMime.contains("excel") ||
            lowerMime.contains("spreadsheet") || lowerMime.contains("presentation") ||
            lowerMime.startsWith("text/") -> LocalFileCategory.DOCUMENT
        ext in ARCHIVE_EXTS || lowerMime.contains("zip") || lowerMime.contains("compressed") ||
            lowerMime.contains("tar") -> LocalFileCategory.ARCHIVE
        ext in MEDIA_EXTS || lowerMime.startsWith("audio/") ||
            lowerMime.startsWith("video/") -> LocalFileCategory.MEDIA
        else -> LocalFileCategory.OTHER
    }
}

/** 扫描 MediaStore 最近图片（应用内相册页用），无需网络，按修改时间倒序。 */
internal suspend fun loadGalleryImages(context: Context): List<GalleryImage> =
    withContext(Dispatchers.IO) {
        val result = mutableListOf<GalleryImage>()
        val projection = arrayOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.DISPLAY_NAME,
            MediaStore.Images.Media.SIZE,
            MediaStore.Images.Media.DATE_MODIFIED
        )
        runCatching {
            context.contentResolver.query(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                projection,
                null,
                null,
                "${MediaStore.Images.Media.DATE_MODIFIED} DESC"
            )?.use { c ->
                val idIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
                val nameIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media.DISPLAY_NAME)
                val sizeIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media.SIZE)
                val dateIdx = c.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_MODIFIED)
                while (c.moveToNext() && result.size < 300) {
                    val size = c.getLong(sizeIdx)
                    if (size <= 0L) continue
                    val name = c.getString(nameIdx)?.takeIf { it.isNotBlank() } ?: continue
                    val id = c.getLong(idIdx)
                    val uri = ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)
                    result += GalleryImage(
                        uri = uri,
                        name = name,
                        size = size,
                        dateModified = c.getLong(dateIdx) * 1000L
                    )
                }
            }
        }
        result
    }

/** Android 11+ 需「所有文件访问」才能列出其他应用写入的文档；低版本不受限制。 */
internal fun hasAllFilesAccess(): Boolean =
    Build.VERSION.SDK_INT < Build.VERSION_CODES.R || Environment.isExternalStorageManager()

internal fun allFilesAccessIntent(context: Context): Intent =
    Intent(
        Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
        Uri.parse("package:${context.packageName}")
    )

/** 扫描 MediaStore 最近文件（应用内文件页用）；图片交给相册页，这里跳过。 */
internal suspend fun loadLocalFiles(context: Context): List<LocalFileItem> =
    withContext(Dispatchers.IO) {
        val result = mutableListOf<LocalFileItem>()
        val projection = mutableListOf(
            MediaStore.Files.FileColumns._ID,
            MediaStore.Files.FileColumns.DISPLAY_NAME,
            MediaStore.Files.FileColumns.MIME_TYPE,
            MediaStore.Files.FileColumns.SIZE,
            MediaStore.Files.FileColumns.DATE_MODIFIED
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            projection += MediaStore.Files.FileColumns.RELATIVE_PATH
        }
        runCatching {
            val collection = MediaStore.Files.getContentUri("external")
            context.contentResolver.query(
                collection,
                projection.toTypedArray(),
                null,
                null,
                "${MediaStore.Files.FileColumns.DATE_MODIFIED} DESC"
            )?.use { c ->
                val idIdx = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns._ID)
                val nameIdx = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns.DISPLAY_NAME)
                val mimeIdx = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns.MIME_TYPE)
                val sizeIdx = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns.SIZE)
                val dateIdx = c.getColumnIndexOrThrow(MediaStore.Files.FileColumns.DATE_MODIFIED)
                val pathIdx = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    c.getColumnIndex(MediaStore.Files.FileColumns.RELATIVE_PATH)
                } else -1
                while (c.moveToNext() && result.size < 500) {
                    val name = c.getString(nameIdx)?.takeIf { it.isNotBlank() } ?: continue
                    if (name.startsWith(".")) continue
                    val size = c.getLong(sizeIdx)
                    if (size <= 0L) continue
                    if (pathIdx >= 0) {
                        val path = c.getString(pathIdx).orEmpty()
                        if (path.startsWith("Android/data") || path.startsWith("Android/obb") ||
                            path.startsWith("Android/media")) continue
                    }
                    var mime = c.getString(mimeIdx).orEmpty()
                    if (mime == "vnd.android.document/directory") continue
                    if (mime.isBlank()) {
                        mime = MimeTypeMap.getSingleton()
                            .getMimeTypeFromExtension(extensionOf(name))
                            ?: "application/octet-stream"
                    }
                    if (isImageFile(name, mime)) continue
                    val id = c.getLong(idIdx)
                    val uri = ContentUris.withAppendedId(collection, id)
                    result += LocalFileItem(
                        uri = uri,
                        name = name,
                        mime = mime,
                        size = size,
                        dateModified = c.getLong(dateIdx) * 1000L
                    )
                }
            }
        }
        result
    }

private fun formatPickerDate(epochMs: Long): String {
    if (epochMs <= 0L) return ""
    val now = Calendar.getInstance()
    val then = Calendar.getInstance().apply { timeInMillis = epochMs }
    val sameDay = now.get(Calendar.YEAR) == then.get(Calendar.YEAR) &&
        now.get(Calendar.DAY_OF_YEAR) == then.get(Calendar.DAY_OF_YEAR)
    return if (sameDay) {
        SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(epochMs))
    } else if (now.get(Calendar.YEAR) == then.get(Calendar.YEAR)) {
        SimpleDateFormat("M月d日", Locale.CHINESE).format(Date(epochMs))
    } else {
        SimpleDateFormat("yyyy年M月d日", Locale.CHINESE).format(Date(epochMs))
    }
}

@Composable
private fun PickerHairline() {
    val density = LocalDensity.current
    HorizontalDivider(
        thickness = with(density) { 1.toDp() },
        color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.45f)
    )
}

/** 附件来源底部面板：相册 / 拍摄 / 文件 */
@Composable
internal fun AttachSourceSheetContent(
    onGallery: () -> Unit,
    onCamera: () -> Unit,
    onFile: () -> Unit
) {
    Column(
        Modifier.fillMaxWidth().navigationBarsPadding().padding(start = 12.dp, end = 12.dp, top = 4.dp, bottom = 24.dp)
    ) {
        Text(
            "发送",
            style = MaterialTheme.typography.titleSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(start = 12.dp, bottom = 14.dp)
        )
        Row(Modifier.fillMaxWidth()) {
            AttachSourceItem(Icons.Outlined.PhotoLibrary, "相册", onGallery, Modifier.weight(1f))
            AttachSourceItem(Icons.Outlined.PhotoCamera, "拍摄", onCamera, Modifier.weight(1f))
            AttachSourceItem(Icons.Outlined.FolderOpen, "文件", onFile, Modifier.weight(1f))
        }
    }
}

@Composable
private fun AttachSourceItem(
    icon: ImageVector,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier.clickable(onClick = onClick).padding(vertical = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Box(
            Modifier.size(60.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(MaterialTheme.colorScheme.surfaceContainerHigh),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = label, tint = MaterialTheme.colorScheme.onSurface, modifier = Modifier.size(28.dp))
        }
        Text(
            label,
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(top = 8.dp)
        )
    }
}

/** 应用内相册选择页（全屏）：3 列缩略图、单选高亮、右上/底部确认发送 */
@Composable
internal fun GalleryPickerDialog(
    onDismiss: () -> Unit,
    onConfirm: (Uri) -> Unit,
    onSystemGallery: () -> Unit
) {
    val context = LocalContext.current
    var images by remember { mutableStateOf<List<GalleryImage>?>(null) }
    var selected by remember { mutableStateOf<Uri?>(null) }

    LaunchedEffect(Unit) {
        images = loadGalleryImages(context)
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surface) {
            Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()) {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    IconButton(onClick = onDismiss) {
                        Icon(Icons.Outlined.Close, contentDescription = "关闭")
                    }
                    Text(
                        "选择图片",
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold
                    )
                    Spacer(Modifier.weight(1f))
                    TextButton(onClick = onSystemGallery) { Text("系统相册") }
                }
                Box(Modifier.fillMaxWidth().weight(1f)) {
                    val list = images
                    when {
                        list == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(modifier = Modifier.size(28.dp), strokeWidth = 2.dp)
                        }
                        list.isEmpty() -> Column(
                            Modifier.fillMaxSize(),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Center
                        ) {
                            Icon(
                                Icons.Outlined.Image,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.outline,
                                modifier = Modifier.size(44.dp)
                            )
                            Text(
                                "相册里还没有照片",
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.padding(top = 10.dp, bottom = 12.dp)
                            )
                            TextButton(onClick = onSystemGallery) { Text("打开系统相册") }
                        }
                        else -> LazyVerticalGrid(
                            columns = GridCells.Fixed(3),
                            modifier = Modifier.fillMaxSize(),
                            contentPadding = PaddingValues(2.dp),
                            horizontalArrangement = Arrangement.spacedBy(2.dp),
                            verticalArrangement = Arrangement.spacedBy(2.dp)
                        ) {
                            items(list, key = { it.uri.toString() }) { image ->
                                val isSelected = selected == image.uri
                                Box(
                                    Modifier
                                        .aspectRatio(1f)
                                        .clip(RoundedCornerShape(4.dp))
                                        .clickable { selected = image.uri }
                                ) {
                                    AsyncImage(
                                        model = image.uri,
                                        contentDescription = image.name,
                                        contentScale = ContentScale.Crop,
                                        modifier = Modifier.fillMaxSize()
                                    )
                                    if (isSelected) {
                                        Box(
                                            Modifier.fillMaxSize()
                                                .border(3.dp, MaterialTheme.colorScheme.primary, RoundedCornerShape(4.dp))
                                        )
                                        Box(
                                            Modifier.align(Alignment.TopEnd)
                                                .padding(4.dp)
                                                .size(22.dp)
                                                .clip(CircleShape)
                                                .background(MaterialTheme.colorScheme.primary),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(
                                                Icons.Filled.Check,
                                                contentDescription = "已选中",
                                                tint = MaterialTheme.colorScheme.onPrimary,
                                                modifier = Modifier.size(14.dp)
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                if (!images.isNullOrEmpty()) {
                    Button(
                        shape = AppButtonShape,
                        onClick = { selected?.let(onConfirm) },
                        enabled = selected != null,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp).height(46.dp)
                    ) {
                        Text("发送")
                    }
                }
            }
        }
    }
}

/** 应用内文件选择页（全屏）：分类筛选 + 最近文件 + 超限置灰 + SAF 兜底入口 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LocalFilePickerDialog(
    reloadKey: Int = 0,
    onRequestFileAccess: () -> Unit = {},
    onDismiss: () -> Unit,
    onConfirm: (LocalFileItem) -> Unit,
    onBrowseAll: () -> Unit
) {
    val context = LocalContext.current
    var files by remember { mutableStateOf<List<LocalFileItem>?>(null) }
    var category by remember { mutableStateOf(LocalFileCategory.ALL) }
    var selected by remember { mutableStateOf<LocalFileItem?>(null) }

    LaunchedEffect(reloadKey) {
        files = null
        selected = null
        files = loadLocalFiles(context)
    }

    val filtered = remember(files, category) {
        files.orEmpty().filter { category == LocalFileCategory.ALL || fileCategoryOf(it.name, it.mime) == category }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surface) {
            Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()) {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    IconButton(onClick = onDismiss) {
                        Icon(Icons.Outlined.Close, contentDescription = "关闭")
                    }
                    Text(
                        "选择文件",
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold
                    )
                }
                Row(
                    Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    LocalFileCategory.entries.forEach { item ->
                        FilterChip(
                            selected = category == item,
                            onClick = { category = item },
                            label = { Text(item.label) }
                        )
                    }
                }
                if (!hasAllFilesAccess()) {
                    Row(
                        Modifier.fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 4.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(MaterialTheme.colorScheme.surfaceContainerLow)
                            .padding(start = 12.dp, end = 4.dp, top = 2.dp, bottom = 2.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            "系统限制：目前只能看到本应用保存的文件",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.weight(1f)
                        )
                        TextButton(onClick = onRequestFileAccess) { Text("允许访问文件") }
                    }
                }
                Box(Modifier.fillMaxWidth().weight(1f)) {
                    val list = files
                    when {
                        list == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(modifier = Modifier.size(28.dp), strokeWidth = 2.dp)
                        }
                        filtered.isEmpty() -> Column(
                            Modifier.fillMaxSize(),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Center
                        ) {
                            Icon(
                                Icons.Outlined.FolderOpen,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.outline,
                                modifier = Modifier.size(44.dp)
                            )
                            Text(
                                if (list.isEmpty()) "没有找到最近文件" else "该分类下没有文件",
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.padding(top = 10.dp, bottom = 12.dp)
                            )
                            TextButton(onClick = onBrowseAll) { Text("浏览全部文件…") }
                        }
                        else -> LazyColumn(Modifier.fillMaxSize()) {
                            itemsIndexed(filtered, key = { _, item -> item.uri.toString() }) { index, item ->
                                val tooLarge = item.size > ChatFiles.MAX_UPLOAD_BYTES
                                val isSelected = selected == item.uri
                                val itemAlpha = if (tooLarge) 0.45f else 1f
                                Row(
                                    Modifier.fillMaxWidth()
                                        .background(
                                            if (isSelected) MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.45f)
                                            else Color.Transparent
                                        )
                                        .clickable {
                                            if (tooLarge) {
                                                Toast.makeText(context, "文件不能超过 20MB", Toast.LENGTH_SHORT).show()
                                            } else {
                                                selected = item
                                            }
                                        }
                                        .padding(horizontal = 16.dp, vertical = 10.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Box(
                                        Modifier.size(40.dp)
                                            .clip(RoundedCornerShape(10.dp))
                                            .background(MaterialTheme.colorScheme.surfaceContainerHigh),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(
                                            fileIcon(item.name, item.mime),
                                            contentDescription = null,
                                            tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = itemAlpha),
                                            modifier = Modifier.size(22.dp)
                                        )
                                    }
                                    Column(
                                        Modifier.weight(1f).padding(start = 12.dp),
                                        verticalArrangement = Arrangement.spacedBy(2.dp)
                                    ) {
                                        Text(
                                            item.name,
                                            style = MaterialTheme.typography.bodyMedium,
                                            color = MaterialTheme.colorScheme.onSurface.copy(alpha = itemAlpha),
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        Text(
                                            buildString {
                                                append(formatFileSize(item.size))
                                                val date = formatPickerDate(item.dateModified)
                                                if (date.isNotBlank()) append(" · ").append(date)
                                            },
                                            style = MaterialTheme.typography.labelSmall,
                                            color = MaterialTheme.colorScheme.outline,
                                            maxLines = 1
                                        )
                                    }
                                    if (tooLarge) {
                                        Text(
                                            "超过 20MB",
                                            style = MaterialTheme.typography.labelSmall,
                                            color = MaterialTheme.colorScheme.error,
                                            modifier = Modifier.padding(start = 8.dp)
                                        )
                                    } else if (isSelected) {
                                        Box(
                                            Modifier.padding(start = 8.dp).size(22.dp).clip(CircleShape)
                                                .background(MaterialTheme.colorScheme.primary),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Icon(
                                                Icons.Filled.Check,
                                                contentDescription = "已选中",
                                                tint = MaterialTheme.colorScheme.onPrimary,
                                                modifier = Modifier.size(14.dp)
                                            )
                                        }
                                    } else {
                                        Spacer(Modifier.width(22.dp))
                                    }
                                }
                                if (index < filtered.lastIndex) PickerHairline()
                            }
                        }
                    }
                }
                Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
                    Button(
                        shape = AppButtonShape,
                        onClick = { selected?.let(onConfirm) },
                        enabled = selected != null,
                        modifier = Modifier.fillMaxWidth().height(46.dp)
                    ) {
                        Text("发送")
                    }
                    if (!filtered.isEmpty()) {
                        TextButton(
                            onClick = onBrowseAll,
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Text("浏览全部文件…", color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }
        }
    }
}
