import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/net/api_client.dart';
import '../../core/net/api_client_provider.dart';
import '../../core/net/api_exception.dart';
import '../../core/utils/json.dart';
import '../model/chat.dart';
import '../model/call.dart';

final Provider<ChatApi> chatApiProvider = Provider<ChatApi>(
  (ref) => ChatApi(ref.watch(apiClientProvider)),
);

/// 聊天 REST（与 socket 同源，`/chat-api/`，Bearer 鉴权）。
class ChatApi {
  const ChatApi(this._client);

  final ApiClient _client;

  Future<List<PrivateChatMessage>> messagesWithAdmin({int limit = 200}) async {
    final response = await _client.chat.get<dynamic>(
      'api/messages/admin',
      queryParameters: <String, Object?>{'limit': limit},
    );
    return _parseMessages(response.data);
  }

  Future<List<PrivateChatMessage>> messagesWithUser(
    int userId, {
    int limit = 200,
  }) async {
    final response = await _client.chat.get<dynamic>(
      'api/messages/$userId',
      queryParameters: <String, Object?>{'limit': limit},
    );
    return _parseMessages(response.data);
  }

  List<PrivateChatMessage> _parseMessages(Object? data) {
    final json = asMap(data);
    if (json['success'] != true) {
      throw ApiException(asString(json['message']) ?? '加载聊天记录失败');
    }
    return asList(json['messages'], PrivateChatMessage.fromJson);
  }

  Future<List<ChatUser>> users() async {
    final response = await _client.chat.get<dynamic>('api/users/all');
    final json = asMap(response.data);
    if (json['success'] != true) {
      throw ApiException(asString(json['message']) ?? '加载用户列表失败');
    }
    return asList(json['users'], ChatUser.fromJson);
  }

  Future<ChatUser?> adminProfile() async {
    final response = await _client.chat.get<dynamic>('api/user/admin');
    return ChatAdminResponse.fromJson(asMap(response.data)).user;
  }

  Future<Map<int, int>> unread() async {
    final response = await _client.chat.get<dynamic>('api/users/unread');
    return ChatUnreadResponse.fromJson(asMap(response.data)).unread;
  }

  /// 1:1 通话 ICE / TURN 临时凭证。
  Future<CallIceConfig> iceConfig() async {
    final response = await _client.chat.get<dynamic>('api/rtc/ice');
    final json = asMap(response.data);
    final servers = <CallIceServer>[];
    final rawServers = json['iceServers'];
    if (rawServers is List) {
      for (final raw in rawServers) {
        if (raw is! Map) continue;
        final map = asMap(raw);
        final rawUrls = map['urls'];
        final urls = <String>[];
        if (rawUrls is String && rawUrls.isNotEmpty) {
          urls.add(rawUrls);
        } else if (rawUrls is List) {
          for (final url in rawUrls) {
            if (url is String && url.isNotEmpty) urls.add(url);
          }
        }
        if (urls.isEmpty) continue;
        servers.add(
          CallIceServer(
            urls: urls,
            username: asString(map['username']),
            credential: asString(map['credential']),
          ),
        );
      }
    }
    final rawTtl = json['ttl'];
    return CallIceConfig(
      iceServers: servers,
      ttl: rawTtl is num ? rawTtl.toInt() : 3600,
    );
  }
}
