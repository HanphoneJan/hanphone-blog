import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';

import '../../core/utils/lrc.dart';
import '../../data/model/music.dart';
import '../../data/repo/music_repository.dart';

enum PlayMode { list, single, shuffle }

extension PlayModeLabel on PlayMode {
  String get label => switch (this) {
        PlayMode.list => '列表循环',
        PlayMode.single => '单曲循环',
        PlayMode.shuffle => '随机播放',
      };

  PlayMode get next => switch (this) {
        PlayMode.list => PlayMode.single,
        PlayMode.single => PlayMode.shuffle,
        PlayMode.shuffle => PlayMode.list,
      };
}

class MusicState {
  const MusicState({
    this.tracks = const <MusicTrack>[],
    this.index = -1,
    this.playing = false,
    this.loading = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.speed = 1.0,
    this.mode = PlayMode.list,
    this.lyrics = const <LyricLine>[],
    this.error,
  });

  final List<MusicTrack> tracks;
  final int index;
  final bool playing;
  final bool loading;
  final Duration position;
  final Duration duration;
  final double speed;
  final PlayMode mode;
  final List<LyricLine> lyrics;
  final String? error;

  MusicTrack? get current =>
      index >= 0 && index < tracks.length ? tracks[index] : null;

  double get progress {
    if (duration.inMilliseconds <= 0) return 0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0, 1);
  }

  MusicState copyWith({
    List<MusicTrack>? tracks,
    int? index,
    bool? playing,
    bool? loading,
    Duration? position,
    Duration? duration,
    double? speed,
    PlayMode? mode,
    List<LyricLine>? lyrics,
    String? error,
    bool clearError = false,
  }) {
    return MusicState(
      tracks: tracks ?? this.tracks,
      index: index ?? this.index,
      playing: playing ?? this.playing,
      loading: loading ?? this.loading,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      speed: speed ?? this.speed,
      mode: mode ?? this.mode,
      lyrics: lyrics ?? this.lyrics,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final NotifierProvider<MusicController, MusicState> musicControllerProvider =
    NotifierProvider<MusicController, MusicState>(MusicController.new);

class MusicController extends Notifier<MusicState> {
  static const String _userAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  static const Map<String, String> _headers = <String, String>{
    'User-Agent': _userAgent,
    'Referer': 'https://music.163.com/',
  };

  Player? _player;
  final List<StreamSubscription<dynamic>> _subscriptions =
      <StreamSubscription<dynamic>>[];
  final Random _random = Random();
  bool _recovering = false;
  int _recoverAttempts = 0;

  @override
  MusicState build() {
    try {
      final player = Player();
      _player = player;
      _subscriptions.add(
        player.stream.position.listen((position) {
          if (!ref.mounted) return;
          state = state.copyWith(position: position);
        }),
      );
      _subscriptions.add(
        player.stream.duration.listen((duration) {
          if (!ref.mounted) return;
          state = state.copyWith(duration: duration);
        }),
      );
      _subscriptions.add(
        player.stream.playing.listen((playing) {
          if (!ref.mounted) return;
          state = state.copyWith(playing: playing);
        }),
      );
      _subscriptions.add(
        player.stream.completed.listen((completed) {
          if (!ref.mounted || !completed) return;
          unawaited(_onCompleted());
        }),
      );
      _subscriptions.add(
        player.stream.error.listen((message) {
          if (!ref.mounted) return;
          state = state.copyWith(error: message);
          unawaited(_recoverFromError());
        }),
      );
    } catch (error) {
      return MusicState(error: '播放器初始化失败：$error');
    }

    ref.onDispose(() {
      for (final subscription in _subscriptions) {
        subscription.cancel();
      }
      _player?.dispose();
      _player = null;
    });

    return const MusicState();
  }

  Future<void> loadPlaylist({bool force = false}) async {
    if (state.loading) return;
    if (state.tracks.isNotEmpty && !force) return;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final tracks = await ref.read(musicRepositoryProvider).playlist();
      state = state.copyWith(
        tracks: tracks,
        loading: false,
        index: state.index < 0 && tracks.isNotEmpty ? 0 : state.index,
      );
    } catch (error) {
      state = state.copyWith(loading: false, error: error.toString());
    }
  }

  Future<void> playAt(int index) async {
    if (index < 0 || index >= state.tracks.length) return;
    final player = _player;
    if (player == null) {
      state = state.copyWith(error: '播放器不可用（Linux 需要安装 libmpv）');
      return;
    }
    final track = state.tracks[index];
    _recoverAttempts = 0;
    state = state.copyWith(
      index: index,
      loading: true,
      position: Duration.zero,
      duration: Duration.zero,
      lyrics: const <LyricLine>[],
      clearError: true,
    );
    try {
      final url = await ref.read(musicRepositoryProvider).songUrl(track.id);
      if (url == null || url.isEmpty) {
        state = state.copyWith(
          loading: false,
          playing: false,
          error: '该歌曲暂不可播放（可能需要会员）',
        );
        return;
      }
      if (state.index != index) return;
      await player.open(Media(url, httpHeaders: _headers), play: true);
      state = state.copyWith(loading: false, playing: true);
      unawaited(_loadLyrics(track));
    } catch (error) {
      state = state.copyWith(
        loading: false,
        playing: false,
        error: error.toString(),
      );
    }
  }

  /// 签名 URL 可能过期/被 CDN 拒绝：重新按 id 解析一次，并从当前位置续播。
  Future<void> _recoverFromError() async {
    if (_recovering || _recoverAttempts >= 1) return;
    final track = state.current;
    final player = _player;
    if (track == null || player == null) return;
    _recovering = true;
    _recoverAttempts++;
    try {
      final url = await ref.read(musicRepositoryProvider).songUrl(track.id);
      if (url == null || url.isEmpty) return;
      if (state.current?.id != track.id) return;
      await player.open(
        Media(url, httpHeaders: _headers, start: state.position),
        play: true,
      );
    } catch (_) {
      // 保留原始错误提示，交给用户重试。
    } finally {
      _recovering = false;
    }
  }

  Future<void> _loadLyrics(MusicTrack track) async {
    try {
      final lyric = await ref.read(musicRepositoryProvider).lyric(track.id);
      if (state.current?.id != track.id) return;
      state = state.copyWith(
        lyrics: parseLrc(lyric.lyric, lyric.tlyric),
      );
    } catch (_) {
      if (state.current?.id == track.id) {
        state = state.copyWith(lyrics: const <LyricLine>[]);
      }
    }
  }

  Future<void> toggle() async {
    if (state.current == null) {
      if (state.tracks.isNotEmpty) await playAt(0);
      return;
    }
    final player = _player;
    if (player == null) return;
    await player.playOrPause();
  }

  Future<void> seek(Duration position) async {
    final player = _player;
    if (player == null) return;
    state = state.copyWith(position: position);
    await player.seek(position);
  }

  Future<void> setSpeed(double speed) async {
    final player = _player;
    state = state.copyWith(speed: speed);
    await player?.setRate(speed);
  }

  Future<void> next({bool auto = false}) async {
    if (state.tracks.isEmpty) return;
    if (auto && state.mode == PlayMode.single) {
      await _player?.seek(Duration.zero);
      await _player?.play();
      return;
    }
    final nextIndex = state.mode == PlayMode.shuffle
        ? _randomIndex()
        : (state.index + 1) % state.tracks.length;
    await playAt(nextIndex);
  }

  Future<void> previous() async {
    if (state.tracks.isEmpty) return;
    final index =
        (state.index - 1 + state.tracks.length) % state.tracks.length;
    await playAt(index);
  }

  void cycleMode() => state = state.copyWith(mode: state.mode.next);

  Future<void> _onCompleted() async {
    await next(auto: true);
  }

  int _randomIndex() {
    if (state.tracks.length <= 1) return 0;
    var index = state.index;
    while (index == state.index) {
      index = _random.nextInt(state.tracks.length);
    }
    return index;
  }
}
