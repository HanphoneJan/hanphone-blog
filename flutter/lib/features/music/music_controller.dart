import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:audio_service/audio_service.dart';
import 'package:media_kit/media_kit.dart';

import '../../core/utils/lrc.dart';
import '../../data/model/music.dart';
import '../../data/repo/music_repository.dart';
import 'music_audio_handler.dart';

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
  DateTime _lastHandlerSync = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  MusicState build() {
    try {
      final player = Player();
      _player = player;
      _subscriptions.add(
        player.stream.position.listen((position) {
          if (!ref.mounted) return;
          state = state.copyWith(position: position);
          final now = DateTime.now();
          if (state.playing &&
              now.difference(_lastHandlerSync).inMilliseconds >= 1000) {
            _syncHandler();
          }
        }),
      );
      _subscriptions.add(
        player.stream.duration.listen((duration) {
          if (!ref.mounted) return;
          state = state.copyWith(duration: duration);
          _syncHandler();
        }),
      );
      _subscriptions.add(
        player.stream.playing.listen((playing) {
          if (!ref.mounted) return;
          state = state.copyWith(playing: playing);
          _syncHandler();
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

    final handler = musicAudioHandler;
    if (handler != null) {
      handler
        ..onPlay = play
        ..onPause = pause
        ..onNext = next
        ..onPrevious = previous
        ..onSeek = seek;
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
      _syncQueue();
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
      _syncHandler();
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

  Future<void> play() async {
    if (state.current == null) {
      if (state.tracks.isNotEmpty) await playAt(0);
      return;
    }
    await _player?.play();
    _syncHandler();
  }

  Future<void> pause() async {
    await _player?.pause();
    _syncHandler();
  }

  Future<void> toggle() async {
    if (state.current == null) {
      if (state.tracks.isNotEmpty) await playAt(0);
      return;
    }
    if (state.playing) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seek(Duration position) async {
    final player = _player;
    if (player == null) return;
    state = state.copyWith(position: position);
    await player.seek(position);
    _syncHandler();
  }

  Future<void> setSpeed(double speed) async {
    final player = _player;
    state = state.copyWith(speed: speed);
    await player?.setRate(speed);
    _syncHandler();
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

  void _syncHandler() {
    _lastHandlerSync = DateTime.now();
    final handler = musicAudioHandler;
    final track = state.current;
    if (handler == null || track == null) return;
    final cover = ref.read(musicRepositoryProvider).coverUrl(track);
    // MediaItem 的相等性只看 id：先用 null 时长发一次，之后再发带时长的同 id 项
    // 会被 BehaviorSubject 吞掉，Android 通知进度条就一直是 0/0。
    // 因此等时长已知后首次发送（切歌时旧标题会短暂保留到新时长到达）。
    if (state.duration > Duration.zero) {
      handler.mediaItem.add(
        MediaItem(
          id: track.id,
          title: track.displayTitle,
          artist: track.author,
          artUri: cover.isEmpty ? null : Uri.tryParse(cover),
          duration: state.duration,
        ),
      );
    }
    // 通知的进度条依赖 MediaItem.duration；把当前队列项的时长也补上。
    final queue = handler.queue.value;
    final index = state.index;
    if (queue.isNotEmpty &&
        index >= 0 &&
        index < queue.length &&
        state.duration > Duration.zero) {
      final currentQueueItem = queue[index];
      if (currentQueueItem.duration != state.duration) {
        final updated = List<MediaItem>.of(queue);
        updated[index] = MediaItem(
          id: currentQueueItem.id,
          title: currentQueueItem.title,
          artist: currentQueueItem.artist,
          artUri: currentQueueItem.artUri,
          duration: state.duration,
        );
        handler.queue.add(updated);
      }
    }
    handler.playbackState.add(
      PlaybackState(
        controls: <MediaControl>[
          MediaControl.skipToPrevious,
          state.playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const <MediaAction>{MediaAction.seek},
        androidCompactActionIndices: const <int>[0, 1, 2],
        processingState: state.loading
            ? AudioProcessingState.loading
            : AudioProcessingState.ready,
        playing: state.playing,
        updatePosition: state.position,
        speed: state.speed,
        queueIndex: state.index,
      ),
    );
  }

  void _syncQueue() {
    final handler = musicAudioHandler;
    if (handler == null) return;
    handler.queue.add(
      state.tracks.map((track) {
        final cover = ref.read(musicRepositoryProvider).coverUrl(track);
        return MediaItem(
          id: track.id,
          title: track.displayTitle,
          artist: track.author,
          artUri: cover.isEmpty ? null : Uri.tryParse(cover),
        );
      }).toList(growable: false),
    );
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
