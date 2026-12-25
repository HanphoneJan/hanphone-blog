package com.hanphone.blog.ui.call

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Call
import androidx.compose.material.icons.filled.CallEnd
import androidx.compose.material.icons.outlined.Cameraswitch
import androidx.compose.material.icons.outlined.Mic
import androidx.compose.material.icons.outlined.MicOff
import androidx.compose.material.icons.outlined.Videocam
import androidx.compose.material.icons.outlined.VideocamOff
import androidx.compose.material.icons.outlined.VolumeOff
import androidx.compose.material.icons.outlined.VolumeUp
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import com.hanphone.blog.data.call.CallManager
import com.hanphone.blog.data.call.CallMedia
import com.hanphone.blog.data.call.CallPeer
import com.hanphone.blog.data.call.CallStatus
import com.hanphone.blog.ui.components.Avatar
import com.hanphone.blog.ui.components.ToastMessage
import kotlinx.coroutines.delay
import org.webrtc.RendererCommon
import org.webrtc.SurfaceViewRenderer

/** 全局通话覆盖层：挂在 App 根 Box 下，任何页面都能显示来电与通话界面。 */
@Composable
fun CallOverlay() {
    val state by CallManager.state.collectAsState()
    val notice by CallManager.notice.collectAsState()
    val launcher = rememberCallLauncher()

    ToastMessage(notice) { CallManager.consumeNotice() }

    if (state.status == CallStatus.IDLE || state.peer == null) return
    val peer = state.peer ?: return

    Box(
        Modifier
            .fillMaxSize()
            .background(Color(0xF20B0B0C))
            .pointerInput(Unit) { detectTapGestures { } }
            .statusBarsPadding()
            .navigationBarsPadding()
    ) {
        when (state.status) {
            CallStatus.INCOMING -> IncomingView(peer, state.media, onReject = { CallManager.rejectCall() }, onAccept = { launcher.accept() })
            CallStatus.OUTGOING, CallStatus.CONNECTING -> OutgoingView(
                peer = peer,
                media = state.media,
                connecting = state.status == CallStatus.CONNECTING,
                onCancel = { if (state.status == CallStatus.OUTGOING) CallManager.cancelCall() else CallManager.hangup() }
            )
            CallStatus.ACTIVE -> ActiveView(state, peer)
            CallStatus.IDLE -> Unit
        }
    }
}

@Composable
private fun IncomingView(
    peer: CallPeer,
    media: CallMedia,
    onReject: () -> Unit,
    onAccept: () -> Unit
) {
    Box(Modifier.fillMaxSize().padding(horizontal = 20.dp), contentAlignment = Alignment.Center) {
        Surface(
            shape = RoundedCornerShape(28.dp),
            color = Color(0xFF171718),
            contentColor = Color.White,
            tonalElevation = 0.dp
        ) {
            Column(
                Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 28.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Text(
                    "来电 · ${if (media == CallMedia.VIDEO) "视频通话" else "语音通话"}",
                    color = Color.White.copy(alpha = 0.55f),
                    fontSize = 12.sp,
                    letterSpacing = 1.sp
                )
                Spacer(Modifier.size(16.dp))
                Avatar(url = peer.avatar, name = peer.nickname, size = 84.dp)
                Spacer(Modifier.size(14.dp))
                Text(peer.nickname, fontSize = 20.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                Spacer(Modifier.size(4.dp))
                Text("邀请你进行${if (media == CallMedia.VIDEO) "视频通话" else "语音通话"}", color = Color.White.copy(alpha = 0.55f), fontSize = 13.sp)
                Spacer(Modifier.size(28.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(48.dp)) {
                    CircleButton(
                        icon = Icons.Filled.CallEnd,
                        contentDescription = "拒接",
                        background = Color(0xFFEF4444),
                        onClick = onReject
                    )
                    CircleButton(
                        icon = Icons.Filled.Call,
                        contentDescription = "接听",
                        background = Color(0xFF22C55E),
                        onClick = onAccept
                    )
                }
            }
        }
    }
}

@Composable
private fun OutgoingView(
    peer: CallPeer,
    media: CallMedia,
    connecting: Boolean,
    onCancel: () -> Unit
) {
    Box(Modifier.fillMaxSize().padding(horizontal = 20.dp), contentAlignment = Alignment.Center) {
        Surface(
            shape = RoundedCornerShape(28.dp),
            color = Color(0xFF171718),
            contentColor = Color.White,
            tonalElevation = 0.dp
        ) {
            Column(
                Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 28.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Text(
                    if (connecting) "正在连接..." else "正在呼叫 · ${if (media == CallMedia.VIDEO) "视频通话" else "语音通话"}",
                    color = Color.White.copy(alpha = 0.55f),
                    fontSize = 12.sp,
                    letterSpacing = 1.sp
                )
                Spacer(Modifier.size(16.dp))
                Avatar(url = peer.avatar, name = peer.nickname, size = 84.dp)
                Spacer(Modifier.size(14.dp))
                Text(peer.nickname, fontSize = 20.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                Spacer(Modifier.size(4.dp))
                Text(
                    if (connecting) "正在建立加密连接" else "等待对方接听",
                    color = Color.White.copy(alpha = 0.55f),
                    fontSize = 13.sp
                )
                Spacer(Modifier.size(28.dp))
                CircleButton(
                    icon = Icons.Filled.CallEnd,
                    contentDescription = "取消",
                    background = Color(0xFFEF4444),
                    onClick = onCancel
                )
            }
        }
    }
}

@Composable
private fun ActiveView(state: com.hanphone.blog.data.call.CallUiState, peer: CallPeer) {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(state.status, state.startedAt) {
        if (state.status == CallStatus.ACTIVE) {
            while (true) {
                now = System.currentTimeMillis()
                delay(1000)
            }
        }
    }
    val duration = formatDuration(state.startedAt, now)
    val isVideo = state.media == CallMedia.VIDEO

    Box(Modifier.fillMaxSize().background(Color(0xFF0B0B0C))) {
        if (isVideo) {
            VideoRenderer(local = false, modifier = Modifier.fillMaxSize())
            if (!state.remoteVideoReady) {
                Column(Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally) {
                    Avatar(url = peer.avatar, name = peer.nickname, size = 84.dp)
                    Spacer(Modifier.size(12.dp))
                    Text("等待对方画面...", color = Color.White.copy(alpha = 0.6f), fontSize = 13.sp)
                }
            }
            if (state.localVideoReady) {
                Box(
                    Modifier
                        .align(Alignment.TopEnd)
                        .statusBarsPadding()
                        .padding(top = 52.dp, end = 14.dp)
                        .size(width = 104.dp, height = 148.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .background(Color.Black)
                ) {
                    VideoRenderer(local = true, modifier = Modifier.fillMaxSize())
                    if (state.cameraOff) {
                        Box(Modifier.fillMaxSize().background(Color(0xB3000000)), contentAlignment = Alignment.Center) {
                            Icon(Icons.Outlined.VideocamOff, "摄像头已关闭", tint = Color.White.copy(alpha = 0.7f))
                        }
                    }
                }
            }
        } else {
            Column(
                Modifier.fillMaxSize(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center
            ) {
                Avatar(url = peer.avatar, name = peer.nickname, size = 92.dp)
                Spacer(Modifier.size(14.dp))
                Text(peer.nickname, color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
                Spacer(Modifier.size(6.dp))
                Text(duration, color = Color.White.copy(alpha = 0.55f), fontSize = 14.sp)
            }
        }

        Row(
            Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
                .padding(top = 14.dp),
            horizontalArrangement = Arrangement.Center,
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(peer.nickname, color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Medium)
            Spacer(Modifier.width(8.dp))
            Text(duration, color = Color.White.copy(alpha = 0.6f), fontSize = 12.sp)
        }

        Row(
            Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .padding(bottom = 28.dp),
            horizontalArrangement = Arrangement.spacedBy(18.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically
        ) {
            CircleButton(
                icon = if (state.muted) Icons.Outlined.MicOff else Icons.Outlined.Mic,
                contentDescription = if (state.muted) "取消静音" else "静音",
                background = if (state.muted) Color.White.copy(alpha = 0.14f) else Color.White,
                tint = if (state.muted) Color.White else Color.Black,
                onClick = { CallManager.toggleMute() }
            )
            CircleButton(
                icon = if (state.speakerOn) Icons.Outlined.VolumeUp else Icons.Outlined.VolumeOff,
                contentDescription = if (state.speakerOn) "关闭扬声器" else "打开扬声器",
                background = if (state.speakerOn) Color.White else Color.White.copy(alpha = 0.14f),
                tint = if (state.speakerOn) Color.Black else Color.White,
                onClick = { CallManager.toggleSpeaker() }
            )
            if (isVideo) {
                CircleButton(
                    icon = if (state.cameraOff) Icons.Outlined.VideocamOff else Icons.Outlined.Videocam,
                    contentDescription = if (state.cameraOff) "打开摄像头" else "关闭摄像头",
                    background = if (state.cameraOff) Color.White.copy(alpha = 0.14f) else Color.White,
                    tint = if (state.cameraOff) Color.White else Color.Black,
                    onClick = { CallManager.toggleCamera() }
                )
                CircleButton(
                    icon = Icons.Outlined.Cameraswitch,
                    contentDescription = "切换摄像头",
                    background = Color.White.copy(alpha = 0.14f),
                    tint = Color.White,
                    onClick = { CallManager.switchCamera() }
                )
            }
            CircleButton(
                icon = Icons.Filled.CallEnd,
                contentDescription = "挂断",
                background = Color(0xFFEF4444),
                size = 60.dp,
                iconSize = 28.dp,
                onClick = { CallManager.hangup() }
            )
        }
    }
}

@Composable
private fun CircleButton(
    icon: ImageVector,
    contentDescription: String,
    background: Color,
    tint: Color = Color.White,
    size: Dp = 56.dp,
    iconSize: Dp = 26.dp,
    onClick: () -> Unit
) {
    Box(
        modifier = Modifier
            .size(size)
            .clip(CircleShape)
            .background(background)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Icon(icon, contentDescription = contentDescription, tint = tint, modifier = Modifier.size(iconSize))
    }
}

@Composable
private fun VideoRenderer(local: Boolean, modifier: Modifier) {
    val context = LocalContext.current
    AndroidView(
        modifier = modifier,
        factory = { ctx ->
            SurfaceViewRenderer(ctx).apply {
                val egl = CallManager.eglContext
                if (egl != null) {
                    init(egl, null)
                    setScalingType(RendererCommon.ScalingType.SCALE_ASPECT_FILL)
                    if (local) {
                        setMirror(true)
                        setZOrderMediaOverlay(true)
                        CallManager.bindLocalRenderer(this)
                    } else {
                        CallManager.bindRemoteRenderer(this)
                    }
                }
            }
        },
        onRelease = { renderer ->
            if (local) CallManager.unbindLocalRenderer(renderer) else CallManager.unbindRemoteRenderer(renderer)
            runCatching { renderer.release() }
        }
    )
}

private fun formatDuration(startedAt: Long?, now: Long): String {
    if (startedAt == null || startedAt <= 0L) return "00:00"
    val total = ((now - startedAt) / 1000).coerceAtLeast(0)
    val mm = (total / 60).toString().padStart(2, '0')
    val ss = (total % 60).toString().padStart(2, '0')
    return "$mm:$ss"
}
