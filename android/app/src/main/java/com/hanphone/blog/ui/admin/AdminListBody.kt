package com.hanphone.blog.ui.admin

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.hanphone.blog.ui.components.AppBackBar

/**
 * 后台列表的三态（骨架 / 空态 / 列表）统一入口。
 * 每行后自动加 [AdminDivider]，分页列表把「加载更多」放在 [footer]。
 */
@Composable
fun <T> AdminListBody(
    loading: Boolean,
    list: List<T>,
    emptyText: String,
    key: ((T) -> Any)? = null,
    footer: (@Composable () -> Unit)? = null,
    row: @Composable (T) -> Unit
) {
    when {
        loading && list.isEmpty() -> AdminLoading()
        list.isEmpty() -> AdminEmpty(emptyText)
        else -> LazyColumn(Modifier.fillMaxWidth()) {
            if (key != null) {
                items(list, key = key) { item ->
                    row(item)
                    AdminDivider()
                }
            } else {
                items(list) { item ->
                    row(item)
                    AdminDivider()
                }
            }
            if (footer != null) item { footer() }
        }
    }
}

/**
 * 复杂行（行内容较长、需要自定义 items/key/footer）时用这个：
 * 只统一「骨架 / 空态 / 列表」三态，列表结构仍写在调用处（里面可继续放 LazyColumn/Column）。
 */
@Composable
fun AdminListFrame(
    loading: Boolean,
    empty: Boolean,
    emptyText: String,
    content: @Composable () -> Unit
) {
    when {
        loading && empty -> AdminLoading()
        empty -> AdminEmpty(emptyText)
        else -> content()
    }
}

/** 分页列表底部：还有下一页时显示「加载更多 / 加载中」 */
@Composable
fun AdminLoadMoreFooter(
    hasMore: Boolean,
    loadingMore: Boolean,
    onLoadMore: () -> Unit
) {
    if (!hasMore) return
    Box(Modifier.fillMaxWidth().padding(12.dp), contentAlignment = Alignment.Center) {
        if (loadingMore) {
            CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp)
        } else {
            TextButton(onClick = onLoadMore) { Text("加载更多") }
        }
    }
}

/**
 * 后台表单页：整页表单（标题 + 返回 + 右侧保存），不再用弹窗。
 *
 * 弹窗只留给「破坏性确认」这类一两个字的决定；新增/编辑要填一堆字段，
 * 整页才装得下 84dp label 列与 52dp 行（254dp 宽的弹窗把 label 和值都挤变形了）。
 */
@Composable
fun AdminFormPage(
    title: String,
    onDismiss: () -> Unit,
    onSave: () -> Unit,
    saving: Boolean = false,
    enabled: Boolean = true,
    saveText: String = "保存",
    content: @Composable ColumnScope.() -> Unit
) {
    Dialog(
        onDismissRequest = { if (!saving) onDismiss() },
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                AppBackBar(
                    title = title,
                    onBack = onDismiss,
                    actions = {
                        TextButton(onClick = onSave, enabled = enabled && !saving) {
                            Text(if (saving) "保存中…" else saveText)
                        }
                    }
                )
                HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                Column(
                    Modifier
                        .weight(1f)
                        .verticalScroll(rememberScrollState())
                        .navigationBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                    content = content
                )
            }
        }
    }
}
