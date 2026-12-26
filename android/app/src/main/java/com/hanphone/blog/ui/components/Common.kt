package com.hanphone.blog.ui.components

import android.content.Context
import android.view.View
import android.view.inputmethod.InputMethodManager
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.Send
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.hanphone.blog.data.cache.ImageCaches
import com.hanphone.blog.ui.theme.RecommendGold
import com.hanphone.blog.util.resolveImageUrl
import kotlinx.coroutines.delay
import com.hanphone.blog.ui.theme.AppButtonShape

/** 居中加载 */
@Composable
fun LoadingBox(modifier: Modifier = Modifier) {
    Box(modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        CircularProgressIndicator()
    }
}

/** 错误 + 重试 */
@Composable
fun ErrorBox(message: String, onRetry: () -> Unit, modifier: Modifier = Modifier) {
    Column(
        modifier.fillMaxSize().padding(32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Icon(Icons.Outlined.Warning, null, tint = MaterialTheme.colorScheme.error, modifier = Modifier.size(36.dp))
        Text(
            message,
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(top = 12.dp)
        )
        Button(shape = AppButtonShape, onClick = onRetry, modifier = Modifier.padding(top = 16.dp)) { Text("重试") }
    }
}

/** 空数据 */
@Composable
fun EmptyBox(message: String, modifier: Modifier = Modifier) {
    Box(modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
        Text(message, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.outline)
    }
}

/** 头像：有 URL 显图，否则显示占位首字；图片加载失败同占位首字兜底。feature 决定图片归属的磁盘缓存分区 */
@Composable
fun Avatar(
    url: String?,
    name: String,
    size: Dp = 36.dp,
    modifier: Modifier = Modifier,
    shape: Shape = CircleShape,
    feature: ImageCaches.Feature = ImageCaches.Feature.CHAT
) {
    val resolved = remember(url) { url?.let { resolveImageUrl(it) } }
    var failed by remember(resolved) { mutableStateOf(false) }
    if (resolved != null && !failed) {
        AsyncImage(
            model = resolved,
            imageLoader = ImageCaches.loader(feature),
            contentDescription = name,
            modifier = modifier.size(size).clip(shape),
            contentScale = ContentScale.Crop,
            onError = { failed = true }
        )
    } else {
        AvatarPlaceholder(name, size, modifier, shape)
    }
}

/** 头像缺省占位：取名称首字符 */
@Composable
private fun AvatarPlaceholder(
    name: String,
    size: Dp,
    modifier: Modifier = Modifier,
    shape: Shape = CircleShape
) {
    Box(
        modifier.then(Modifier.size(size).clip(shape).background(MaterialTheme.colorScheme.primaryContainer)),
        contentAlignment = Alignment.Center
    ) {
        Text(
            name.firstOrNull()?.toString() ?: "匿",
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onPrimaryContainer
        )
    }
}

/** 博主徽章：文章评论、随笔评论、留言板共用（统一「博主」胶囊） */
@Composable
fun AdminBadge(modifier: Modifier = Modifier) {
    Surface(
        modifier = modifier,
        shape = RoundedCornerShape(4.dp),
        color = MaterialTheme.colorScheme.primaryContainer,
        contentColor = MaterialTheme.colorScheme.onPrimaryContainer
    ) {
        Text(
            "博主",
            style = MaterialTheme.typography.labelSmall,
            modifier = Modifier.padding(horizontal = 5.dp, vertical = 1.dp)
        )
    }
}

/** 区块标题 */
@Composable
fun SectionTitle(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        style = MaterialTheme.typography.titleMedium,
        fontWeight = FontWeight.SemiBold,
        modifier = modifier
    )
}

/** 列表底部加载状态 */
@Composable
fun ListFooter(
    loadingMore: Boolean,
    hasMore: Boolean,
    showText: Boolean,
    mod: Modifier = Modifier
) {
    Box(
        Modifier.fillMaxWidth().padding(top = 8.dp, bottom = 12.dp).then(mod),
        contentAlignment = Alignment.Center
    ) {
        when {
            loadingMore -> CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp)
            showText && !hasMore -> Text(
                "— 已到底啦 —",
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.outline
            )
        }
    }
}

/** 详情页底部操作项（点赞/评论/分享等）：图标+文字单行紧凑排布，父容器用 SpaceEvenly 分布 */
@Composable
fun BottomActionItem(
    icon: ImageVector,
    label: String,
    onClick: () -> Unit,
    tint: Color = MaterialTheme.colorScheme.onSurfaceVariant,
    modifier: Modifier = Modifier
) {
    Row(
        modifier.clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 8.dp).then(modifier),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Icon(icon, contentDescription = label, modifier = Modifier.size(20.dp), tint = tint)
        Text(
            label,
            style = MaterialTheme.typography.labelMedium,
            color = tint,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

/**
 * 紧凑返回栏：替代 M3 TopAppBar（默认 64dp 偏高）的 44dp 行。
 * 子页（项目/文库/留言/友链/设置/详情/登录等）统一使用；含标题与可选右侧动作。
 */
@Composable
fun AppBackBar(
    title: String,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    actions: @Composable RowScope.() -> Unit = {}
) {
    Row(
        modifier.fillMaxWidth().height(44.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        IconButton(onClick = onBack, modifier = Modifier.size(40.dp)) {
            Icon(Icons.AutoMirrored.Outlined.ArrowBack, "返回")
        }
        Text(
            title,
            style = MaterialTheme.typography.titleMedium,
            fontWeight = FontWeight.SemiBold,
            color = MaterialTheme.colorScheme.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f)
        )
        actions()
        Spacer(Modifier.width(8.dp))
    }
}

/**
 * 搜索框：腾讯会议「搜索/历史会议」同款（2026-12 实测 com.tencent.wemeet.app）。
 *
 * 实测口径：44dp 高、左右内边距 16dp、无聚焦框；图标 20dp（墨迹 16.4dp，
 * 描边 1.5dp）、颜色 #4E5461；占位 15sp #7B818F 全不透明。
 * 圆角按全 App 小圆角尺度收为 10dp（不再做成全圆角胶囊）。
 * 底色取白、与页面用 1px #EBEBEB 发丝线分界（腾讯用「填充低一档 + 柔和阴影」，
 * 我们是 0 投影体系，改用发丝线，两者在纯白页上观感一致）。
 *
 * [readOnly] + [onClick]：首页那种「点了进搜索页」的入口，视觉与可输入版完全一致。
 * [trailing]：右侧附加控件（首页的筛选按钮），给了就不再显示清除按钮。
 */
@Composable
fun SearchField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    readOnly: Boolean = false,
    onClick: (() -> Unit)? = null,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    keyboardActions: KeyboardActions = KeyboardActions.Default,
    trailing: (@Composable RowScope.() -> Unit)? = null
) {
    var focused by remember { mutableStateOf(false) }
    val textStyle = MaterialTheme.typography.bodyMedium.copy(fontSize = 15.sp)
    val hintStyle = textStyle.copy(color = MaterialTheme.colorScheme.onSurfaceVariant)
    // 白画布：白底 + 发丝边；深色沿用原来的 surfaceVariant 底色、无描边
    val dark = MaterialTheme.colorScheme.surface.luminance() < 0.5f

    Surface(
        modifier = modifier.fillMaxWidth().height(44.dp),
        shape = RoundedCornerShape(10.dp),
        color = if (dark) MaterialTheme.colorScheme.surfaceVariant else MaterialTheme.colorScheme.surface,
        contentColor = MaterialTheme.colorScheme.onSurfaceVariant,
        border = if (dark) null else BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant)
    ) {
        Row(
            Modifier
                .fillMaxSize()
                .padding(start = 16.dp, end = if (trailing != null) 6.dp else 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(
                Icons.Outlined.Search,
                null,
                Modifier.size(20.dp),
                tint = MaterialTheme.colorScheme.tertiary
            )
            Spacer(Modifier.width(8.dp))
            Box(
                Modifier
                    .weight(1f)
                    .then(
                        if (readOnly && onClick != null) Modifier.clickable(onClick = onClick)
                        else Modifier
                    ),
                contentAlignment = Alignment.CenterStart
            ) {
                if (readOnly) {
                    Text(placeholder, style = hintStyle, maxLines = 1, overflow = TextOverflow.Ellipsis)
                } else {
                    BasicTextField(
                        value = value,
                        onValueChange = onValueChange,
                        modifier = Modifier.fillMaxWidth().onFocusChanged { focused = it.isFocused },
                        singleLine = true,
                        textStyle = textStyle.copy(color = MaterialTheme.colorScheme.onSurface),
                        cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                        keyboardOptions = keyboardOptions,
                        keyboardActions = keyboardActions
                    )
                    // 聚焦时隐藏占位：否则光标与占位文字叠在一起（文库页实测过）
                    if (value.isEmpty() && !focused) {
                        Text(placeholder, style = hintStyle, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            if (!readOnly && value.isNotEmpty()) {
                IconButton(onClick = { onValueChange("") }, modifier = Modifier.size(28.dp)) {
                    Icon(
                        Icons.Filled.Close,
                        "清除搜索",
                        Modifier.size(18.dp),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
            trailing?.invoke(this)
        }
    }
}

/** 收起软键盘 */
fun hideKeyboard(context: Context, view: View) {
    val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager ?: return
    imm.hideSoftInputFromWindow(view.windowToken, 0)
}

/**
 * 键盘弹出时所需底边补偿：(IME - 导航栏) 内边距差值。
 * Scaffold 已统一预留导航栏内边距，若再直接 imePadding 会双重抬升/残留空白；
 * 主 Tab（底部导航）与子页（无底栏）通用：键盘弹出时恰好贴齐键盘顶。
 */
@Composable
fun Modifier.imeLiftAboveKeyboard(): Modifier {
    val density = LocalDensity.current
    val pad = with(density) {
        (WindowInsets.ime.getBottom(this) - WindowInsets.navigationBars.getBottom(this))
            .coerceAtLeast(0)
            .toDp()
    }
    return padding(bottom = pad)
}

/**
 * 底部评论/留言输入条（钉在页面底部，键盘弹出时上浮）：
 * BasicTextField 胶囊 + 发送；左侧/右侧可放操作（如点赞/分享）；
 * 回复目标非空时顶部显示「回复 @xxx ✕」小条。约 44dp 高，替代 M3 弹窗输入。
 */
@Composable
fun CommentInputBar(
    value: String,
    onValueChange: (String) -> Unit,
    onSend: () -> Unit,
    sendEnabled: Boolean,
    placeholder: String,
    modifier: Modifier = Modifier,
    replyName: String? = null,
    onCancelReply: () -> Unit = {},
    subtitle: String? = null,
    autoFocus: Boolean = false,
    leading: @Composable RowScope.() -> Unit = {},
    trailing: @Composable RowScope.() -> Unit = {}
) {
    // 轻量底部条：细分割线 + 底色（不用重投影，避免与页面割裂）
    // 键盘弹出时按 (IME - 导航栏) 精确抬升，避免 Scaffold 已做导航栏内边距造成的残差空白
    val focusRequester = remember { FocusRequester() }
    if (autoFocus) {
        // 等一小段让自身布局稳定后再请求焦点并拉起输入法
        LaunchedEffect(Unit) {
            delay(180)
            focusRequester.requestFocus()
        }
    }
    Column(modifier.fillMaxWidth().imeLiftAboveKeyboard()) {
        HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.15f))
        Surface(color = MaterialTheme.colorScheme.background) {
            Column {
                if (replyName != null) {
                Row(
                    Modifier.fillMaxWidth().padding(start = 16.dp, top = 2.dp, end = 4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("回复 @$replyName", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.primary)
                    Spacer(Modifier.weight(1f))
                    IconButton(onClick = onCancelReply, modifier = Modifier.size(28.dp)) {
                        Icon(Icons.Filled.Close, "取消回复", modifier = Modifier.size(16.dp), tint = MaterialTheme.colorScheme.outline)
                    }
                }
            } else if (subtitle != null) {
                Text(
                    subtitle,
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(start = 16.dp, top = 4.dp)
                )
            }
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                leading()
                Surface(
                    modifier = Modifier.weight(1f),
                    shape = RoundedCornerShape(10.dp),
                    color = MaterialTheme.colorScheme.surfaceContainerHigh,
                    contentColor = MaterialTheme.colorScheme.onSurfaceVariant
                ) {
                    BasicTextField(
                        value = value,
                        onValueChange = onValueChange,
                        modifier = Modifier.fillMaxWidth().focusRequester(focusRequester).padding(horizontal = 14.dp, vertical = 10.dp),
                        textStyle = MaterialTheme.typography.bodyMedium.copy(color = MaterialTheme.colorScheme.onSurface),
                        cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                        keyboardActions = KeyboardActions(onSend = { if (sendEnabled) onSend() }),
                        decorationBox = { inner ->
                            Box {
                                if (value.isEmpty()) {
                                    Text(
                                        placeholder,
                                        style = MaterialTheme.typography.bodyMedium,
                                        color = MaterialTheme.colorScheme.outline,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                inner()
                            }
                        }
                    )
                }
                IconButton(onClick = onSend, enabled = sendEnabled, modifier = Modifier.size(40.dp)) {
                    Icon(
                        Icons.Outlined.Send,
                        "发送",
                        modifier = Modifier.size(20.dp),
                        tint = if (sendEnabled) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline
                    )
                }
                trailing()
            }
            }
        }
    }
}
/**
 * 推荐星（全 App 统一）。
 *
 * 琥珀黄实心星 + 固定尺寸：不参与文字测量（不会被同行文字挤成一条线），
 * 也不受主题影响（`colorScheme.tertiary` 在浅色主题下是 slate-600，看着就是黑星）。
 * 后台的带底版本是 `ui/admin/AdminCommon.kt` 的 `AdminStarMark`，同样用 [RecommendGold]。
 */
@Composable
fun RecommendStar(
    modifier: Modifier = Modifier,
    size: Dp = 14.dp,
    contentDescription: String = "推荐"
) {
    Icon(
        Icons.Filled.Star,
        contentDescription = contentDescription,
        tint = RecommendGold,
        modifier = modifier.size(size)
    )
}

/**
 * 卡片描边：白画布下用 1dp #EBEBEB 与页面分界；深色主题保持原来的无描边（深色不用动）。
 */
@Composable
fun cardBorder(): BorderStroke =
    if (MaterialTheme.colorScheme.surface.luminance() > 0.5f) {
        BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant)
    } else {
        // 深色卡片保持原来的无描边：透明 1dp 不占布局、也看不见
        BorderStroke(1.dp, Color.Transparent)
    }
