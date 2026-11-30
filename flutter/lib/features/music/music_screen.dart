import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/format.dart';
import '../../core/utils/lrc.dart';
import '../../data/model/music.dart';
import '../../data/repo/music_repository.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/remote_image.dart';
import 'music_controller.dart';

class MusicScreen extends ConsumerStatefulWidget {
  const MusicScreen({super.key});

  @override
  ConsumerState<MusicScreen> createState() => _MusicScreenState();
}

class _MusicScreenState extends ConsumerState<MusicScreen> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(musicControllerProvider.notifier).loadPlaylist(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(musicControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('音乐库'),
        actions: <Widget>[
          IconButton(
            tooltip: '重新加载歌单',
            onPressed: () => ref
                .read(musicControllerProvider.notifier)
                .loadPlaylist(force: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: state.tracks.isEmpty
          ? _buildEmpty(context, state)
          : LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 980;
                if (wide) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(child: _Playlist(state: state)),
                        const SizedBox(width: 20),
                        SizedBox(
                          width: 380,
                          child: Column(
                            children: <Widget>[
                              _PlayerPanel(state: state),
                              const SizedBox(height: 10),
                              Expanded(
                                child: _LyricsView(
                                  lines: state.lyrics,
                                  positionMs:
                                      state.position.inMilliseconds,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: _PlayerPanel(state: state),
                    ),
                    SizedBox(
                      height: 150,
                      child: _LyricsView(
                        lines: state.lyrics,
                        positionMs: state.position.inMilliseconds,
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(child: _Playlist(state: state)),
                  ],
                );
              },
            ),
    );
  }

  Widget _buildEmpty(BuildContext context, MusicState state) {
    if (state.loading) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (state.error != null) {
      return AppErrorView(
        message: state.error!,
        onRetry: () => ref
            .read(musicControllerProvider.notifier)
            .loadPlaylist(force: true),
      );
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.music_off_rounded, size: 42),
          const SizedBox(height: 10),
          const Text('歌单为空'),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => ref
                .read(musicControllerProvider.notifier)
                .loadPlaylist(force: true),
            child: const Text('重新加载'),
          ),
        ],
      ),
    );
  }
}

class _PlayerPanel extends ConsumerWidget {
  const _PlayerPanel({required this.state});

  final MusicState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final controller = ref.read(musicControllerProvider.notifier);
    final track = state.current;
    final cover = track == null
        ? ''
        : ref.read(musicRepositoryProvider).coverUrl(track);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              RemoteImage(
                url: cover,
                width: 84,
                height: 84,
                borderRadius: 12,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      track?.displayTitle ?? '未在播放',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      track?.author ?? '选择一首歌开始',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (state.error != null) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        state.error!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (state.loading)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Slider(
            value: state.progress,
            onChanged: state.duration.inMilliseconds <= 0
                ? null
                : (value) => controller.seek(
                      Duration(
                        milliseconds:
                            (state.duration.inMilliseconds * value).round(),
                      ),
                    ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: <Widget>[
                Text(
                  formatDuration(state.position),
                  style: theme.textTheme.labelSmall,
                ),
                const Spacer(),
                Text(
                  formatDuration(state.duration),
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: <Widget>[
              IconButton(
                tooltip: state.mode.label,
                onPressed: controller.cycleMode,
                icon: Icon(
                  switch (state.mode) {
                    PlayMode.list => Icons.repeat_rounded,
                    PlayMode.single => Icons.repeat_one_rounded,
                    PlayMode.shuffle => Icons.shuffle_rounded,
                  },
                  color: state.mode == PlayMode.list
                      ? scheme.onSurfaceVariant
                      : scheme.primary,
                ),
              ),
              IconButton(
                onPressed: controller.previous,
                icon: const Icon(Icons.skip_previous_rounded),
              ),
              IconButton.filled(
                onPressed: controller.toggle,
                iconSize: 30,
                padding: const EdgeInsets.all(10),
                icon: Icon(
                  state.playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
              ),
              IconButton(
                onPressed: () => controller.next(),
                icon: const Icon(Icons.skip_next_rounded),
              ),
              PopupMenuButton<double>(
                tooltip: '播放速度',
                initialValue: state.speed,
                onSelected: controller.setSpeed,
                itemBuilder: (context) => <PopupMenuEntry<double>>[
                  for (final speed in <double>[
                    0.5,
                    0.75,
                    1.0,
                    1.25,
                    1.5,
                    1.75,
                    2.0,
                  ])
                    PopupMenuItem<double>(
                      value: speed,
                      child: Text('${speed.toStringAsFixed(2)}×'),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Text(
                    '${state.speed.toStringAsFixed(2)}×',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LyricsView extends StatefulWidget {
  const _LyricsView({required this.lines, required this.positionMs});

  final List<LyricLine> lines;
  final int positionMs;

  @override
  State<_LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<_LyricsView> {
  final ScrollController _scroll = ScrollController();
  int _index = -1;

  @override
  void initState() {
    super.initState();
    _index = currentLyricIndex(widget.lines, widget.positionMs);
  }

  @override
  void didUpdateWidget(covariant _LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = currentLyricIndex(widget.lines, widget.positionMs);
    if (index != _index) {
      _index = index;
      if (index >= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scroll.hasClients) return;
          final target = (index * 44.0).clamp(
            0.0,
            _scroll.position.maxScrollExtent,
          );
          _scroll.animateTo(
            target,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        });
      }
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (widget.lines.isEmpty) {
      return Center(
        child: Text(
          '暂无歌词',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: widget.lines.length,
      itemBuilder: (context, index) {
        final active = index == _index;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Text(
            widget.lines[index].text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.4,
              color: active ? scheme.primary : scheme.onSurfaceVariant,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              fontSize: active ? 15 : 13,
            ),
          ),
        );
      },
    );
  }
}

class _Playlist extends ConsumerWidget {
  const _Playlist({required this.state});

  final MusicState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Row(
            children: <Widget>[
              Text(
                '歌单',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${state.tracks.length} 首',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: state.tracks.length,
            itemBuilder: (context, index) {
              final track = state.tracks[index];
              final active = index == state.index;
              final cover = ref.read(musicRepositoryProvider).coverUrl(track);
              return Material(
                color: active
                    ? theme.colorScheme.primary.withValues(alpha: 0.08)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => ref
                      .read(musicControllerProvider.notifier)
                      .playAt(index),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    child: Row(
                      children: <Widget>[
                        SizedBox(
                          width: 26,
                          child: Text(
                            '${index + 1}'.padLeft(2, '0'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: active
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        RemoteImage(
                          url: cover,
                          width: 38,
                          height: 38,
                          borderRadius: 6,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                track.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight:
                                      active ? FontWeight.w600 : FontWeight.w400,
                                  color: active
                                      ? theme.colorScheme.primary
                                      : null,
                                ),
                              ),
                              Text(
                                track.author,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (active)
                          Icon(
                            state.playing
                                ? Icons.graphic_eq_rounded
                                : Icons.play_arrow_rounded,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
