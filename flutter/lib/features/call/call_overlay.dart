import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../data/model/call.dart';
import '../../ui/components/user_widgets.dart';
import 'call_controller.dart';

/// 全局通话覆盖层：挂在 MaterialApp.builder 根节点，任何页面都能显示来电与通话界面。
class CallOverlay extends ConsumerStatefulWidget {
  const CallOverlay({super.key});

  @override
  ConsumerState<CallOverlay> createState() => _CallOverlayState();
}

class _CallOverlayState extends ConsumerState<CallOverlay> {
  late final CallController _controller;
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  bool _renderersReady = false;
  Timer? _tickTimer;
  Timer? _toastTimer;
  String? _toast;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(callControllerProvider);
    _controller.addListener(_onController);
    _controller.notice.addListener(_onNotice);
    unawaited(_initRenderers());
  }

  Future<void> _initRenderers() async {
    try {
      await _localRenderer.initialize();
      await _remoteRenderer.initialize();
      if (!mounted) return;
      _renderersReady = true;
      _syncRenderers();
      setState(() {});
    } catch (_) {
      // 无摄像头/初始化失败时仍保留音频通话；视频区域显示占位
    }
  }

  void _syncRenderers() {
    if (!_renderersReady) return;
    final state = _controller.state;
    if (_localRenderer.srcObject != state.localStream) {
      _localRenderer.srcObject = state.localStream;
    }
    if (_remoteRenderer.srcObject != state.remoteStream) {
      _remoteRenderer.srcObject = state.remoteStream;
    }
  }

  void _onController() {
    if (!mounted) return;
    _syncRenderers();
    final active = _controller.state.status == CallStatus.active;
    if (active && _tickTimer == null) {
      _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!active) {
      _tickTimer?.cancel();
      _tickTimer = null;
    }
    setState(() {});
  }

  void _onNotice() {
    final text = _controller.notice.value;
    if (text == null || text.isEmpty || !mounted) return;
    _controller.clearNotice();
    setState(() => _toast = text);
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onController);
    _controller.notice.removeListener(_onNotice);
    _tickTimer?.cancel();
    _toastTimer?.cancel();
    unawaited(_localRenderer.dispose());
    unawaited(_remoteRenderer.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 保持 provider 存活/响应；状态监听由 _onController 触发 setState。
    ref.watch(callControllerProvider);
    final state = _controller.state;
    final hasCall = state.status != CallStatus.idle && state.peer != null;
    final baseStyle =
        Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: Colors.white, decoration: TextDecoration.none) ??
        const TextStyle(
          color: Colors.white,
          fontSize: 14,
          decoration: TextDecoration.none,
        );

    return DefaultTextStyle(
      style: baseStyle,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (hasCall)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: _buildCallLayer(context, state),
              ),
            ),
          if (_toast != null)
            Positioned(
              left: 16,
              right: 16,
              top: MediaQuery.paddingOf(context).top + 12,
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xE6222224),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Text(
                      _toast!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        decoration: TextDecoration.none,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCallLayer(BuildContext context, CallUiState state) {
    final peer = state.peer!;
    return ColoredBox(
      color: const Color(0xFF0B0B0C),
      child: SafeArea(
        child: switch (state.status) {
          CallStatus.incoming => _buildIncoming(context, state, peer),
          CallStatus.outgoing ||
          CallStatus.connecting => _buildOutgoing(context, state, peer),
          CallStatus.active => _buildActive(context, state, peer),
          CallStatus.idle => const SizedBox.shrink(),
        },
      ),
    );
  }

  Widget _buildIncoming(
    BuildContext context,
    CallUiState state,
    CallPeer peer,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: _DarkCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Avatar(url: peer.avatar, name: peer.nickname, size: 84),
                const SizedBox(height: 14),
                Text(
                  peer.nickname,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  state.media == CallMedia.video
                      ? context.tr('邀请你进行视频通话')
                      : context.tr('邀请你进行语音通话'),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 28),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    _CircleButton(
                      icon: Icons.call_end,
                      label: context.tr('拒接'),
                      background: const Color(0xFFEF4444),
                      onTap: () => unawaited(_controller.rejectCall()),
                    ),
                    const SizedBox(width: 48),
                    _CircleButton(
                      icon: state.media == CallMedia.video
                          ? Icons.videocam
                          : Icons.call,
                      label: context.tr('接听'),
                      background: const Color(0xFF22C55E),
                      onTap: () => unawaited(_controller.acceptCall()),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOutgoing(
    BuildContext context,
    CallUiState state,
    CallPeer peer,
  ) {
    final connecting = state.status == CallStatus.connecting;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: _DarkCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Avatar(url: peer.avatar, name: peer.nickname, size: 84),
                const SizedBox(height: 14),
                Text(
                  peer.nickname,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  connecting
                      ? context.tr('正在建立加密连接')
                      : state.media == CallMedia.video
                      ? context.tr('正在呼叫视频通话')
                      : context.tr('正在呼叫语音通话'),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 28),
                _CircleButton(
                  icon: Icons.call_end,
                  label: context.tr('取消'),
                  background: const Color(0xFFEF4444),
                  onTap: () => unawaited(
                    connecting
                        ? _controller.hangup()
                        : _controller.cancelCall(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActive(BuildContext context, CallUiState state, CallPeer peer) {
    final isVideo = state.media == CallMedia.video;
    final duration = _formatDuration(state.startedAt);
    final showRemoteVideo = isVideo && _renderersReady;
    final showLocalVideo =
        isVideo && _renderersReady && state.localStream != null;

    final mediaContent = isVideo
        ? Stack(
            fit: StackFit.expand,
            children: <Widget>[
              const ColoredBox(color: Color(0xFF0B0B0C)),
              if (showRemoteVideo)
                RTCVideoView(
                  _remoteRenderer,
                  mirror: false,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              if (state.remoteStream == null)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Avatar(url: peer.avatar, name: peer.nickname, size: 84),
                      const SizedBox(height: 12),
                      Text(
                        context.tr('等待对方画面...'),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.6),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              if (showLocalVideo)
                Positioned(
                  top: 56,
                  right: 14,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      width: 104,
                      height: 148,
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          const ColoredBox(color: Colors.black),
                          RTCVideoView(
                            _localRenderer,
                            mirror: true,
                            objectFit: RTCVideoViewObjectFit
                                .RTCVideoViewObjectFitCover,
                          ),
                          if (state.cameraOff)
                            ColoredBox(
                              color: Colors.black.withValues(alpha: 0.7),
                              child: const Center(
                                child: Icon(
                                  Icons.videocam_off,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          )
        : Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Avatar(url: peer.avatar, name: peer.nickname, size: 92),
                const SizedBox(height: 14),
                Text(
                  peer.nickname,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  duration,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.55),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          );

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        mediaContent,
        if (isVideo)
          Positioned(
            top: 14,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  peer.nickname,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  duration,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 28,
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 18,
            runSpacing: 12,
            children: <Widget>[
              _CircleButton(
                icon: state.muted ? Icons.mic_off : Icons.mic,
                label: state.muted ? context.tr('取消静音') : context.tr('静音'),
                background: state.muted
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.white,
                foreground: state.muted ? Colors.white : Colors.black,
                onTap: _controller.toggleMute,
              ),
              _CircleButton(
                icon: state.speakerOn ? Icons.volume_up : Icons.volume_off,
                label: state.speakerOn
                    ? context.tr('关闭扬声器')
                    : context.tr('打开扬声器'),
                background: state.speakerOn
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.14),
                foreground: state.speakerOn ? Colors.black : Colors.white,
                onTap: () => unawaited(_controller.toggleSpeaker()),
              ),
              if (isVideo) ...<Widget>[
                _CircleButton(
                  icon: state.cameraOff ? Icons.videocam_off : Icons.videocam,
                  label: state.cameraOff
                      ? context.tr('打开摄像头')
                      : context.tr('关闭摄像头'),
                  background: state.cameraOff
                      ? Colors.white.withValues(alpha: 0.14)
                      : Colors.white,
                  foreground: state.cameraOff ? Colors.white : Colors.black,
                  onTap: _controller.toggleCamera,
                ),
                _CircleButton(
                  icon: Icons.cameraswitch,
                  label: context.tr('切换摄像头'),
                  background: Colors.white.withValues(alpha: 0.14),
                  onTap: () => unawaited(_controller.switchCamera()),
                ),
              ],
              _CircleButton(
                icon: Icons.call_end,
                label: context.tr('挂断'),
                size: 60,
                iconSize: 28,
                background: const Color(0xFFEF4444),
                onTap: () => unawaited(_controller.hangup()),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatDuration(int? startedAt) {
    if (startedAt == null || startedAt <= 0) return '00:00';
    final total = ((DateTime.now().millisecondsSinceEpoch - startedAt) / 1000)
        .floor()
        .clamp(0, 359999);
    final mm = (total ~/ 60).toString().padLeft(2, '0');
    final ss = (total % 60).toString().padLeft(2, '0');
    return '$mm:$ss';
  }
}

class _DarkCard extends StatelessWidget {
  const _DarkCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      decoration: BoxDecoration(
        color: const Color(0xFF171718),
        borderRadius: BorderRadius.circular(28),
      ),
      child: child,
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.label,
    required this.background,
    required this.onTap,
    this.foreground = Colors.white,
    this.size = 56,
    this.iconSize = 26,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final double size;
  final double iconSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: background, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Icon(icon, size: iconSize, color: foreground),
        ),
      ),
    );
  }
}
