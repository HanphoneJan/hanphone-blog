package com.hanphone.blog.ui.theme

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.unit.dp

/**
 * 全 App 圆角尺度（与 Flutter `core/theme/app_radius.dart` 同值）：
 * 仅在需要时用大圆角，绝大多数元素收在 4–10dp。
 *
 * - xs 4dp：徽章、标签、日期分隔
 * - sm 6dp：chips、文件图标底、九宫格缩略图
 * - md 8dp：按钮、浮层小控件、toast、小窗、缩略图
 * - lg 10dp：卡片、消息气泡、搜索框/聊天输入框、封面
 * - xl 16dp：仅表单大卡、弹窗、底部弹层
 *
 * 头像、圆形图标按钮继续用 CircleShape。
 */
object AppRadius {
    val xs = RoundedCornerShape(4.dp)
    val sm = RoundedCornerShape(6.dp)
    val md = RoundedCornerShape(8.dp)
    val lg = RoundedCornerShape(10.dp)
    val xl = RoundedCornerShape(16.dp)
}

/** 全局按钮圆角：Material3 默认是药丸，统一下调为 8dp。 */
val AppButtonShape = AppRadius.md
