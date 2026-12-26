package com.hanphone.blog.ui.login

import android.util.Log
import android.widget.Toast
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.hanphone.blog.core.applyLogin
import com.hanphone.blog.data.auth.OAuthLogin
import com.hanphone.blog.data.repo.BlogRepository
import com.hanphone.blog.ui.components.AppBackBar
import com.hanphone.blog.ui.components.FormCard
import com.hanphone.blog.ui.components.FormDivider
import com.hanphone.blog.ui.components.FormField
import com.hanphone.blog.ui.components.imeLiftAboveKeyboard
import com.hanphone.blog.ui.components.rememberToast
import kotlinx.coroutines.launch
import com.hanphone.blog.ui.theme.AppButtonShape

/**
 * 登录页：用户名 + 密码 → POST /login → 保存 token（内存 + DataStore）。
 *
 * 版式（2026-12）：**没有品牌区**，整块表单垂直居中、组间固定 24dp；
 * 账号密码是行式表单卡（腾讯会议「加入会议」同款），不再用描边输入框。
 * 键盘弹出时「居中容器 + 可滚动」两者兼得：内容比视口短就居中，长了就滚动，
 * 不会被压扁成一条。
 */
@Composable
fun LoginScreen(
    onBack: () -> Unit,
    onSuccess: () -> Unit,
    onRegister: () -> Unit,
    onForgotPassword: () -> Unit
) {
    val context = LocalContext.current
    val repo = remember { BlogRepository() }
    val scope = rememberCoroutineScope()

    var username by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(false) }

    val toast = rememberToast()

    fun doLogin() {
        if (username.isBlank() || password.isBlank()) {
            toast("请输入用户名和密码")
            return
        }
        scope.launch {
            loading = true
            try {
                val res = repo.login(username.trim(), password)
                val d = res.data
                Log.i("BlogLogin", "flag=${res.flag} code=${res.code} msg=${res.message} data=${d != null}")
                if (res.flag && d != null && d.token != null && d.user != null) {
                    context.applyLogin(d)
                    // 成功无需 toast：页面随即返回「我的」，已切换为登录态即是最好的反馈
                    onSuccess()
                } else {
                    Log.e("BlogLogin", "登录被拒: ${res.message}")
                    toast(res.message.ifBlank { "登录失败" })
                }
            } catch (e: Exception) {
                Log.e("BlogLogin", "登录异常", e)
                toast(e.message ?: "网络错误")
            }
            loading = false
        }
    }

    /** 第三方登录：跳系统浏览器，回跳后由 MainActivity 收尾（这里不等待结果） */
    fun startOAuth(provider: String) {
        try {
            OAuthLogin.start(context, provider)
        } catch (e: Exception) {
            toast("未找到可用浏览器，无法完成授权")
        }
    }

    Column(Modifier.fillMaxSize()) {
        AppBackBar(title = "", onBack = onBack)
        Column(
            Modifier
                .fillMaxSize()
                .imeLiftAboveKeyboard()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 32.dp, vertical = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center
        ) {
            FormCard {
                FormField(
                    value = username,
                    onValueChange = { username = it },
                    label = "用户名",
                    placeholder = "请输入用户名",
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next)
                )
                FormDivider()
                FormField(
                    value = password,
                    onValueChange = { password = it },
                    label = "密码",
                    placeholder = "请输入密码",
                    mask = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { if (!loading) doLogin() })
                )
            }

            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                TextButton(
                    onClick = onForgotPassword,
                    enabled = !loading,
                    contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 8.dp, vertical = 4.dp)
                ) {
                    Text("忘记密码？", style = MaterialTheme.typography.bodySmall)
                }
            }

            // 主按钮：40dp 高 + 全宽，与行式表单的 44dp 胶囊节奏接近
            Button(
                onClick = { doLogin() },
                enabled = !loading,
                modifier = Modifier.fillMaxWidth().height(40.dp),
                shape = androidx.compose.foundation.shape.RoundedCornerShape(8.dp)
            ) {
                if (loading) {
                    CircularProgressIndicator(
                        Modifier.size(16.dp),
                        strokeWidth = 2.dp,
                        color = MaterialTheme.colorScheme.onPrimary
                    )
                    Spacer(Modifier.size(8.dp))
                }
                Text(if (loading) "登录中…" else "登录")
            }

            Spacer(Modifier.height(24.dp))

            // 分隔线替代说明文字：第三方登录走系统浏览器，用户点下去自然就懂
            Row(
                Modifier.fillMaxWidth().padding(bottom = 12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                HorizontalDivider(Modifier.weight(1f), color = MaterialTheme.colorScheme.outline.copy(alpha = 0.12f))
                Text(
                    "或",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(horizontal = 10.dp)
                )
                HorizontalDivider(Modifier.weight(1f), color = MaterialTheme.colorScheme.outline.copy(alpha = 0.12f))
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(
                    shape = AppButtonShape,
                    onClick = { startOAuth(OAuthLogin.GITHUB) },
                    enabled = !loading,
                    modifier = Modifier.weight(1f)
                ) {
                    Text("GitHub 登录")
                }
                OutlinedButton(
                    shape = AppButtonShape,
                    onClick = { startOAuth(OAuthLogin.GOOGLE) },
                    enabled = !loading,
                    modifier = Modifier.weight(1f)
                ) {
                    Text("Google 登录")
                }
            }

            Spacer(Modifier.height(24.dp))

            TextButton(onClick = onRegister) {
                Text("没有账号？立即注册")
            }
        }
    }
}
