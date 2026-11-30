import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/utils/lrc.dart';
import 'package:hanphone_blog/data/model/music.dart';

void main() {
  test('LRC 解析：多时间戳、元信息、排序', () {
    const lyric = '''
[ar:歌手]
[00:01.00]第一句
[00:03.50][00:10.00]重复句
[00:05]无毫秒
''';
    final lines = parseLrc(lyric);
    expect(lines, hasLength(4));
    expect(lines.first.timeMs, 1000);
    expect(lines.first.text, '第一句');
    expect(lines[1].timeMs, 3500);
    expect(lines[1].text, '重复句');
    expect(lines.last.timeMs, 10000);
  });

  test('LRC 翻译按时间合并', () {
    const lyric = '[00:01.00]Hello\n[00:02.00]World\n';
    const translation = '[00:01.00]你好\n';
    final lines = parseLrc(lyric, translation);
    expect(lines[0].text, 'Hello\n你好');
    expect(lines[1].text, 'World');
  });

  test('当前歌词下标二分查找', () {
    final lines = parseLrc(
      '[00:01.00]a\n[00:05.00]b\n[00:09.00]c\n',
    );
    expect(currentLyricIndex(lines, 0), -1);
    expect(currentLyricIndex(lines, 1000), 0);
    expect(currentLyricIndex(lines, 4999), 0);
    expect(currentLyricIndex(lines, 5000), 1);
    expect(currentLyricIndex(lines, 100000), 2);
    expect(currentLyricIndex(const <LyricLine>[], 1000), -1);
  });

  test('歌曲地址码率用 double', () {
    final song = MusicSongUrl.fromJson(<String, dynamic>{
      'url': 'https://example.com/a.mp3',
      'size': 123,
      'br': 320.004,
    });
    expect(song.url, 'https://example.com/a.mp3');
    expect(song.br, 320.004);
  });

  test('歌单条目解析', () {
    final track = MusicTrack.fromJson(<String, dynamic>{
      'id': '123',
      'title': '歌名',
      'author': '歌手',
      'url': '',
      'pic': 'https://example.com/cover.jpg',
    });
    expect(track.id, '123');
    expect(track.displayTitle, '歌名');
    expect(track.author, '歌手');
  });
}
