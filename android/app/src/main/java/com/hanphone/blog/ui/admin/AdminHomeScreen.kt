package com.hanphone.blog.ui.admin

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AccountCircle
import androidx.compose.material.icons.outlined.Book
import androidx.compose.material.icons.outlined.Build
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.Email
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.FolderOpen
import androidx.compose.material.icons.outlined.Insights
import androidx.compose.material.icons.outlined.LocalFireDepartment
import androidx.compose.material.icons.outlined.People
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.outlined.TravelExplore
import androidx.compose.material.icons.outlined.EditNote
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

/**
 * 管理中心：仅管理员可见（入口在「我的」页，由 TokenStore.isAdmin 控制）。
 * 纯入口列表，不放统计数据——统计在「站点概览」里。
 */
@Composable
fun AdminHomeScreen(
    onBack: () -> Unit,
    onOpenDashboard: () -> Unit,
    onOpenVisitors: () -> Unit,
    onOpenEssays: () -> Unit,
    onOpenBlogs: () -> Unit,
    onOpenComments: () -> Unit,
    onOpenTags: () -> Unit,
    onOpenTypes: () -> Unit,
    onOpenFriendLinks: () -> Unit,
    onOpenProjects: () -> Unit,
    onOpenDocs: () -> Unit,
    onOpenFiles: () -> Unit,
    onOpenPersonal: () -> Unit,
    onOpenUsers: () -> Unit,
    onOpenInsight: () -> Unit
) {
    AdminScaffold(title = "管理中心", onBack = onBack) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            Text(
                "内容发布后，网页详情页与列表均通过 ISR 自动更新（通常 5 分钟内）；无需重新构建部署。",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(vertical = 10.dp)
            )
            AdminSectionTitle("内容")
            AdminEntry(Icons.Outlined.EditNote, "随笔", "发布 / 编辑 / 附件上传", onOpenEssays)
            AdminDivider()
            AdminEntry(Icons.Outlined.Description, "博客", "列表管理 · Markdown 编辑", onOpenBlogs)
            AdminDivider()
            AdminEntry(Icons.Outlined.Email, "评论", "查看与删除", onOpenComments)
            AdminDivider()
            AdminEntry(Icons.Outlined.Folder, "文库", "文件 · 教程 · 参考资料", onOpenDocs)

            AdminSectionTitle("分类与链接")
            AdminEntry(Icons.Outlined.Book, "标签", "增删改 · 关联文章数", onOpenTags)
            AdminDivider()
            AdminEntry(Icons.Outlined.Book, "分类", "增删改 · 分类图", onOpenTypes)
            AdminDivider()
            AdminEntry(Icons.Outlined.Share, "友链", "审核 / 推荐 / 编辑", onOpenFriendLinks)
            AdminDivider()
            AdminEntry(Icons.Outlined.Build, "项目", "作品展示维护", onOpenProjects)

            AdminSectionTitle("站点")
            AdminEntry(Icons.Outlined.Insights, "站点概览", "访问 / 评论 / 点赞趋势", onOpenDashboard)
            AdminDivider()
            AdminEntry(Icons.Outlined.TravelExplore, "访客明细", "UV / PV · IP 归属地 · 清理", onOpenVisitors)
            AdminDivider()
            AdminEntry(Icons.Outlined.LocalFireDepartment, "聚合数据", "立即采集热点与模型榜单", onOpenInsight)
            AdminDivider()
            AdminEntry(
                Icons.Outlined.FolderOpen,
                "文件管理",
                "浏览 · 上传 · 删除（admin-file）",
                onOpenFiles,
                tint = Color(0xFFE0A02C)
            )
            AdminDivider()
            AdminEntry(
                Icons.Outlined.AccountCircle,
                "个人中心",
                "站点资料 · 技能 · 作品 · MCP 密钥",
                onOpenPersonal,
                tint = Color(0xFF2C7BE5)
            )
            AdminDivider()
            AdminEntry(
                Icons.Outlined.People,
                "用户",
                "编辑 · 权限 · 重置密码 · 删除",
                onOpenUsers,
                tint = Color(0xFF7A6FF0)
            )
        }
    }
}
