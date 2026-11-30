import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/net/api_client.dart';
import '../../core/net/api_client_provider.dart';
import '../../core/net/api_exception.dart';
import '../../core/net/error_mapper.dart';
import '../../core/utils/json.dart';
import '../model/music.dart';

final Provider<MusicApi> musicApiProvider = Provider<MusicApi>(
  (ref) => MusicApi(ref.watch(apiClientProvider)),
);

/// 音乐走站点 BFF：`/next-api/music?server=netease&type=playlist|song|lrc|pic&id=`。
class MusicApi {
  const MusicApi(this._client);

  final ApiClient _client;

  Future<List<MusicTrack>> playlist(String id) async {
    try {
      final response = await _client.next.get<dynamic>(
        'music',
        queryParameters: <String, Object?>{
          'server': 'netease',
          'type': 'playlist',
          'id': id,
        },
      );
      final data = response.data;
      if (data is! List) throw const ApiException('歌单加载失败');
      return data
          .whereType<Map<Object?, Object?>>()
          .map((item) => MusicTrack.fromJson(asMap(item)))
          .toList(growable: false);
    } on Object catch (error) {
      throw _map(error, '歌单加载失败');
    }
  }

  Future<String?> songUrl(String id) async {
    try {
      final response = await _client.next.get<dynamic>(
        'music',
        queryParameters: <String, Object?>{
          'server': 'netease',
          'type': 'song',
          'id': id,
        },
      );
      final url = MusicSongUrl.fromJson(asMap(response.data)).url;
      return (url == null || url.isEmpty) ? null : url;
    } on Object catch (error) {
      throw _map(error, '获取播放地址失败');
    }
  }

  Future<MusicLyric> lyric(String id) async {
    try {
      final response = await _client.next.get<dynamic>(
        'music',
        queryParameters: <String, Object?>{
          'server': 'netease',
          'type': 'lrc',
          'id': id,
        },
      );
      return MusicLyric.fromJson(asMap(response.data));
    } on Object catch (error) {
      throw _map(error, '歌词加载失败');
    }
  }
}

Object _map(Object error, String fallback) {
  if (error is ApiException) return error;
  if (error is DioException) {
    final mapped = mapDioException(error);
    return ApiException(mapped.message);
  }
  return ApiException(fallback);
}

final Provider<MusicRepository> musicRepositoryProvider =
    Provider<MusicRepository>(
  (ref) => MusicRepository(ref.watch(musicApiProvider)),
);

class MusicRepository {
  const MusicRepository(this.api);

  static const String defaultPlaylistId = '2093306814';

  final MusicApi api;

  Future<List<MusicTrack>> playlist({
    String id = defaultPlaylistId,
  }) {
    return api.playlist(id);
  }

  Future<String?> songUrl(String id) => api.songUrl(id);

  Future<MusicLyric> lyric(String id) => api.lyric(id);

  String coverUrl(MusicTrack track) {
    final pic = track.pic;
    if (pic.startsWith('http://') || pic.startsWith('https://')) {
      return pic.replaceFirst('http://', 'https://');
    }
    final id = pic.trim().isEmpty ? track.id : pic;
    if (id.isEmpty) return '';
    return '${AppConfig.nextBase}music'
        '?server=netease&type=pic&id=${Uri.encodeComponent(id)}';
  }
}
