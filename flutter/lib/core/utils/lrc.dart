import '../../data/model/music.dart';

/// LRC 歌词解析（纯函数）。
///
/// 支持 `[mm:ss.xx]` / `[mm:ss.xxx]` / `[mm:ss]`、一行多个时间戳、翻译歌词按时间合并。
final RegExp _timeTag = RegExp(r'\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?]');

int _tagToMs(String minute, String second, String? fraction) {
  final m = int.tryParse(minute) ?? 0;
  final s = int.tryParse(second) ?? 0;
  final ms = switch (fraction?.length) {
    1 => (int.tryParse(fraction!) ?? 0) * 100,
    2 => (int.tryParse(fraction!) ?? 0) * 10,
    3 => int.tryParse(fraction!) ?? 0,
    _ => 0,
  };
  return (m * 60 + s) * 1000 + ms;
}

List<LyricLine> parseLrc(String? lyric, [String? translation]) {
  if (lyric == null || lyric.trim().isEmpty) return const <LyricLine>[];

  final translated = <int, String>{};
  if (translation != null && translation.trim().isNotEmpty) {
    for (final raw in translation.split('\n')) {
      final tags = _timeTag.allMatches(raw).toList(growable: false);
      if (tags.isEmpty) continue;
      final text = raw.substring(tags.last.end).trim();
      if (text.isEmpty) continue;
      for (final tag in tags) {
        translated[_tagToMs(tag.group(1)!, tag.group(2)!, tag.group(3))] =
            text;
      }
    }
  }

  final result = <LyricLine>[];
  for (final raw in lyric.split('\n')) {
    final tags = _timeTag.allMatches(raw).toList(growable: false);
    if (tags.isEmpty) continue;
    final text = raw.substring(tags.last.end).trim();
    if (text.isEmpty) continue;
    for (final tag in tags) {
      final ms = _tagToMs(tag.group(1)!, tag.group(2)!, tag.group(3));
      final tr = translated[ms];
      result.add(
        LyricLine(
          timeMs: ms,
          text: (tr == null || tr.isEmpty) ? text : '$text\n$tr',
        ),
      );
    }
  }
  result.sort((a, b) => a.timeMs.compareTo(b.timeMs));
  return result;
}

/// 当前播放位置对应的歌词下标；没有匹配返回 -1。
int currentLyricIndex(List<LyricLine> lines, int positionMs) {
  if (lines.isEmpty) return -1;
  var low = 0;
  var high = lines.length - 1;
  var answer = -1;
  while (low <= high) {
    final mid = (low + high) >> 1;
    if (lines[mid].timeMs <= positionMs) {
      answer = mid;
      low = mid + 1;
    } else {
      high = mid - 1;
    }
  }
  return answer;
}
