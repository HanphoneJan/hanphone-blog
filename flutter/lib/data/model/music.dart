import '../../core/utils/json.dart';

import '../../core/i18n/l10n.dart';

class MusicTrack {
  const MusicTrack({
    this.id = '',
    this.title = '',
    this.author = '',
    this.url = '',
    this.pic = '',
    this.lrc = '',
  });

  final String id;
  final String title;
  final String author;

  /// 歌单接口里为空，按 id 单独取。
  final String url;

  /// 可能是 http(s) 地址，也可能是图片 id。
  final String pic;
  final String lrc;

  String get displayTitle => title.isEmpty ? L10n.tr('未知歌曲') : title;

  factory MusicTrack.fromJson(Map<String, dynamic> json) {
    return MusicTrack(
      id: asString(json['id']) ?? '',
      title: asString(json['title']) ?? '',
      author: asString(json['author']) ?? '',
      url: asString(json['url']) ?? '',
      pic: asString(json['pic']) ?? '',
      lrc: asString(json['lrc']) ?? '',
    );
  }
}

class MusicSongUrl {
  const MusicSongUrl({this.url, this.size, this.br});

  final String? url;
  final int? size;

  /// 码率是小数（如 320.004），不能用 int。
  final double? br;

  factory MusicSongUrl.fromJson(Map<String, dynamic> json) {
    return MusicSongUrl(
      url: asString(json['url']),
      size: json['size'] == null ? null : asInt(json['size']),
      br: json['br'] == null ? null : asDouble(json['br']),
    );
  }
}

class MusicLyric {
  const MusicLyric({this.lyric, this.tlyric});

  final String? lyric;
  final String? tlyric;

  factory MusicLyric.fromJson(Map<String, dynamic> json) {
    return MusicLyric(
      lyric: asString(json['lyric']),
      tlyric: asString(json['tlyric']),
    );
  }
}

class LyricLine {
  const LyricLine({required this.timeMs, required this.text});

  final int timeMs;
  final String text;
}
