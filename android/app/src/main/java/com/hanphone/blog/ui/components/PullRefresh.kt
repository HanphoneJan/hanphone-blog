package com.hanphone.blog.ui.components

import androidx.compose.foundation.layout.BoxScope
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier

/**
 * 下拉刷新的统一接入点。
 *
 * 页面侧只写 `PullRefresh(vm) { 列表 }`，不再各自 import / 摆 `PullToRefreshBox`；
 * 但**重拉什么数据仍由各 VM 的 [refresh] 决定**——这正是之前「我的」页踩过的坑：
 * 刷新只重拉了统计、没重拉资料。新页面实现本接口时，refresh() 必须是完整的重新加载。
 */
interface PullRefreshHost {
    val refreshing: Boolean
    fun refresh()
}

/**
 * 顶部转圈**只属于用户的下拉手势**。
 *
 * VM 的 `refreshing` 有时会在「进页面首载」「删除后重拉」「换 Tab」时也置 true，
 * 直接把它接到 `isRefreshing` 上，每次进页面顶部都会闪一个转圈（「我的」页实测如此）。
 * 所以这里自己记住「这一轮是不是手势触发的」：手势开始时置位，刷新结束后清掉；
 * 不是手势触发的加载一律不显示指示器，首载交给各页自己的骨架屏。
 *
 * 拖拽过程中的指示器由 `PullToRefreshBox` 内部状态绘制，不受这里影响。
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun GestureGatedPullRefresh(
    isRefreshing: Boolean,
    onRefresh: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit
) {
    var pulledByUser by remember { mutableStateOf(false) }
    LaunchedEffect(isRefreshing) { if (!isRefreshing) pulledByUser = false }
    PullToRefreshBox(
        isRefreshing = isRefreshing && pulledByUser,
        onRefresh = {
            pulledByUser = true
            onRefresh()
        },
        modifier = modifier,
        content = content
    )
}

/** 有 VM 的页面统一用这个重载 */
@Composable
fun PullRefresh(
    host: PullRefreshHost,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit
) {
    GestureGatedPullRefresh(
        isRefreshing = host.refreshing,
        onRefresh = host::refresh,
        modifier = modifier,
        content = content
    )
}

/** 页面内自带刷新状态时用这个重载（如 Paging 的 `items.refresh()`、本地文件预览） */
@Composable
fun PullRefresh(
    refreshing: Boolean,
    onRefresh: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit
) {
    GestureGatedPullRefresh(
        isRefreshing = refreshing,
        onRefresh = onRefresh,
        modifier = modifier,
        content = content
    )
}
