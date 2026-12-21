package com.hanphone.blog.ui.docs

import android.content.Context
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Remove
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import java.util.Locale

/** 文库阅读偏好（与 Web 端 doc-reader-prefs 对齐：字号 / 行距 / 背景主题） */
data class DocReaderPrefs(
    val fontSize: Int = DEFAULT_FONT_SIZE,
    val lineHeight: Float = DEFAULT_LINE_HEIGHT,
    val theme: String = "auto"
) {
    companion object {
        const val MIN_FONT_SIZE = 13
        const val MAX_FONT_SIZE = 24
        const val DEFAULT_FONT_SIZE = 16
        const val DEFAULT_LINE_HEIGHT = 1.75f
    }
}

private const val PREFS_NAME = "doc_reader_prefs"
private const val KEY_FONT_SIZE = "font_size"
private const val KEY_LINE_HEIGHT = "line_height"
private const val KEY_THEME = "theme"

fun loadReaderPrefs(context: Context): DocReaderPrefs {
    val sp = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    val fontSize = sp.getInt(KEY_FONT_SIZE, DocReaderPrefs.DEFAULT_FONT_SIZE)
        .coerceIn(DocReaderPrefs.MIN_FONT_SIZE, DocReaderPrefs.MAX_FONT_SIZE)
    val lineHeight = sp.getFloat(KEY_LINE_HEIGHT, DocReaderPrefs.DEFAULT_LINE_HEIGHT)
        .coerceIn(1.2f, 2.4f)
    val theme = sp.getString(KEY_THEME, "auto") ?: "auto"
    return DocReaderPrefs(fontSize, lineHeight, theme)
}

fun saveReaderPrefs(context: Context, prefs: DocReaderPrefs) {
    context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
        .putInt(KEY_FONT_SIZE, prefs.fontSize)
        .putFloat(KEY_LINE_HEIGHT, prefs.lineHeight)
        .putString(KEY_THEME, prefs.theme)
        .apply()
}

/** 每篇文档阅读进度（0f-1f），按 docId 存本机 */
private fun progressKey(docId: String) = "progress_$docId"

fun loadDocProgress(context: Context, docId: String): Float =
    context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        .getFloat(progressKey(docId), 0f)
        .coerceIn(0f, 1f)

fun saveDocProgress(context: Context, docId: String, progress: Float) {
    context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
        .putFloat(progressKey(docId), progress.coerceIn(0f, 1f))
        .apply()
}

data class ReaderColors(
    val background: String,
    val text: String,
    val muted: String,
    val primary: String,
    val border: String,
    val codeBg: String
)

private fun colorHex(color: Color): String =
    String.format(Locale.US, "#%06X", 0xFFFFFF and android.graphics.Color.argb(
        (color.alpha * 255).toInt(),
        (color.red * 255).toInt(),
        (color.green * 255).toInt(),
        (color.blue * 255).toInt()
    ))

fun readerColors(theme: String, scheme: androidx.compose.material3.ColorScheme): ReaderColors {
    return when (theme) {
        "light" -> ReaderColors("#FFFFFF", "#0F172A", "#64748B", "#2563EB", "#E2E8F0", "#F8FAFC")
        "sepia" -> ReaderColors("#F7F1E3", "#3D3324", "#70593D", "#966628", "#D4C7AB", "#EBE1CB")
        "dark" -> ReaderColors("#111318", "#D9DDE5", "#9199A6", "#7DAAFF", "#3A404C", "#1C1F26")
        else -> ReaderColors(
            colorHex(scheme.surface),
            colorHex(scheme.onSurface),
            colorHex(scheme.onSurfaceVariant),
            colorHex(scheme.primary),
            colorHex(scheme.outlineVariant),
            colorHex(scheme.surfaceVariant)
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DocReaderSettingsSheet(
    prefs: DocReaderPrefs,
    onChange: (DocReaderPrefs) -> Unit,
    onDismiss: () -> Unit
) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp)
                .padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("阅读设置", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.weight(1f))
                TextButton(onClick = { onChange(DocReaderPrefs()) }) { Text("恢复默认") }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("字号", style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(end = 16.dp))
                IconButton(
                    onClick = { onChange(prefs.copy(fontSize = (prefs.fontSize - 1).coerceAtLeast(DocReaderPrefs.MIN_FONT_SIZE))) },
                    enabled = prefs.fontSize > DocReaderPrefs.MIN_FONT_SIZE
                ) { Icon(Icons.Outlined.Remove, "减小字号") }
                Text(
                    "${prefs.fontSize}",
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier.padding(horizontal = 8.dp)
                )
                IconButton(
                    onClick = { onChange(prefs.copy(fontSize = (prefs.fontSize + 1).coerceAtMost(DocReaderPrefs.MAX_FONT_SIZE))) },
                    enabled = prefs.fontSize < DocReaderPrefs.MAX_FONT_SIZE
                ) { Icon(Icons.Outlined.Add, "增大字号") }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("行距", style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(end = 8.dp))
                listOf(1.5f to "紧凑", 1.75f to "标准", 2.0f to "宽松").forEach { (value, label) ->
                    FilterChip(
                        selected = prefs.lineHeight == value,
                        onClick = { onChange(prefs.copy(lineHeight = value)) },
                        label = { Text(label) }
                    )
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("背景", style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(end = 8.dp))
                listOf("auto" to "跟随", "light" to "白", "sepia" to "护眼", "dark" to "夜间").forEach { (value, label) ->
                    FilterChip(
                        selected = prefs.theme == value,
                        onClick = { onChange(prefs.copy(theme = value)) },
                        label = { Text(label) }
                    )
                }
            }
        }
    }
}
