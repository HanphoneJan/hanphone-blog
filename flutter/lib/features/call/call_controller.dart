import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/i18n/l10n.dart';
import '../../core/utils/json.dart';
import '../../data/api/chat_api.dart';
import '../../data/chat/chat_socket.dart';
import '../../data/model/call.dart';
import '../../data/model/chat.dart';

/// 1:1 通话的界面状态。
class CallUiState {
  const CallUiState({
    this.status = CallStatus.idle,
    this.callId,
    this.peer,
    this.media = CallMedia.audio,
    this.isCaller = false,
    this.startedAt,
    this.muted = false,
    this.cameraOff = false,
    this.speakerOn = false,
    this.localStream,
    this.remoteStream,
  });

  final CallStatus status;
  final String? callId;
  final CallPeer? peer;
  final CallMedia media;
  final bool isCaller;
  final int? startedAt;
  final bool muted;
  final bool cameraOff;
  final bool speakerOn;
  final MediaStream? localStream;
  final MediaStream? remoteStream;
}

final Provider<CallController> callControllerProvider = Provider<CallController>(
  (ref) {
    final controller = CallController(ref, ref.watch(chatSocketProvider));
    ref.onDispose(controller.dispose);
    return controller;
  },
);

/// 1:1 语音/视频通话控制器（全局单例，随 CallOverlay 挂载）。
///
/// 信令复用 [ChatSocketService] 的 Socket.IO 连接（call:* 事件由它转成 callSignals），
/// 媒体经 WebRTC P2P 传输，NAT 失败时走服务端下发的 coturn 临时凭证。
class CallController extends ChangeNotifier {
  CallController(this._ref, this._socket) {
    _signals = _socket.callSignals.stream.listen((signal) {
      unawaited(_handleSignal(signal));
    });
  }

  final Ref _ref;
  final ChatSocketService _socket;
  late final StreamSubscription<ChatSignal> _signals;

  final ValueNotifier<String?> notice = ValueNotifier<String?>(null);

  CallUiState _state = const CallUiState();
  CallUiState get state => _state;

  CallStatus _status = CallStatus.idle;
  String? _callId;
  CallPeer? _peer;
  CallMedia _media = CallMedia.audio;
  bool _isCaller = false;
  int? _startedAt;
  bool _muted = false;
  bool _cameraOff = false;
  bool _speakerOn = false;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  RTCPeerConnection? _pc;
  List<Map<String, Object?>> _iceServers = const <Map<String, Object?>>[];
  bool _remoteDescSet = false;
  final List<RTCIceCandidate> _pendingIce = <RTCIceCandidate>[];
  bool _pendingCancel = false;
  bool _accepting = false;
  Timer? _cancelFallback;
  Timer? _disconnectTimer;
  bool _disposed = false;

  /// 第一版仅 Android/iOS 显示通话入口（Flutter 桌面端后续验证 flutter_webrtc 后再开放）。
  bool get supported {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  void clearNotice() {
    notice.value = null;
  }

  void _notify(String message) {
    notice.value = message;
  }

  void _emit(String event, Map<String, Object?> payload) {
    _socket.emitCall(event, payload);
  }

  void _emitState(CallStatus status) {
    _status = status;
    _state = CallUiState(
      status: status,
      callId: _callId,
      peer: _peer,
      media: _media,
      isCaller: _isCaller,
      startedAt: _startedAt,
      muted: _muted,
      cameraOff: _cameraOff,
      speakerOn: _speakerOn,
      localStream: _localStream,
      remoteStream: _remoteStream,
    );
    if (!_disposed) notifyListeners();
  }

  Future<bool> _ensurePermissions(CallMedia media) async {
    final permissions = <Permission>[
      Permission.microphone,
      if (media == CallMedia.video) Permission.camera,
    ];
    final statuses = await permissions.request();
    final granted = statuses.values.every((s) => s.isGranted || s.isLimited);
    if (!granted) {
      _notify(L10n.tr('需要麦克风/摄像头权限才能通话'));
      return false;
    }
    return true;
  }

  Future<List<Map<String, Object?>>> _fetchIceServers() async {
    try {
      final config = await _ref.read(chatApiProvider).iceConfig();
      final servers = config.iceServers
          .map((server) => server.toRtcConfig())
          .toList(growable: false);
      if (servers.isNotEmpty) return servers;
    } catch (error) {
      debugPrint('[Call] 获取 ICE 配置失败，回退公共 STUN: $error');
    }
    return <Map<String, Object?>>[
      <String, Object?>{'urls': 'stun:stun.chat.bilibili.com:3478'},
      <String, Object?>{'urls': 'stun:stun.miwifi.com:3478'},
      <String, Object?>{'urls': 'stun:stun.l.google.com:19302'},
    ];
  }

  Future<MediaStream> _openMedia(CallMedia media) {
    return navigator.mediaDevices.getUserMedia(<String, dynamic>{
      'audio': true,
      'video': media == CallMedia.video
          ? <String, dynamic>{
              'facingMode': 'user',
              'width': <String, dynamic>{'ideal': 1280},
              'height': <String, dynamic>{'ideal': 720},
            }
          : false,
    });
  }

  String _mediaErrorMessage(Object error) {
    final text = error.toString();
    if (text.contains('NotAllowed') || text.contains('Permission')) {
      return L10n.tr('麦克风或摄像头权限被拒绝');
    }
    if (text.contains('NotFound')) {
      return L10n.tr('未找到可用的麦克风或摄像头');
    }
    if (text.contains('NotReadable') || text.contains('TrackStart')) {
      return L10n.tr('麦克风或摄像头被其他应用占用');
    }
    return L10n.tr('无法打开麦克风/摄像头');
  }

  Future<void> _setupAudio(CallMedia media) async {
    _speakerOn = media == CallMedia.video;
    try {
      await Helper.setSpeakerphoneOn(_speakerOn);
    } catch (error) {
      debugPrint('[Call] 设置扬声器失败: $error');
    }
  }

  Future<RTCPeerConnection> _ensurePc() async {
    final existing = _pc;
    if (existing != null) return existing;
    final pc = await createPeerConnection(<String, dynamic>{
      'iceServers': _iceServers,
      'sdpSemantics': 'unified-plan',
    });
    _pc = pc;
    pc.onIceCandidate = (candidate) {
      final cid = _callId;
      if (cid == null || candidate.candidate == null) return;
      _emit('call:ice', <String, Object?>{
        'callId': cid,
        'candidate': <String, Object?>{
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        },
      });
    };
    pc.onTrack = (event) {
      unawaited(_handleRemoteTrack(event));
    };
    pc.onConnectionState = (pcState) {
      _handlePcState(pcState);
    };
    pc.onIceConnectionState = (iceState) {
      if (iceState == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          iceState == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _markActive();
      } else if (iceState == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        unawaited(_connectionFailed(L10n.tr('通话连接失败')));
      } else if (iceState ==
          RTCIceConnectionState.RTCIceConnectionStateDisconnected) {
        _scheduleDisconnectCheck();
      }
    };
    final local = _localStream;
    if (local != null) {
      for (final track in local.getTracks()) {
        await pc.addTrack(track, local);
      }
    }
    return pc;
  }

  Future<void> _handleRemoteTrack(RTCTrackEvent event) async {
    if (_status == CallStatus.idle) return;
    MediaStream? stream;
    if (event.streams.isNotEmpty) {
      stream = event.streams.first;
    } else {
      stream = _remoteStream ?? await createLocalMediaStream('remote');
      await stream.addTrack(event.track);
    }
    if (_status == CallStatus.idle) return;
    _remoteStream = stream;
    _emitState(_status);
  }

  void _handlePcState(RTCPeerConnectionState state) {
    if (_status == CallStatus.idle) return;
    switch (state) {
      case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
        _markActive();
      case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
        _scheduleDisconnectCheck();
      case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
        unawaited(_connectionFailed(L10n.tr('通话连接失败')));
      case RTCPeerConnectionState.RTCPeerConnectionStateClosed:
      case RTCPeerConnectionState.RTCPeerConnectionStateNew:
      case RTCPeerConnectionState.RTCPeerConnectionStateConnecting:
        break;
    }
  }

  void _markActive() {
    if (_status == CallStatus.idle) return;
    if (_disconnectTimer != null) {
      _disconnectTimer!.cancel();
      _disconnectTimer = null;
    }
    if (_status != CallStatus.active) {
      _startedAt ??= DateTime.now().millisecondsSinceEpoch;
      _emitState(CallStatus.active);
    }
  }

  void _scheduleDisconnectCheck() {
    if (_status != CallStatus.active && _status != CallStatus.connecting) return;
    if (_disconnectTimer != null) return;
    _disconnectTimer = Timer(const Duration(seconds: 8), () {
      _disconnectTimer = null;
      if (_status == CallStatus.active || _status == CallStatus.connecting) {
        unawaited(_connectionFailed(L10n.tr('通话连接已断开')));
      }
    });
  }

  Future<void> _connectionFailed(String message) async {
    if (_status == CallStatus.idle) return;
    final cid = _callId;
    if (cid != null) {
      _emit('call:hangup', <String, Object?>{'callId': cid});
    }
    _notify(message);
    await _cleanup();
  }

  Future<void> _flushPendingIce() async {
    final pc = _pc;
    if (pc == null || _pendingIce.isEmpty) return;
    final list = List<RTCIceCandidate>.of(_pendingIce);
    _pendingIce.clear();
    for (final candidate in list) {
      try {
        await pc.addCandidate(candidate);
      } catch (error) {
        debugPrint('[Call] 添加缓存 ICE 失败: $error');
      }
    }
  }

  Future<void> startCall(CallPeer peer, CallMedia media) async {
    if (!supported) {
      _notify(L10n.tr('当前设备暂不支持通话'));
      return;
    }
    if (_status != CallStatus.idle) {
      _notify(L10n.tr('当前正在通话中'));
      return;
    }
    if (_ref.read(authControllerProvider) == null) {
      _notify(L10n.tr('请先登录'));
      return;
    }
    if (_socket.state.value != ChatConnectionState.connected) {
      _notify(L10n.tr('聊天服务未连接，请稍后再试'));
      return;
    }
    final granted = await _ensurePermissions(media);
    if (!granted) return;
    if (_status != CallStatus.idle) return;
    _resetFields();
    _peer = peer;
    _media = media;
    _isCaller = true;
    _emitState(CallStatus.outgoing);
    try {
      _iceServers = await _fetchIceServers();
      if (_status != CallStatus.outgoing || !_isCaller) return;
      final stream = await _openMedia(media);
      if (_status != CallStatus.outgoing || !_isCaller) {
        for (final track in stream.getTracks()) {
          await track.stop();
        }
        return;
      }
      _localStream = stream;
      _muted = false;
      _cameraOff = false;
      await _setupAudio(media);
      _emitState(CallStatus.outgoing);
      if (_socket.state.value != ChatConnectionState.connected) {
        throw StateError(L10n.tr('聊天服务未连接，请稍后再试'));
      }
      _emit('call:invite', <String, Object?>{
        'toUserId': peer.id,
        'media': media.wire,
      });
    } catch (error) {
      _notify(
        error is StateError
            ? error.message.toString()
            : _mediaErrorMessage(error),
      );
      await _cleanup();
    }
  }

  Future<void> acceptCall() async {
    if (_status != CallStatus.incoming || _callId == null || _accepting) return;
    _accepting = true;
    final cid = _callId!;
    final media = _media;
    final granted = await _ensurePermissions(media);
    if (!granted) {
      _emit('call:reject', <String, Object?>{'callId': cid});
      await _cleanup();
      return;
    }
    if (_status != CallStatus.incoming || _callId != cid) {
      _accepting = false;
      return;
    }
    _emitState(CallStatus.connecting);
    try {
      _iceServers = await _fetchIceServers();
      if (_status != CallStatus.connecting || _callId != cid) return;
      final stream = await _openMedia(media);
      if (_status != CallStatus.connecting || _callId != cid) {
        for (final track in stream.getTracks()) {
          await track.stop();
        }
        return;
      }
      _localStream = stream;
      _muted = false;
      _cameraOff = false;
      await _setupAudio(media);
      await _ensurePc();
      _emitState(CallStatus.connecting);
      _emit('call:accept', <String, Object?>{'callId': cid});
    } catch (error) {
      _emit('call:reject', <String, Object?>{'callId': cid});
      _notify(_mediaErrorMessage(error));
      await _cleanup();
    }
  }

  Future<void> rejectCall() async {
    if (_status != CallStatus.incoming) return;
    final cid = _callId;
    if (cid != null) _emit('call:reject', <String, Object?>{'callId': cid});
    await _cleanup();
  }

  Future<void> cancelCall() async {
    if (_status == CallStatus.incoming) return rejectCall();
    if (_status == CallStatus.connecting || _status == CallStatus.active) {
      return hangup();
    }
    if (_status != CallStatus.outgoing) return;
    final cid = _callId;
    if (cid != null) {
      _emit('call:cancel', <String, Object?>{'callId': cid});
      return _cleanup();
    }
    _pendingCancel = true;
    _cancelFallback?.cancel();
    _cancelFallback = Timer(const Duration(seconds: 3), () {
      _cancelFallback = null;
      unawaited(_cleanup());
    });
  }

  Future<void> hangup() async {
    if (_status == CallStatus.idle) return;
    final cid = _callId;
    if (cid != null) _emit('call:hangup', <String, Object?>{'callId': cid});
    await _cleanup();
  }

  void toggleMute() {
    if (_status == CallStatus.idle) return;
    _muted = !_muted;
    final stream = _localStream;
    if (stream != null) {
      for (final track in stream.getAudioTracks()) {
        track.enabled = !_muted;
      }
    }
    _emitState(_status);
  }

  void toggleCamera() {
    if (_status == CallStatus.idle || _media != CallMedia.video) return;
    _cameraOff = !_cameraOff;
    final stream = _localStream;
    if (stream != null) {
      for (final track in stream.getVideoTracks()) {
        track.enabled = !_cameraOff;
      }
    }
    _emitState(_status);
  }

  Future<void> toggleSpeaker() async {
    if (_status == CallStatus.idle) return;
    _speakerOn = !_speakerOn;
    try {
      await Helper.setSpeakerphoneOn(_speakerOn);
    } catch (error) {
      debugPrint('[Call] 切换扬声器失败: $error');
    }
    _emitState(_status);
  }

  Future<void> switchCamera() async {
    if (_status == CallStatus.idle || _media != CallMedia.video) return;
    final stream = _localStream;
    if (stream == null) return;
    final tracks = stream.getVideoTracks();
    if (tracks.isEmpty) return;
    try {
      await Helper.switchCamera(tracks.first);
    } catch (error) {
      _notify(L10n.tr('切换摄像头失败'));
    }
  }

  // ==================== 信令处理 ====================

  Future<void> _handleSignal(ChatSignal signal) async {
    final data = signal.data;
    switch (signal.event) {
      case 'socket:disconnected':
        if (_status != CallStatus.idle) {
          _notify(L10n.tr('连接已断开，通话结束'));
          await _cleanup();
        }
      case 'call:ringing':
        await _onRinging(data);
      case 'call:incoming':
        await _onIncoming(data);
      case 'call:accepted':
        await _onAccepted(data);
      case 'call:offer':
        await _onOffer(data);
      case 'call:answer':
        await _onAnswer(data);
      case 'call:ice':
        await _onIce(data);
      case 'call:rejected':
        await _onRejected(data);
      case 'call:cancelled':
        await _onCancelled(data);
      case 'call:ended':
        await _onEnded(data);
      case 'call:timeout':
        await _onTimeout(data);
      case 'call:unavailable':
        await _onUnavailable(data);
      case 'call:busy':
        await _onBusy(data);
      case 'call:error':
        await _onError(data);
    }
  }

  bool _matchesCallId(dynamic rawId) {
    final cid = asString(rawId);
    if (cid == null || cid.isEmpty) return true;
    return _callId == null || _callId == cid;
  }

  Future<void> _onRinging(Map<String, dynamic> data) async {
    if (_status != CallStatus.outgoing || !_isCaller) return;
    final cid = asString(data['callId']);
    if (cid == null || cid.isEmpty) return;
    _callId = cid;
    _media = CallMedia.fromWire(asString(data['media']));
    if (_pendingCancel) {
      _pendingCancel = false;
      _cancelFallback?.cancel();
      _cancelFallback = null;
      _emit('call:cancel', <String, Object?>{'callId': cid});
      await _cleanup();
      return;
    }
    _emitState(CallStatus.outgoing);
  }

  Future<void> _onIncoming(Map<String, dynamic> data) async {
    if (!supported) return;
    if (_status != CallStatus.idle) return;
    final cid = asString(data['callId']);
    if (cid == null || cid.isEmpty) return;
    final from = asMap(data['fromUser']);
    if (from.isEmpty) return;
    _resetFields();
    _callId = cid;
    _media = CallMedia.fromWire(asString(data['media']));
    _isCaller = false;
    _peer = CallPeer(
      id: asInt(from['id']),
      nickname: _pickName(from),
      avatar: asString(from['avatar']),
    );
    _emitState(CallStatus.incoming);
    unawaited(SystemSound.play(SystemSoundType.alert));
  }

  String _pickName(Map<String, dynamic> raw) {
    final nickname = asString(raw['nickname']) ?? '';
    if (nickname.isNotEmpty) return nickname;
    final username = asString(raw['username']) ?? '';
    if (username.isNotEmpty) return username;
    return L10n.tr('对方');
  }

  Future<void> _onAccepted(Map<String, dynamic> data) async {
    final cid = asString(data['callId']);
    if (cid == null || cid.isEmpty) return;
    if (_status != CallStatus.outgoing || !_isCaller || _callId != cid) {
      return;
    }
    _emitState(CallStatus.connecting);
    try {
      final pc = await _ensurePc();
      final offer = await pc.createOffer();
      await pc.setLocalDescription(offer);
      if (_callId != cid || _status == CallStatus.idle) return;
      _emit('call:offer', <String, Object?>{
        'callId': cid,
        'sdp': offer.sdp ?? '',
      });
    } catch (error) {
      await _signalingFailed(
        cid,
        L10n.tr('无法建立通话连接'),
      );
    }
  }

  Future<void> _onOffer(Map<String, dynamic> data) async {
    final cid = asString(data['callId']);
    final sdp = asString(data['sdp']) ?? '';
    if (cid == null || cid.isEmpty) return;
    if (_status != CallStatus.connecting ||
        _isCaller ||
        _callId != cid ||
        sdp.isEmpty) {
      return;
    }
    try {
      final pc = await _ensurePc();
      await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
      _remoteDescSet = true;
      await _flushPendingIce();
      if (_callId != cid || _status == CallStatus.idle) return;
      final answer = await pc.createAnswer();
      await pc.setLocalDescription(answer);
      if (_callId != cid || _status == CallStatus.idle) return;
      _emit('call:answer', <String, Object?>{
        'callId': cid,
        'sdp': answer.sdp ?? '',
      });
    } catch (error) {
      await _signalingFailed(cid, L10n.tr('无法建立通话连接'));
    }
  }

  Future<void> _onAnswer(Map<String, dynamic> data) async {
    final cid = asString(data['callId']);
    final sdp = asString(data['sdp']) ?? '';
    if (cid == null || cid.isEmpty) return;
    if (_status != CallStatus.connecting ||
        !_isCaller ||
        _callId != cid ||
        sdp.isEmpty) {
      return;
    }
    final pc = _pc;
    if (pc == null) return;
    try {
      await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
      _remoteDescSet = true;
      await _flushPendingIce();
    } catch (error) {
      await _signalingFailed(cid, L10n.tr('无法建立通话连接'));
    }
  }

  Future<void> _onIce(Map<String, dynamic> data) async {
    final cid = asString(data['callId']);
    if (_callId != cid) return;
    final raw = asMap(data['candidate']);
    final candidate = asString(raw['candidate']) ?? '';
    if (candidate.isEmpty) return;
    final indexRaw = raw['sdpMLineIndex'];
    final ice = RTCIceCandidate(
      candidate,
      asString(raw['sdpMid']),
      indexRaw is num ? indexRaw.toInt() : null,
    );
    final pc = _pc;
    if (pc == null || !_remoteDescSet) {
      _pendingIce.add(ice);
      return;
    }
    try {
      await pc.addCandidate(ice);
    } catch (error) {
      debugPrint('[Call] 添加 ICE 失败: $error');
    }
  }

  Future<void> _onRejected(Map<String, dynamic> data) async {
    if (_status == CallStatus.idle || !_matchesCallId(data['callId'])) return;
    _notify(L10n.tr('对方已拒绝通话'));
    await _cleanup();
  }

  Future<void> _onCancelled(Map<String, dynamic> data) async {
    if (_status == CallStatus.idle || !_matchesCallId(data['callId'])) return;
    if (_status == CallStatus.incoming) {
      _notify(L10n.tr('对方已取消通话'));
    }
    await _cleanup();
  }

  Future<void> _onEnded(Map<String, dynamic> data) async {
    if (_status == CallStatus.idle || !_matchesCallId(data['callId'])) return;
    final reason = asString(data['reason']) ?? '';
    if (reason == 'answered_elsewhere') {
      if (_status == CallStatus.incoming) {
        _notify(L10n.tr('已在其他设备接听'));
      }
    } else if (reason == 'missed') {
      if (_status == CallStatus.incoming) {
        _notify(L10n.tr('未接来电'));
      }
    } else if (reason == 'disconnected') {
      _notify(L10n.tr('通话已中断'));
    }
    await _cleanup();
  }

  Future<void> _onTimeout(Map<String, dynamic> data) async {
    if (_status == CallStatus.idle || !_matchesCallId(data['callId'])) return;
    _notify(L10n.tr('对方无人接听'));
    await _cleanup();
  }

  Future<void> _onUnavailable(Map<String, dynamic> data) async {
    if (_status == CallStatus.idle || !_matchesCallId(data['callId'])) return;
    _notify(L10n.tr('对方不在线，暂时无法接通'));
    await _cleanup();
  }

  Future<void> _onBusy(Map<String, dynamic> data) async {
    if (_status == CallStatus.idle || !_matchesCallId(data['callId'])) return;
    _notify(L10n.tr('对方正在通话中'));
    await _cleanup();
  }

  Future<void> _onError(Map<String, dynamic> data) async {
    if (_status == CallStatus.idle || !_matchesCallId(data['callId'])) return;
    final message = asString(data['message']) ?? L10n.tr('通话出错');
    _notify(message);
    final cid = _callId;
    if (cid != null) _emit('call:hangup', <String, Object?>{'callId': cid});
    await _cleanup();
  }

  Future<void> _signalingFailed(String cid, String message) async {
    if (_callId != cid || _status == CallStatus.idle) return;
    _notify(message);
    _emit('call:hangup', <String, Object?>{'callId': cid});
    await _cleanup();
  }

  void _resetFields() {
    _callId = null;
    _peer = null;
    _media = CallMedia.audio;
    _isCaller = false;
    _startedAt = null;
    _muted = false;
    _cameraOff = false;
    _speakerOn = false;
    _accepting = false;
    _pendingCancel = false;
    _remoteDescSet = false;
    _pendingIce.clear();
    _status = CallStatus.idle;
  }

  Future<void> _cleanup() async {
    _disconnectTimer?.cancel();
    _disconnectTimer = null;
    _cancelFallback?.cancel();
    _cancelFallback = null;

    final pc = _pc;
    _pc = null;
    _remoteDescSet = false;
    _pendingIce.clear();
    if (pc != null) {
      pc.onIceCandidate = null;
      pc.onTrack = null;
      pc.onConnectionState = null;
      pc.onIceConnectionState = null;
      try {
        await pc.dispose();
      } catch (error) {
        debugPrint('[Call] 释放 PeerConnection 失败: $error');
      }
    }

    final local = _localStream;
    _localStream = null;
    if (local != null) {
      for (final track in local.getTracks()) {
        try {
          await track.stop();
        } catch (_) {}
      }
    }
    _remoteStream = null;

    try {
      await Helper.setSpeakerphoneOn(false);
    } catch (_) {}

    _resetFields();
    _emitState(CallStatus.idle);
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_signals.cancel());
    unawaited(_cleanup());
    notice.dispose();
    super.dispose();
  }
}
