package com.hanphone.blog.ui.login

import android.widget.Toast
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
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
import com.hanphone.blog.data.repo.BlogRepository
import com.hanphone.blog.ui.components.AppBackBar
import com.hanphone.blog.ui.components.FormCard
import com.hanphone.blog.ui.components.FormDivider
import com.hanphone.blog.ui.components.FormField
import com.hanphone.blog.ui.components.imeLiftAboveKeyboard
import com.hanphone.blog.ui.components.rememberToast
import com.hanphone.blog.util.passwordError
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * 注册页：用户名/昵称/邮箱 + 邮箱验证码 + 密码。
 * 注册成功后后端直接返回 token，自动登录并返回。
 *
 * 版式与登录页同一套：无品牌区、行式表单卡；验证码按钮留在邮箱行右侧（不挪位置）。
 */
@Composable
fun RegisterScreen(onBack: () -> Unit, onSuccess: () -> Unit) {
    val context = LocalContext.current
    val repo = remember { BlogRepository() }
    val scope = rememberCoroutineScope()

    var username by remember { mutableStateOf("") }
    var nickname by remember { mutableStateOf("") }
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var captcha by remember { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }
    var countdown by remember { mutableIntStateOf(0) }

    LaunchedEffect(countdown) {
        if (countdown > 0) { delay(1000); countdown-- }
    }

    val toast = rememberToast()

    fun sendCaptcha() {
        if (email.isBlank()) { toast("请先填写邮箱"); return }
        if (countdown > 0) return
        scope.launch {
            try {
                val res = repo.sendRegisterCaptcha(email.trim())
                if (!res.flag) toast(res.message.ifBlank { "发送失败" })
                // 成功无需 toast：按钮随即进入 60s 倒计时即反馈
                countdown = 60
            } catch (e: Exception) {
                toast(e.message ?: "发送失败")
            }
        }
    }

    fun doRegister() {
        if (username.isBlank() || email.isBlank() || password.isBlank() || captcha.isBlank()) {
            toast("请填写完整信息"); return
        }
        passwordError(password)?.let { toast(it); return }
        scope.launch {
            sending = true
            try {
                val res = repo.register(username.trim(), nickname.trim().ifEmpty { username.trim() }, email.trim(), password, "", captcha.trim())
                val d = res.data
                if (res.flag && d != null && d.token != null && d.user != null) {
                    context.applyLogin(d)
                    // 成功无需 toast：自动登录并返回「我的」即是反馈
                    onSuccess()
                } else {
                    toast(res.message.ifBlank { "注册失败" })
                }
            } catch (e: Exception) {
                toast(e.message ?: "网络错误")
            }
            sending = false
        }
    }

    Column(Modifier.fillMaxSize()) {
        AppBackBar(title = "", onBack = onBack)
        Column(
            Modifier
                .fillMaxSize()
                .imeLiftAboveKeyboard()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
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
                    value = nickname,
                    onValueChange = { nickname = it },
                    label = "昵称",
                    placeholder = "选填",
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next)
                )
                FormDivider()
                FormField(
                    value = email,
                    onValueChange = { email = it },
                    label = "邮箱",
                    placeholder = "请输入邮箱",
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next),
                    trailing = {
                        OutlinedButton(
                            onClick = { sendCaptcha() },
                            enabled = countdown == 0,
                            shape = RoundedCornerShape(8.dp),
                            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 10.dp),
                            modifier = Modifier.height(32.dp)
                        ) {
                            Text(
                                if (countdown > 0) "${countdown}s" else "获取验证码",
                                style = MaterialTheme.typography.labelMedium
                            )
                        }
                    }
                )
                FormDivider()
                FormField(
                    value = password,
                    onValueChange = { password = it },
                    label = "密码",
                    placeholder = "字母 + 数字",
                    mask = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Next)
                )
                FormDivider()
                FormField(
                    value = captcha,
                    onValueChange = { captcha = it },
                    label = "验证码",
                    placeholder = "邮箱验证码",
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { if (!sending) doRegister() })
                )
            }

            Button(
                onClick = { doRegister() },
                enabled = !sending,
                modifier = Modifier.fillMaxWidth().height(40.dp),
                shape = RoundedCornerShape(10.dp)
            ) {
                Text(if (sending) "注册中…" else "注册并登录")
            }
            TextButton(onClick = onBack, modifier = Modifier.align(Alignment.CenterHorizontally)) {
                Text("已有账号？去登录")
            }
        }
    }
}
