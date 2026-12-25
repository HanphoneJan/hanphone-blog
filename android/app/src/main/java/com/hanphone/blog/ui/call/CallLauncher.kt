package com.hanphone.blog.ui.call

import android.Manifest
import android.content.pm.PackageManager
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import androidx.core.content.ContextCompat
import com.hanphone.blog.data.call.CallManager
import com.hanphone.blog.data.call.CallMedia
import com.hanphone.blog.data.call.CallPeer
import com.hanphone.blog.data.call.CallStatus

/**
 * 通话动作入口：先申请麦克风/摄像头运行时权限，通过后调用 [CallManager]。
 * 在会话头部与全局来电层共用。
 */
class CallLauncher internal constructor(
    private val request: (CallMedia, () -> Unit) -> Unit
) {
    fun start(peer: CallPeer, media: CallMedia) {
        request(media) { CallManager.startCall(peer, media) }
    }

    fun accept() {
        val state = CallManager.state.value
        if (state.status != CallStatus.INCOMING) return
        request(state.media) { CallManager.acceptCall() }
    }
}

@Composable
fun rememberCallLauncher(): CallLauncher {
    val context = LocalContext.current
    val pendingAction = remember { mutableStateOf<(() -> Unit)?>(null) }
    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { result ->
        val action = pendingAction.value
        pendingAction.value = null
        if (action != null) {
            if (result.values.all { it }) {
                action()
            } else {
                Toast.makeText(context, "需要麦克风/摄像头权限才能通话", Toast.LENGTH_SHORT).show()
            }
        }
    }
    return remember(permissionLauncher) {
        CallLauncher { media, action ->
            val needed = buildList {
                add(Manifest.permission.RECORD_AUDIO)
                if (media == CallMedia.VIDEO) add(Manifest.permission.CAMERA)
            }.filter {
                ContextCompat.checkSelfPermission(context, it) != PackageManager.PERMISSION_GRANTED
            }
            if (needed.isEmpty()) {
                action()
            } else {
                pendingAction.value = action
                permissionLauncher.launch(needed.toTypedArray())
            }
        }
    }
}
