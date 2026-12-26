import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/data/model/call.dart';
import 'package:hanphone_blog/data/model/chat.dart';

void main() {
  test('通话记录私信解析 kind / meta 并往返', () {
    final message = PrivateChatMessage.fromJson(<String, dynamic>{
      'id': 9,
      'senderId': 1000,
      'receiverId': 7,
      'content': '[视频通话] 已结束 01:05',
      'timestamp': '2026-12-01T10:00:00Z',
      'isRead': false,
      'toAi': false,
      'fromAi': false,
      'kind': 'call',
      'meta': <String, dynamic>{
        'callId': 'call-1',
        'media': 'video',
        'status': 'completed',
        'durationSec': 65,
      },
    });
    expect(message.isCallRecord, isTrue);
    expect(message.isFileRecord, isFalse);
    expect(message.fileMeta, isNull);
    expect(message.meta?.media, 'video');
    expect(message.meta?.status, 'completed');
    expect(message.meta?.durationSec, 65);
    expect(message.copyWith(isRead: true).isCallRecord, isTrue);
    final json = message.toJson();
    expect(json['kind'], 'call');
    final meta = json['meta'] as Map<String, dynamic>;
    expect(meta.containsKey('fileId'), isFalse);
    final parsed = PrivateChatMessage.fromJson(json);
    expect(parsed.meta?.callId, 'call-1');
    expect(parsed.fileMeta, isNull);
  });

  test('普通文本私信保持 text 且无 meta', () {
    final message = PrivateChatMessage.fromJson(<String, dynamic>{
      'id': 10,
      'senderId': 7,
      'receiverId': 1000,
      'content': '你好',
      'timestamp': '2026-12-01T10:00:00Z',
    });
    expect(message.isCallRecord, isFalse);
    expect(message.meta, isNull);
  });

  test('CallMedia 与 ICE 配置序列化', () {
    expect(CallMedia.fromWire('video'), CallMedia.video);
    expect(CallMedia.fromWire('audio'), CallMedia.audio);
    expect(CallMedia.fromWire(null), CallMedia.audio);
    final server = CallIceServer(
      urls: <String>['turn:turn.example.com:3478?transport=udp'],
      username: '1000:7',
      credential: 'c',
    );
    final map = server.toRtcConfig();
    expect(map['urls'], server.urls);
    expect(map['username'], '1000:7');
    expect(map['credential'], 'c');
  });
}
