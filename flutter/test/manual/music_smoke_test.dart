import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

void main() {
  final enabled = Platform.environment['MUSIC_SMOKE'] == '1';

  test('BFF 歌单 + libmpv 实际播放', () async {
    MediaKit.ensureInitialized();
    final dio = Dio();
    final playlist = await dio.get<dynamic>(
      'https://hanphone.cn/next-api/music',
      queryParameters: <String, Object?>{
        'server': 'netease',
        'type': 'playlist',
        'id': '2093306814',
      },
    );
    final tracks = playlist.data as List<dynamic>;
    expect(tracks, isNotEmpty);

    String? url;
    for (final raw in tracks.take(10)) {
      final id = (raw as Map<dynamic, dynamic>)['id'];
      final response = await dio.get<dynamic>(
        'https://hanphone.cn/next-api/music',
        queryParameters: <String, Object?>{
          'server': 'netease',
          'type': 'song',
          'id': '$id',
        },
      );
      final candidate = (response.data as Map<dynamic, dynamic>)['url'];
      if (candidate is String && candidate.isNotEmpty) {
        url = candidate;
        break;
      }
    }
    expect(url, isNotNull);

    final player = Player();
    await player.open(
      Media(
        url!,
        httpHeaders: const <String, String>{
          'User-Agent':
              'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
          'Referer': 'https://music.163.com/',
        },
      ),
      play: true,
    );
    await Future<void>.delayed(const Duration(seconds: 8));
    // ignore: avoid_print
    print(
      'position=${player.state.position} duration=${player.state.duration} '
      'playing=${player.state.playing}',
    );
    expect(player.state.position.inMilliseconds, greaterThan(0));
    await player.dispose();
  },
      timeout: const Timeout(Duration(minutes: 3)),
      skip: enabled
          ? false
          : '手动冒烟：MUSIC_SMOKE=1 LD_LIBRARY_PATH=<libmpv 目录> flutter test test/manual/music_smoke_test.dart');
}
