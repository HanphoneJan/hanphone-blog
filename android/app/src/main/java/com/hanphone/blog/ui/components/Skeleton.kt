package com.hanphone.blog.ui.components

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Card
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * 骨架屏：用与真实内容同构的占位块 + 扫光动画替代全屏转圈，
 * 页面布局在加载前后保持稳定，感知等待时间更短。
 *
 * 动画值在绘制阶段读取（drawWithCache 内），不触发重组。
 */

/** 基础骨架块：半透明底色 + 从左到右的高光扫过 */
@Composable
fun SkeletonBox(modifier: Modifier = Modifier, shape: Shape = RoundedCornerShape(6.dp)) {
    val progress = rememberShimmerProgress()
    val base = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.10f)
    val sheen = MaterialTheme.colorScheme.onSurface.copy(alpha = 0.20f)
    Box(
        modifier
            .clip(shape)
            .background(base)
            .drawWithCache {
                onDrawWithContent {
                    drawContent()
                    val w = size.width
                    val x = progress.value * w * 2f - w
                    drawRect(
                        Brush.linearGradient(
                            0f to Color.Transparent,
                            0.5f to sheen,
                            1f to Color.Transparent,
                            start = Offset(x, 0f),
                            end = Offset(x + w, size.height)
                        )
                    )
                }
            }
    )
}

@Composable
private fun rememberShimmerProgress(): State<Float> {
    val transition = rememberInfiniteTransition(label = "skeleton")
    return transition.animateFloat(
        initialValue = -1f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(1200, easing = LinearEasing)),
        label = "skeletonProgress"
    )
}

/** 首页文章卡片骨架（对应 ArticleCard：封面 16:9 + 标题两行 + 简介 + 徽章行） */
@Composable
fun ArticleCardSkeleton(showPicture: Boolean = true, modifier: Modifier = Modifier) {
    OutlinedCard(border = cardBorder(),
        modifier = modifier.fillMaxWidth(),
        shape = RoundedCornerShape(10.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
        elevation = CardDefaults.cardElevation(defaultElevation = 0.dp)
    ) {
        Column {
            if (showPicture) {
                SkeletonBox(Modifier.fillMaxWidth().aspectRatio(16f / 9f), RoundedCornerShape(4.dp))
            }
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SkeletonBox(Modifier.fillMaxWidth(0.85f).height(17.dp), RoundedCornerShape(4.dp))
                SkeletonBox(Modifier.fillMaxWidth(0.55f).height(17.dp), RoundedCornerShape(4.dp))
                SkeletonBox(Modifier.fillMaxWidth(0.92f).height(12.dp), RoundedCornerShape(4.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    SkeletonBox(Modifier.size(52.dp, 18.dp), RoundedCornerShape(4.dp))
                    Spacer(Modifier.weight(1f))
                    SkeletonBox(Modifier.size(76.dp, 11.dp), RoundedCornerShape(4.dp))
                }
            }
        }
    }
}

/** 文章列表骨架（首页信息流） */
@Composable
fun ArticleListSkeleton(modifier: Modifier = Modifier, count: Int = 3) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        repeat(count) { ArticleCardSkeleton(showPicture = true) }
    }
}

/** 行列表骨架：头像(可省) + 两行文字。留言板 / 友链 / 搜索结果 / 归档通用 */
@Composable
fun RowListSkeleton(
    modifier: Modifier = Modifier,
    count: Int = 6,
    leading: Dp? = 44.dp,
    leadingShape: Shape = CircleShape,
    contentPadding: Dp = 16.dp,
    lines: Int = 2,
    trailing: Dp? = null
) {
    Column(modifier.fillMaxWidth().padding(horizontal = contentPadding)) {
        repeat(count) {
            Row(
                Modifier.fillMaxWidth().padding(vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                if (leading != null) SkeletonBox(Modifier.size(leading), leadingShape)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                    val factors = listOf(if (lines >= 3) 0.5f else 0.45f, 0.78f, 0.62f)
                    repeat(lines.coerceIn(1, 3)) { index ->
                        SkeletonBox(
                            Modifier.fillMaxWidth(factors[index]).height(if (index == 0) 14.dp else 12.dp),
                            RoundedCornerShape(4.dp)
                        )
                    }
                }
                if (trailing != null) {
                    SkeletonBox(Modifier.size(trailing, 11.dp), RoundedCornerShape(4.dp))
                }
            }
        }
    }
}

/** 随笔动态骨架（对应 MomentsRow：头像 + 昵称 + 多行正文 + 九宫格 + 时间） */
@Composable
fun MomentsSkeleton(modifier: Modifier = Modifier, count: Int = 3) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        repeat(count) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 4.dp),
                verticalAlignment = Alignment.Top,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                // 与 MomentsRow 一致：头像为 44dp 圆角方形
                SkeletonBox(Modifier.size(44.dp), RoundedCornerShape(8.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    SkeletonBox(Modifier.size(92.dp, 14.dp), RoundedCornerShape(4.dp))
                    repeat(5) { index ->
                        SkeletonBox(
                            Modifier.fillMaxWidth(if (index == 4) 0.7f else 1f).height(14.dp),
                            RoundedCornerShape(4.dp)
                        )
                    }
                    // 九宫格最多 3×3，与加载后的列表高度一致
                    repeat(3) {
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            repeat(3) { SkeletonBox(Modifier.weight(1f).aspectRatio(1f), RoundedCornerShape(6.dp)) }
                        }
                    }
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        SkeletonBox(Modifier.size(120.dp, 11.dp), RoundedCornerShape(4.dp))
                        Spacer(Modifier.weight(1f))
                        repeat(3) {
                            SkeletonBox(Modifier.size(24.dp), RoundedCornerShape(4.dp))
                            Spacer(Modifier.size(4.dp))
                        }
                    }
                }
            }
        }
    }
}

/** 文章详情骨架：标题 + 元信息行 + 正文（对应 DetailHeader + Markdown） */
@Composable
fun ArticleDetailSkeleton(modifier: Modifier = Modifier) {
    Column(
        modifier.fillMaxWidth().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        SkeletonBox(Modifier.fillMaxWidth(0.92f).height(24.dp), RoundedCornerShape(4.dp))
        SkeletonBox(Modifier.fillMaxWidth(0.55f).height(24.dp), RoundedCornerShape(4.dp))
        Spacer(Modifier.height(4.dp))
        Row(
            Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            SkeletonBox(Modifier.size(44.dp, 20.dp), RoundedCornerShape(4.dp))
            SkeletonBox(Modifier.size(18.dp), CircleShape)
            SkeletonBox(Modifier.size(56.dp, 11.dp), RoundedCornerShape(4.dp))
            SkeletonBox(Modifier.size(64.dp, 11.dp), RoundedCornerShape(4.dp))
            Spacer(Modifier.weight(1f))
            SkeletonBox(Modifier.size(48.dp, 11.dp), RoundedCornerShape(4.dp))
        }
        Spacer(Modifier.height(4.dp))
        // 封面：多数文章带 firstPicture，预留 16:9 避免正文整体下移
        SkeletonBox(Modifier.fillMaxWidth().aspectRatio(16f / 9f), RoundedCornerShape(10.dp))
        Spacer(Modifier.height(4.dp))
        repeat(6) { index ->
            SkeletonBox(
                Modifier.fillMaxWidth(if (index == 5) 0.46f else 1f).height(14.dp),
                RoundedCornerShape(4.dp)
            )
        }
        Spacer(Modifier.height(8.dp))
        repeat(4) { index ->
            SkeletonBox(
                Modifier.fillMaxWidth(if (index == 3) 0.72f else 1f).height(14.dp),
                RoundedCornerShape(4.dp)
            )
        }
    }
}

/** 随笔详情骨架：头像 + 昵称/时间 + 正文（随笔详情没有大标题） */
@Composable
fun EssayDetailSkeleton(modifier: Modifier = Modifier) {
    Column(
        modifier.fillMaxWidth().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            SkeletonBox(Modifier.size(42.dp), RoundedCornerShape(8.dp))
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                SkeletonBox(Modifier.size(96.dp, 14.dp), RoundedCornerShape(4.dp))
                SkeletonBox(Modifier.size(64.dp, 11.dp), RoundedCornerShape(4.dp))
            }
        }
        Spacer(Modifier.height(6.dp))
        repeat(5) { index ->
            SkeletonBox(
                Modifier.fillMaxWidth(if (index == 4) 0.62f else 1f).height(14.dp),
                RoundedCornerShape(4.dp)
            )
        }
        Spacer(Modifier.height(8.dp))
        repeat(3) { index ->
            SkeletonBox(
                Modifier.fillMaxWidth(if (index == 2) 0.7f else 1f).height(14.dp),
                RoundedCornerShape(4.dp)
            )
        }
    }
}

/** 文档预览骨架：标题 + 元信息 + Markdown 正文 */
@Composable
fun DocPreviewSkeleton(modifier: Modifier = Modifier) {
    Column(
        modifier.fillMaxWidth().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        SkeletonBox(Modifier.fillMaxWidth(0.7f).height(22.dp), RoundedCornerShape(4.dp))
        SkeletonBox(Modifier.size(120.dp, 11.dp), RoundedCornerShape(4.dp))
        Spacer(Modifier.height(8.dp))
        repeat(5) { index ->
            SkeletonBox(
                Modifier.fillMaxWidth(if (index == 4) 0.55f else 1f).height(14.dp),
                RoundedCornerShape(4.dp)
            )
        }
        Spacer(Modifier.height(8.dp))
        repeat(4) { index ->
            SkeletonBox(
                Modifier.fillMaxWidth(if (index == 3) 0.72f else 1f).height(14.dp),
                RoundedCornerShape(4.dp)
            )
        }
    }
}

/** 首页「最近随笔」横向卡片骨架（对应 220×208 的 EssayPreviewCard） */
@Composable
fun RecentEssaysSkeleton(modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SkeletonBox(Modifier.size(96.dp, 18.dp), RoundedCornerShape(4.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            repeat(2) { SkeletonBox(Modifier.size(220.dp, 208.dp), RoundedCornerShape(10.dp)) }
        }
    }
}

/** 收藏列表骨架：类型徽标 + 标题/副标题 + 右侧收藏图标 */
@Composable
fun BookmarkListSkeleton(modifier: Modifier = Modifier, count: Int = 6) {
    Column(modifier.fillMaxWidth()) {
        repeat(count) {
            Row(
                Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 12.dp, bottom = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                SkeletonBox(Modifier.size(46.dp, 20.dp), RoundedCornerShape(6.dp))
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    SkeletonBox(Modifier.fillMaxWidth(0.55f).height(16.dp), RoundedCornerShape(4.dp))
                    SkeletonBox(Modifier.fillMaxWidth(0.35f).height(11.dp), RoundedCornerShape(4.dp))
                }
                Spacer(Modifier.width(8.dp))
                SkeletonBox(Modifier.size(22.dp), RoundedCornerShape(4.dp))
            }
            HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.1f))
        }
    }
}
