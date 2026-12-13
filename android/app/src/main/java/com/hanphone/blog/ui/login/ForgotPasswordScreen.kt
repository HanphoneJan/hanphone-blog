package com.hanphone.blog.ui.login

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.PaddingValues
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
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import com.hanphone.blog.data.repo.BlogRepository
import com.hanphone.blog.ui.components.AppBackBar
import com.hanphone.blog.ui.components.FormCard
import com.hanphone.blog.ui.components.FormDivider
import com.hanphone.blog.ui.components.FormField
import com.hanphone.blog.ui.components.imeLiftAboveKeyboard
import com.hanphone.blog.ui.components.rememberToast
import com.hanphone.blog.util.emailError
import com.hanphone.blog.util.passwordError
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * 忘记密码：向注册邮箱发通用验证码，验证后设置新密码（POST /user/resetPassword）。
 * 后端重置成功会令该用户全端下线，所以这里不自动登录，回到登录页让用户用新密码登录。
 */
@Composable
fun ForgotPasswordScreen(onBack: () -> Unit, onDone: () -> Unit) {
    val repo = remember { BlogRepository() }
    val scope = rememberCoroutineScope()

    var email by remember { mutableStateOf("") }
    var captcha by remember { mutableStateOf("") }
    var newPassword by remember { mutableStateOf("") }
    var confirmPassword by remember { mutableStateOf("") }
    var submitting by remember { mutableStateOf(false) }
    var countdown by remember { mutableIntStateOf(0) }

    LaunchedEffect(countdown) {
        if (countdown > 0) { delay(1000); countdown-- }
    }

    val toast = rememberToast()

    fun sendCaptcha() {
        emailError(email)?.let { toast(it); return }
        if (countdown > 0) return
        scope.launch {
            try {
                val res = repo.sendGeneralCaptcha(email.trim())
                // 该接口失败时也是 flag=true，必须再看 code（200 = OK）
                if (!res.flag || res.code != 200) {
                    toast(res.message.ifBlank { "发送验证码失败" })
                    return@launch
                }
                // 成功无需 toast：按钮随即进入 60s 倒计时即反馈
                countdown = 60
            } catch (e: Exception) {
                toast(e.message ?: "发送验证码失败")
            }
        }
    }

    fun doReset() {
        emailError(email)?.let { toast(it); return }
        if (captcha.isBlank()) { toast("请输入验证码"); return }
        passwordError(newPassword)?.let { toast(it); return }
        if (newPassword != confirmPassword) { toast("两次输入的密码不一致"); return }
        scope.launch {
            submitting = true
            try {
                val res = repo.resetPassword(email.trim(), captcha.trim(), newPassword)
                // 失败时后端返回 flag=true + code=201，所以两条件都要判
                if (res.flag && res.code == 200) {
                    toast("密码重置成功，请用新密码登录")
                    onDone()
                } else {
                    toast(res.message.ifBlank { "重置密码失败" })
                }
            } catch (e: Exception) {
                toast(e.message ?: "网络错误")
            }
            submitting = false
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
            Text(
                "向注册邮箱发送验证码，验证后设置新密码；重置成功会令该账号全端下线。",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 4.dp)
            )

            FormCard {
                FormField(
                    value = email,
                    onValueChange = { email = it },
                    label = "邮箱",
                    placeholder = "请输入注册邮箱",
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next),
                    trailing = {
                        OutlinedButton(
                            onClick = { sendCaptcha() },
                            enabled = countdown == 0,
                            shape = RoundedCornerShape(8.dp),
                            contentPadding = PaddingValues(horizontal = 10.dp),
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
                    value = captcha,
                    onValueChange = { captcha = it },
                    label = "验证码",
                    placeholder = "邮箱验证码",
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number, imeAction = ImeAction.Next)
                )
                FormDivider()
                FormField(
                    value = newPassword,
                    onValueChange = { newPassword = it },
                    label = "新密码",
                    placeholder = "字母 + 数字",
                    mask = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Next)
                )
                FormDivider()
                FormField(
                    value = confirmPassword,
                    onValueChange = { confirmPassword = it },
                    label = "确认密码",
                    placeholder = "再输一次",
                    mask = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { if (!submitting) doReset() })
                )
            }

            Button(
                onClick = { doReset() },
                enabled = !submitting,
                modifier = Modifier.fillMaxWidth().height(40.dp),
                shape = RoundedCornerShape(10.dp)
            ) {
                Text(if (submitting) "提交中…" else "重置密码")
            }
        }
    }
}
