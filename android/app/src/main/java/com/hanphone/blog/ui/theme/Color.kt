package com.hanphone.blog.ui.theme

import androidx.compose.ui.graphics.Color

/**
 * Material 3 双主题色板。
 *
 * 白日是**白画布 + 发丝边分卡**（2026-12 改口径，与 Flutter / web 同值）：
 * 页面纯白，卡片也是白，两者靠 1px #EBEBEB 发丝线分界，不用投影。
 * 上一版是「灰画布 #F6F6F6 + 无描边白卡」，实测首页纯白只占 43.7%、随笔 8.3%、
 * 文库 1.7%，整屏读起来「偏灰」；腾讯会议的内容页（消息 93.4%、历史会议 94.6%）
 * 都是整页白 + 发丝线，灰画布只留给账号/设置这类分组页——这里直接改成整页白。
 *
 * 白日：--canvas #FFFFFF、--surface #FFFFFF、--line #EBEBEB（卡片 1dp 描边）、
 *       --text #000000、--text-muted #7B818F、--text-tertiary #B0B6C3、
 *       --primary #0066FF
 * 黑夜（.dark）：--bg #020617、--card #0F172A(80%)、--border #253A60(40%)、
 *       --text #F1F5F9、--text-muted #94A3B8、--primary #3B82F6
 */

// ---- 白日（画布 / 卡片分层）----
val LightPrimary = Color(0xFF0066FF)             // 品牌蓝（原 blue-600 #2563EB 偏暗一档）
val LightOnPrimary = Color(0xFFFFFFFF)
val LightPrimaryContainer = Color(0xFFEDF2FF)    // 淡蓝底：徽标、选中项
val LightOnPrimaryContainer = Color(0xFF0052CC)

val LightSecondary = Color(0xFF7B818F)           // 二级文字（冷灰，不是中性灰）
val LightOnSecondary = Color(0xFFFFFFFF)
val LightSecondaryContainer = Color(0xFFF2F2F2)
val LightOnSecondaryContainer = Color(0xFF000000)

val LightTertiary = Color(0xFF4E5461)            // 深冷灰：压在灰底上的文字
val LightOnTertiary = Color(0xFFFFFFFF)
val LightTertiaryContainer = Color(0xFFEBEBEB)
val LightOnTertiaryContainer = Color(0xFF000000)

val LightBackground = Color(0xFFFFFFFF)          // 画布（白）
val LightOnBackground = Color(0xFF000000)        // 正文纯黑
val LightSurface = Color(0xFFFFFFFF)             // 卡片（白，靠 1dp #EBEBEB 分界）
val LightOnSurface = Color(0xFF000000)
val LightSurfaceVariant = Color(0xFFF2F2F2)      // 输入框 / 代码块 / 灰标签底
val LightOnSurfaceVariant = Color(0xFF7B818F)    // 二级文字
val LightTextTertiary = Color(0xFFB0B6C3)        // 三级文字：表单空值/占位（腾讯会议实测）
val LightOutline = Color(0xFFA8AEB8)             // 输入框边框、箭头
val LightOutlineVariant = Color(0xFFEBEBEB)      // 发丝分隔线 / 卡片描边

val LightSurfaceContainerLowest = Color(0xFFFFFFFF)  // 画布
val LightSurfaceContainerLow = Color(0xFFFFFFFF)    // 卡片
val LightSurfaceContainer = Color(0xFFFAFAFA)       // 比卡片低一档：浮层、分组底
val LightSurfaceContainerHigh = Color(0xFFF2F2F2)
val LightSurfaceContainerHighest = Color(0xFFEBEBEB)

val LightError = Color(0xFFEF4444)               // --danger
val LightOnError = Color(0xFFFFFFFF)
val LightErrorContainer = Color(0xFFFEE2E2)      // red-100
val LightOnErrorContainer = Color(0xFF7F1D1D)    // red-900

// ---- 黑夜（对齐 web .dark）----
val DarkPrimary = Color(0xFF3B82F6)              // --primary (blue-500)
val DarkOnPrimary = Color(0xFFFFFFFF)
val DarkPrimaryContainer = Color(0xFF1E293B)     // --hover (slate-800/30% 视觉近似)
val DarkOnPrimaryContainer = Color(0xFF93C5FD)   // blue-300

val DarkSecondary = Color(0xFF94A3B8)            // --text-muted (slate-400)
val DarkOnSecondary = Color(0xFF0F172A)
val DarkSecondaryContainer = Color(0xFF1E293B)   // slate-800
val DarkOnSecondaryContainer = Color(0xFFE2E8F0) // slate-200

val DarkTertiary = Color(0xFFCBD5E1)             // slate-300
val DarkOnTertiary = Color(0xFF0F172A)
val DarkTertiaryContainer = Color(0xFF334155)    // slate-700
val DarkOnTertiaryContainer = Color(0xFFE2E8F0)

val DarkBackground = Color(0xFF020617)           // --bg (slate-950)
val DarkOnBackground = Color(0xFFF1F5F9)         // --text (slate-100)
val DarkSurface = Color(0xFF0F172A)              // --card (slate-900，不透明化)
val DarkOnSurface = Color(0xFFF1F5F9)
val DarkSurfaceVariant = Color(0xFF1E293B)       // slate-800（≈ --code-bg）
val DarkOnSurfaceVariant = Color(0xFF94A3B8)     // --text-muted
val DarkOutline = Color(0xFF475569)              // slate-600
val DarkOutlineVariant = Color(0xFF253A60)       // --border (slate-900/40% 不透明化)

val DarkSurfaceContainerLowest = Color(0xFF020617)
val DarkSurfaceContainerLow = Color(0xFF0B1324)     // card 在 bg 上的合成色
val DarkSurfaceContainer = Color(0xFF0F172A)        // slate-900
val DarkSurfaceContainerHigh = Color(0xFF1E293B)    // slate-800
val DarkSurfaceContainerHighest = Color(0xFF24324A)

val DarkError = Color(0xFFEF4444)                // --danger
val DarkOnError = Color(0xFFFFFFFF)
val DarkErrorContainer = Color(0xFF7F1D1D)       // red-900
val DarkOnErrorContainer = Color(0xFFFECACA)     // red-200

/** 三级文字（腾讯会议实测 #B0B6C3）：表单空值/占位、禁用态文字。暗色取 #64748B。 */
val DarkTextTertiary = Color(0xFF64748B)

/**
 * 推荐标记统一色（琥珀黄）。
 *
 * 全 App 的推荐星只用这一个颜色。此前三套并存：后台用 `theme.tertiary`（slate-600，
 * 浅色主题下就是「黑星」）、博客/随笔用 #E8A33D、公开页用 #FBBF24，同一个含义三种画法。
 */
val RecommendGold = Color(0xFFFBBF24)
