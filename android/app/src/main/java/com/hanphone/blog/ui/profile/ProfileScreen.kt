package com.hanphone.blog.ui.profile

import android.widget.Toast
import androidx.compose.foundation.Image
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.outlined.AutoStories
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.outlined.AdminPanelSettings
import androidx.compose.material.icons.outlined.BookmarkBorder
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Surface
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
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.hilt.navigation.compose.hiltViewModel
import com.hanphone.blog.R
import com.hanphone.blog.ui.components.cardBorder
import com.hanphone.blog.data.auth.TokenStore
import com.hanphone.blog.data.cache.ImageCaches
import com.hanphone.blog.data.cache.NotificationBadge
import com.hanphone.blog.data.model.User
import com.hanphone.blog.ui.components.AppBackBar
import com.hanphone.blog.ui.components.FormCard
import com.hanphone.blog.ui.components.FormDivider
import com.hanphone.blog.ui.components.FormField
import com.hanphone.blog.ui.components.imeLiftAboveKeyboard
import com.hanphone.blog.ui.components.rememberToast
import com.hanphone.blog.ui.components.PullRefresh
import com.hanphone.blog.ui.components.Avatar
import com.hanphone.blog.ui.components.SectionTitle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import com.hanphone.blog.util.UrlRules
import com.hanphone.blog.util.emailError
import com.hanphone.blog.util.isValidEmail
import com.hanphone.blog.util.passwordError

/** 技术文档站（VuePress 独立站点，带 PWA 离线包）。 */
private const val DOCS_SITE_URL = "https://docs.hanphone.cn/"

/** 我的：身份区 + 站点统计 + 账号 / 站点入口（通知/收藏/友链/技术文档/设置/管理）。
 *  热点、项目、文库、音乐库、照片墙、留言板等内容型入口已迁到首页宫格，
 *  **不要在这里再放一份**（两处都有等于两处都找不到）。
 *  「技术文档」是站外站点链接（docs.hanphone.cn），不属于上述内容型入口。 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProfileScreen(
    onLogin: () -> Unit,
    onOpenFriendLinks: () -> Unit,
    onOpenSettings: () -> Unit,
    onOpenNotifications: () -> Unit,
    onOpenBookmarks: () -> Unit,
    onOpenAdmin: () -> Unit
) {
    val vm: ProfileViewModel = hiltViewModel()
    val stats = vm.stats
    val visits = vm.visits
    val unreadNotifications by NotificationBadge.unread.collectAsState()
    val token by TokenStore.token.collectAsState()
    val userId by TokenStore.userId.collectAsState()
    val userName by TokenStore.nickname.collectAsState()
    val userAvatar by TokenStore.avatar.collectAsState()
    val userType by TokenStore.userType.collectAsState()
    var showEditProfile by remember { mutableStateOf(false) }
    val uriHandler = LocalUriHandler.current

    // 登录态变化时拉取完整资料（头像/昵称/用户名）
    LaunchedEffect(userId) { vm.loadProfile(userId) }

    // 展示优先级：网络资料 > 本地登录态缓存
    val displayName = vm.profile?.nickname?.takeIf { it.isNotBlank() } ?: (userName ?: "云林访客")
    val displayAvatar = vm.profile?.avatar ?: userAvatar
    val displayUsername = vm.profile?.username ?: ""

    PullRefresh(vm, Modifier.fillMaxSize()) {
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp)
        ) {
        // ===== 身份区 =====
        // 身份只画一处：头像/昵称统一用 displayName/displayAvatar（服务端资料优先、TokenStore 兜底），
        // 不再额外放一张「已登录」卡片，避免同一份信息出现两次（旧卡片还读 TokenStore，可能显示旧昵称）。
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            if (token != null) {
                Box(
                    Modifier
                        .clickable { showEditProfile = true }
                        .semantics {
                            contentDescription = "编辑资料"
                            role = Role.Button
                        }
                ) {
                    Avatar(url = displayAvatar, name = displayName, size = 76.dp, feature = ImageCaches.Feature.PROFILE)
                    // 铅笔角标：替代原来那行「点击头像可修改资料」提示
                    Box(
                        Modifier
                            .align(Alignment.BottomEnd)
                            .size(22.dp)
                            .clip(CircleShape)
                            .background(MaterialTheme.colorScheme.primary)
                            .border(2.dp, MaterialTheme.colorScheme.surface, CircleShape),
                        contentAlignment = Alignment.Center
                    ) {
                        Icon(
                            Icons.Filled.Edit,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onPrimary,
                            modifier = Modifier.size(12.dp)
                        )
                    }
                }
                Text(
                    displayName,
                    style = MaterialTheme.typography.titleLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().padding(top = 10.dp, start = 24.dp, end = 24.dp)
                )
                // 用户名最小高度占位：资料加载出 @用户名 时不再顶动下方内容；heightIn 可随字号放大
                Box(
                    Modifier.heightIn(min = 20.dp).padding(horizontal = 24.dp),
                    contentAlignment = Alignment.Center
                ) {
                    if (displayUsername.isNotBlank()) {
                        Text("@$displayUsername", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            } else {
                // 未登录：博客图标占位（对齐网站图标，不再用文字「云」）
                Image(
                    painter = painterResource(R.drawable.ic_blog),
                    contentDescription = "云林有风",
                    modifier = Modifier.size(80.dp).clip(CircleShape),
                    contentScale = ContentScale.Crop
                )
                Text("云林有风", style = MaterialTheme.typography.titleLarge, modifier = Modifier.padding(top = 10.dp))
                Text("Hanphone 的个人博客 · 记录与分享", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(
                    "登录后可聊天、点赞、评论",
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(top = 6.dp)
                )
                Button(onClick = onLogin, modifier = Modifier.padding(top = 14.dp)) { Text("登录") }
            }
        }

        // ===== 站点统计 =====
        OutlinedCard(border = cardBorder(),
            modifier = Modifier.fillMaxWidth(),
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
            elevation = CardDefaults.cardElevation(defaultElevation = 0.dp)
        ) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    StatItem((stats?.blogCount ?: 0).toString(), "博客")
                    StatItem((stats?.essayCount ?: 0).toString(), "随笔")
                    StatItem((stats?.projectCount ?: 0).toString(), "项目")
                    StatItem((stats?.messageCount ?: 0).toString(), "留言")
                    StatItem((stats?.docCount ?: 0).toString(), "文档")
                }
                HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.2f))
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("累计访问量", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text((visits ?: 0).toString(), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        // ===== 账号相关入口 =====
        // 只有「跟着账号走」的才留在这一页：通知、收藏、友链、设置。
        // 内容/工具型入口（热点/项目/文库/音乐库/照片墙/留言板）在首页宫格。
        OutlinedCard(border = cardBorder(),
            modifier = Modifier.fillMaxWidth(),
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
            elevation = CardDefaults.cardElevation(defaultElevation = 0.dp)
        ) {
            Column {
                MoreRow(
                    Icons.Outlined.Notifications,
                    "通知",
                    if (unreadNotifications > 0) "$unreadNotifications 条未读" else "评论与回复提醒",
                    onOpenNotifications
                )
                HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.12f))
                MoreRow(Icons.Outlined.BookmarkBorder, "我的收藏", "博客 · 随笔 · 文档", onOpenBookmarks)
                HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.12f))
                MoreRow(Icons.Outlined.Share, "友链", "小伙伴的博客", onOpenFriendLinks)
                HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.12f))
                MoreRow(Icons.Outlined.AutoStories, "技术文档", "笔记 · 算法训练") {
                    uriHandler.openUri(DOCS_SITE_URL)
                }
                HorizontalDivider(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.12f))
                MoreRow(Icons.Outlined.Settings, "设置", "账号与偏好", onOpenSettings)
            }
        }

        // ===== 管理入口（仅管理员）=====
        if (userType == "1") {
            SectionTitle("管理")
            OutlinedCard(border = cardBorder(),
                modifier = Modifier.fillMaxWidth(),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                elevation = CardDefaults.cardElevation(defaultElevation = 0.dp)
            ) {
                MoreRow(Icons.Outlined.AdminPanelSettings, "管理中心", "内容 · 站点 · 文件", onOpenAdmin)
            }
        }
        } // Column
    } // PullRefresh

    // ===== 编辑资料对话框 =====
    if (showEditProfile) {
        ProfileEditPage(
            current = vm.profile,
            fallbackName = displayName,
            fallbackAvatar = displayAvatar,
            isAdmin = userType == "1",
            vm = vm,
            onDismiss = { showEditProfile = false },
            onSaved = { user ->
                // 同步更新登录态（TokenStore 统一落盘，不再手工拼 DataStore 对象）
                TokenStore.updateProfile(user.nickname, user.avatar, userType, user.email)
            }
        )
    }
}

@Composable
private fun MoreRow(icon: ImageVector, title: String, desc: String, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable { onClick() }.padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(title, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.padding(start = 12.dp).weight(1f))
        Text(desc, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.outline)
        Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, null, tint = MaterialTheme.colorScheme.outline, modifier = Modifier.padding(start = 4.dp))
    }
}

@Composable
private fun StatItem(value: String, label: String) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
        Text(label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/** 编辑个人资料（对齐网页 UserInfoForm）：头像/昵称 + 邮箱（改邮箱需验证码）+ 密码（md5 传输）
 *  → POST /user/current/update；管理员改邮箱免验证码。
 *
 * 整页表单，不再塞进 254dp 宽的弹窗：那里 84dp 的 label 列会把「新密码（可选）」折成两行、
 * 值被截断（如 https://hanphone.t）。 */
@Composable
private fun ProfileEditPage(
    current: User?,
    fallbackName: String,
    fallbackAvatar: String?,
    isAdmin: Boolean,
    vm: ProfileViewModel,
    onDismiss: () -> Unit,
    onSaved: (User) -> Unit
) {
    val scope = rememberCoroutineScope()
    var nickname by remember { mutableStateOf(current?.nickname ?: fallbackName) }
    var avatarUrl by remember { mutableStateOf(current?.avatar ?: fallbackAvatar ?: "") }
    // 输入框保留用户正在敲的原文；只有完整合法的 http(s) 地址才写进 avatarUrl（预览/保存用），
    // 避免半截地址把头像预览打空、或被当成头像提交。
    var avatarInput by remember { mutableStateOf(avatarUrl) }
    // 已有头像可能是站内相对路径，别一打开就报「地址无效」；只有用户改过才校验
    var avatarTouched by remember { mutableStateOf(false) }
    val currentEmail = current?.email?.trim().orEmpty()
    var email by remember { mutableStateOf(currentEmail) }
    var captcha by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var confirmPassword by remember { mutableStateOf("") }
    var countdown by remember { mutableIntStateOf(0) }
    var sendingCaptcha by remember { mutableStateOf(false) }
    var uploading by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }

    // 验证码倒计时
    LaunchedEffect(countdown) {
        if (countdown > 0) { delay(1000); countdown-- }
    }

    val emailChanged = email.isNotBlank() && email.trim() != currentEmail
    val needCaptcha = emailChanged && !isAdmin

    val toast = rememberToast()

    fun requestCaptcha() {
        if (!isValidEmail(email)) {
            toast("请先填写正确的新邮箱")
            return
        }
        if (countdown > 0 || sendingCaptcha) return
        scope.launch {
            sendingCaptcha = true
            val ok = vm.sendGeneralCaptcha(email.trim())
            sendingCaptcha = false
            if (ok) countdown = 60 else toast("验证码发送失败，请稍后再试")
        }
    }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null) {
            uploading = true
            scope.launch {
                val url = vm.uploadAvatar(uri)
                uploading = false
                if (url != null) {
                    avatarUrl = url
                    avatarInput = url
                    avatarTouched = false
                } else {
                    toast("头像上传失败")
                }
            }
        }
    }

    fun submit() {
        val pwd = password
        if (pwd.isNotBlank()) {
            passwordError(pwd)?.let { toast(it); return }
            if (pwd != confirmPassword) { toast("两次输入的密码不一致"); return }
        }
        emailError(email)?.let { toast(it); return }
        if (needCaptcha && captcha.isBlank()) {
            toast("修改邮箱需要填写验证码"); return
        }
        val uid = TokenStore.userId.value
        if (uid == null) {
            toast("登录态已失效，请重新登录")
            onDismiss()
            return
        }
        saving = true
        val user = mutableMapOf("nickname" to nickname.trim(), "avatar" to avatarUrl)
        if (emailChanged) user["email"] = email.trim()
        vm.saveAccount(uid, user, if (needCaptcha) captcha.trim() else null, password = pwd) { saved ->
            saving = false
            if (saved != null) {
                onSaved(saved)
                onDismiss()
            } else toast("保存失败，请稍后再试")
        }
    }

    Dialog(
        onDismissRequest = { if (!saving && !uploading && !sendingCaptcha) onDismiss() },
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                AppBackBar(
                    title = "编辑资料",
                    onBack = { if (!saving) onDismiss() },
                    actions = {
                        TextButton(
                            enabled = !saving && !uploading && !sendingCaptcha && nickname.isNotBlank(),
                            onClick = { submit() }
                        ) { Text(if (saving) "保存中…" else "保存") }
                    }
                )
                HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                Column(
                    Modifier
                        .weight(1f)
                        .imeLiftAboveKeyboard()
                        .verticalScroll(rememberScrollState())
                        .navigationBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Box(
                            Modifier.clickable(enabled = !uploading) { picker.launch("image/*") },
                            contentAlignment = Alignment.Center
                        ) {
                            Avatar(
                                url = avatarUrl.ifBlank { null },
                                name = nickname.ifBlank { "友" },
                                size = 72.dp,
                                feature = ImageCaches.Feature.PROFILE
                            )
                            if (uploading) CircularProgressIndicator(Modifier.size(72.dp))
                        }
                        Text(
                            "点击头像从相册更换，或填写下方头像地址",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.outline,
                            modifier = Modifier.padding(top = 8.dp)
                        )
                    }

                    val avatarInvalid = avatarTouched && avatarInput.isNotBlank() && !UrlRules.isHttpUrl(avatarInput)
                    FormCard {
                        FormField(
                            value = avatarInput,
                            onValueChange = {
                                avatarTouched = true
                                avatarInput = it
                                avatarUrl = when {
                                    it.isBlank() -> ""
                                    UrlRules.isHttpUrl(it) -> UrlRules.normalize(it)
                                    else -> avatarUrl
                                }
                            },
                            label = "头像",
                            placeholder = "https://example.com/avatar.jpg",
                            error = if (avatarInvalid) "需为 http:// 或 https:// 开头的完整地址" else null,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri)
                        )
                        FormDivider()
                        FormField(
                            value = nickname,
                            onValueChange = { nickname = it },
                            label = "昵称",
                            placeholder = "请输入昵称"
                        )
                        FormDivider()
                        FormField(
                            value = email,
                            onValueChange = { email = it; captcha = "" },
                            label = "邮箱",
                            placeholder = "登录邮箱",
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
                            trailing = {
                                TextButton(
                                    onClick = { requestCaptcha() },
                                    enabled = emailChanged && !isAdmin && !sendingCaptcha
                                ) {
                                    Text(
                                        if (countdown > 0) "重发(${countdown}s)"
                                        else if (emailChanged) "获取验证码"
                                        else "未修改",
                                        style = MaterialTheme.typography.labelMedium
                                    )
                                }
                            }
                        )
                        if (needCaptcha) {
                            FormDivider()
                            FormField(
                                value = captcha,
                                onValueChange = { captcha = it },
                                label = "验证码",
                                placeholder = "已发送到新邮箱"
                            )
                        }
                        FormDivider()
                        FormField(
                            value = password,
                            onValueChange = { password = it },
                            label = "新密码",
                            placeholder = "留空不改",
                            mask = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password)
                        )
                        FormDivider()
                        FormField(
                            value = confirmPassword,
                            onValueChange = { confirmPassword = it },
                            label = "确认密码",
                            placeholder = "再输一次",
                            mask = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password)
                        )
                    }

                    Text(
                        when {
                            needCaptcha -> "修改邮箱需向新邮箱发送验证码；密码留空则不改（至少 6 位且含字母和数字）。"
                            isAdmin -> "管理员修改邮箱免验证码；密码留空则不改（至少 6 位且含字母和数字）。"
                            else -> "密码留空则不改；至少 6 位且含字母和数字。"
                        },
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.outline,
                        modifier = Modifier.padding(horizontal = 4.dp)
                    )
                }
            }
        }
    }
}
