/// 通话媒体类型。
enum CallMedia {
  audio('audio'),
  video('video');

  const CallMedia(this.wire);
  final String wire;

  static CallMedia fromWire(String? value) =>
      value == 'video' ? CallMedia.video : CallMedia.audio;
}

/// 通话对端。
class CallPeer {
  const CallPeer({required this.id, required this.nickname, this.avatar});

  final int id;
  final String nickname;
  final String? avatar;
}

/// 通话界面状态（由 [CallController] 驱动全局来电/通话层）。
enum CallStatus { idle, outgoing, incoming, connecting, active }

/// 1:1 通话 ICE 服务器（GET /chat-api/api/rtc/ice）。
class CallIceServer {
  const CallIceServer({required this.urls, this.username, this.credential});

  final List<String> urls;
  final String? username;
  final String? credential;

  Map<String, Object?> toRtcConfig() => <String, Object?>{
    'urls': urls,
    if (username != null && username!.isNotEmpty) 'username': username,
    if (credential != null && credential!.isNotEmpty)
      'credential': credential,
  };
}

class CallIceConfig {
  const CallIceConfig({required this.iceServers, this.ttl = 3600});

  final List<CallIceServer> iceServers;
  final int ttl;
}

/// 通话记录消息附加信息（messages.meta jsonb）。
class CallMessageMeta {
  const CallMessageMeta({
    this.callId,
    this.media,
    this.status,
    this.durationSec = 0,
  });

  final String? callId;
  final String? media;
  final String? status;
  final int durationSec;

  factory CallMessageMeta.fromJson(Map<String, dynamic> json) {
    return CallMessageMeta(
      callId: _asOptionalString(json['callId']),
      media: _asOptionalString(json['media']),
      status: _asOptionalString(json['status']),
      durationSec: json['durationSec'] is num
          ? (json['durationSec'] as num).toInt()
          : 0,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    if (callId != null) 'callId': callId,
    if (media != null) 'media': media,
    if (status != null) 'status': status,
    'durationSec': durationSec,
  };
}

String? _asOptionalString(Object? value) {
  if (value is String && value.isNotEmpty) return value;
  return null;
}
