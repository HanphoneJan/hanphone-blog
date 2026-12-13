package com.hanphone.blog.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.hanphone.blog.ui.theme.DarkTextTertiary
import com.hanphone.blog.ui.theme.LightTextTertiary

/**
 * 行式表单：对齐腾讯会议「加入会议」那一套（2026-12 实测 com.tencent.wemeet.app）。
 *
 * 实测口径：白卡（圆角 24dp）+ 52dp 行 + label 左列 84dp（16sp 纯黑）+
 * 值 16sp（空值 #B0B6C3）+ 1 物理像素 #EBEBEB 发丝线（左端对齐 label，右端内缩 20dp）+
 * 聚焦只有光标、没有描边框 + 错误文案放在本行下方。
 *
 * 白画布下卡片与页面同色，靠 1dp 发丝边分界（与全站卡片同口径）。
 *
 * 用法：
 * ```
 * FormCard {
 *     FormField(username, { username = it }, "用户名", placeholder = "请输入用户名")
 *     FormDivider()
 *     FormField(password, { password = it }, "密码", mask = true, error = err)
 * }
 * ```
 * 一行 label 太长（>5 字）会折成两行、行高自动变高；弹窗等窄容器用 `stacked = true`（label 在上）。
 */

/** 三级文字色：#B0B6C3（暗色 #64748B），M3 ColorScheme 没有这个角色，按 surface 亮度切换。 */
val MaterialTheme.textTertiary: Color
    @Composable get() =
        if (colorScheme.surface.luminance() < 0.5f) DarkTextTertiary else LightTextTertiary

@Composable
fun FormCard(
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit
) {
    Surface(
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(24.dp),
        color = MaterialTheme.colorScheme.surface,
        border = cardBorder()
    ) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp), content = content)
    }
}

/** 卡内行分隔线：#EBEBEB 发丝线（0.5dp ≈ 1.4px，与 Flutter 端 `thickness: 0.5` 同值），
 * 左端天然对齐 label 列，右端由 [FormCard] 的内边距内缩 20dp。 */
@Composable
fun FormDivider(modifier: Modifier = Modifier) {
    HorizontalDivider(
        modifier = modifier.fillMaxWidth(),
        thickness = 0.5.dp,
        color = MaterialTheme.colorScheme.outlineVariant
    )
}

/**
 * 一行表单字段。无描边、无浮动 label；聚焦时只出光标，占位文字自动隐藏。
 *
 * @param error 非空时在行下方显示红色说明
 * @param mask 密码类：默认用密码掩码，[trailing] 里放可见性切换
 * @param stacked label 放在值上方（窄容器 / 多行文本用）
 */
@Composable
fun FormField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    placeholder: String? = null,
    singleLine: Boolean = true,
    minLines: Int = 1,
    enabled: Boolean = true,
    error: String? = null,
    mask: Boolean = false,
    stacked: Boolean = false,
    labelWidth: Dp = 84.dp,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    trailing: (@Composable () -> Unit)? = null
) {
    var focused by remember { mutableStateOf(false) }
    val textStyle = MaterialTheme.typography.bodyMedium.copy(
        fontSize = 16.sp,
        color = if (enabled) MaterialTheme.colorScheme.onSurface else MaterialTheme.textTertiary
    )
    val hintStyle = textStyle.copy(color = MaterialTheme.textTertiary)

    val field: @Composable () -> Unit = {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.TopStart) {
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                modifier = Modifier
                    .fillMaxWidth()
                    .onFocusChanged { focused = it.isFocused },
                enabled = enabled,
                singleLine = singleLine,
                minLines = minLines,
                textStyle = textStyle,
                cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                keyboardOptions = keyboardOptions,
                keyboardActions = keyboardActions,
                visualTransformation = if (mask) PasswordVisualTransformation() else VisualTransformation.None
            )
            if (value.isEmpty() && !focused && !placeholder.isNullOrEmpty()) {
                Text(placeholder, style = hintStyle, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }

    Column(modifier.fillMaxWidth()) {
        if (stacked) {
            Column(Modifier.fillMaxWidth().padding(top = 12.dp)) {
                Text(label, style = textStyle, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.heightIn(min = 6.dp))
                field()
            }
            if (error != null) FormError(error, 0.dp)
            Spacer(Modifier.heightIn(min = 12.dp))
        } else {
            Row(
                Modifier.fillMaxWidth().heightIn(min = 52.dp),
                verticalAlignment = if (singleLine) Alignment.CenterVertically else Alignment.Top
            ) {
                Text(
                    label,
                    style = textStyle,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier
                        .width(labelWidth)
                        .then(if (singleLine) Modifier else Modifier.padding(top = 14.dp))
                )
                Box(Modifier.weight(1f).then(if (singleLine) Modifier else Modifier.padding(top = 14.dp))) {
                    field()
                }
                if (trailing != null) {
                    Spacer(Modifier.width(8.dp))
                    trailing()
                }
            }
            if (error != null) FormError(error, labelWidth)
        }
    }
}

@Composable
private fun FormError(text: String, start: Dp) {
    Text(
        text,
        style = MaterialTheme.typography.labelSmall,
        color = MaterialTheme.colorScheme.error,
        modifier = Modifier.padding(start = start, top = 4.dp, bottom = 8.dp)
    )
}

/** 卡内开关行：52dp，label 左、开关右。 */
@Composable
fun FormSwitchRow(
    label: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    subtitle: String = ""
) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(label, style = MaterialTheme.typography.bodyMedium.copy(fontSize = 16.sp))
            if (subtitle.isNotBlank()) {
                Text(
                    subtitle,
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
        Switch(checked = checked, onCheckedChange = onCheckedChange)
    }
}
