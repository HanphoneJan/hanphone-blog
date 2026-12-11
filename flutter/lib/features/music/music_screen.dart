import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/utils/format.dart';
import '../../core/utils/lrc.dart';
import '../../data/model/music.dart';
import '../../data/repo/music_repository.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/remote_image.dart';
import 'music_controller.dart';

/// 倍速选项：与原生一致（无 1.75×）。
const List<double> _speedOptions = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

/// 整数倍速补一位小数（1.0× / 2.0×），其余按原值（0.75× / 1.25×）。
String _formatSpeed(double speed) {
  final text = speed == speed.roundToDouble()
      ? speed.toStringAsFixed(1)
      : '$speed';
  return '$text×';
}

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

  Future<void> _openPlaylist() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _PlaylistSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(musicControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('音乐库')),
        actions: <Widget>[
          IconButton(
            tooltip: context.tr('播放列表'),
            onPressed: _openPlaylist,
            icon: const Icon(Icons.queue_music_outlined),
          ),
        ],
      ),
      body: _buildBody(state),
    );
  }

  Widget _buildBody(MusicState state) {
    // 拉歌单才整页 loading；切歌只走 preparing（封面/播放键转圈）。
    if (state.loading && state.tracks.isEmpty) {
      return const Center(
        child: SizedBox(
          width: 32,
          height: 32,
          child: CircularProgressIndicator(strokeWidth: 3),
        ),
      );
    }
    if (state.error != null && state.tracks.isEmpty && state.index < 0) {
      return Center(
        child: AppErrorView(
          message: state.error!,
          onRetry: () => ref
              .read(musicControllerProvider.notifier)
              .loadPlaylist(force: true),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 980;
        // 竖屏手机固定 220；横屏/矮窗口按剩余高度收缩，避免 Column 溢出。
        final coverSize = (constraints.maxHeight - 400).clamp(0.0, 220.0);
        if (!wide) {
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _PlayerColumn(state: state, coverSize: coverSize),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Expanded(child: _PlaylistPane()),
              const SizedBox(width: 20),
              SizedBox(
                width: 420,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: _PlayerColumn(state: state, coverSize: coverSize),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 整页播放器：封面 → 歌名/歌手 → 歌词（占剩余高度）→ 进度 → 控制。
class _PlayerColumn extends ConsumerWidget {
  const _PlayerColumn({required this.state, this.coverSize = 220});

  final MusicState state;
  final double coverSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final controller = ref.read(musicControllerProvider.notifier);
    final track = state.current;
    final cover = track == null
        ? ''
        : ref.read(musicRepositoryProvider).coverUrl(track);
    final error = state.error ?? '';

    return Column(
      children: <Widget>[
        if (coverSize > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: SizedBox(
              width: coverSize,
              height: coverSize,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  if (cover.isNotEmpty)
                    RemoteImage(
                      url: cover,
                      width: coverSize,
                      height: coverSize,
                      borderRadius: 16,
                    ),
                  if (state.preparing)
                    const SizedBox(
                      width: 40,
                      height: 40,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            track?.displayTitle ?? context.tr('暂无歌曲'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            track?.author ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: _LyricsView(
              lines: state.lyrics,
              positionMs: state.position.inMilliseconds,
              loading: state.preparing || state.lyricsLoading,
            ),
          ),
        ),
        if (error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              error,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(color: scheme.error),
            ),
          ),
        _ProgressBar(
          position: state.position,
          duration: state.duration,
          buffer: state.buffer,
          onSeek: controller.seek,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 24),
          child: _Controls(state: state),
        ),
      ],
    );
  }
}

/// 当前行高亮 + 自动滚动（等价原生 LazyListState.animateScrollToItem(current - 2)）。
///
/// Flutter 的 ListView 没有 LazyListState，改用每条歌词的 GlobalKey：
/// 把「当前行前两行」滚到视口顶部，避免旧实现里 `index * 44` 的固定行高偏移
/// （歌词会换行/翻译成两行时高度并不固定）。
class _LyricsView extends StatefulWidget {
  const _LyricsView({
    required this.lines,
    required this.positionMs,
    required this.loading,
  });

  final List<LyricLine> lines;
  final int positionMs;
  final bool loading;

  @override
  State<_LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<_LyricsView> {
  final List<GlobalKey> _keys = <GlobalKey>[];
  int _index = -1;

  @override
  void initState() {
    super.initState();
    _syncKeys();
    _index = currentLyricIndex(widget.lines, widget.positionMs);
  }

  @override
  void didUpdateWidget(covariant _LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.lines, widget.lines)) {
      _syncKeys();
      _index = -1;
    }
    final index = currentLyricIndex(widget.lines, widget.positionMs);
    if (index == _index) return;
    _index = index;
    _scrollToActive(index);
  }

  void _syncKeys() {
    if (_keys.length == widget.lines.length) return;
    _keys
      ..clear()
      ..addAll(
        List<GlobalKey>.generate(widget.lines.length, (_) => GlobalKey()),
      );
  }

  void _scrollToActive(int index) {
    if (index < 0 || widget.lines.isEmpty) return;
    final target = index - 2 < 0 ? 0 : index - 2;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || target >= _keys.length) return;
      final targetContext = _keys[target].currentContext;
      if (targetContext == null) return;
      Scrollable.ensureVisible(
        targetContext,
        alignment: 0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (widget.lines.isEmpty) {
      return Center(
        child: Text(
          widget.loading ? context.tr('歌词加载中…') : context.tr('暂无歌词'),
          style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: widget.lines.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final active = index == _index;
        return Text(
          widget.lines[index].text,
          key: _keys[index],
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            height: 1.4,
            color: active ? scheme.primary : scheme.onSurfaceVariant,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          ),
        );
      },
    );
  }
}

/// 进度条：拖动时只改本地值，松手（onChangeEnd）才 seek；已缓冲段画浅色。
class _ProgressBar extends StatefulWidget {
  const _ProgressBar({
    required this.position,
    required this.duration,
    required this.buffer,
    required this.onSeek,
  });

  final Duration position;
  final Duration duration;
  final Duration buffer;
  final ValueChanged<Duration> onSeek;

  @override
  State<_ProgressBar> createState() => _ProgressBarState();
}

class _ProgressBarState extends State<_ProgressBar> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final durationMs = widget.duration.inMilliseconds;
    final enabled = durationMs > 0;
    final value =
        _dragValue ??
        (enabled
            ? (widget.position.inMilliseconds / durationMs).clamp(0.0, 1.0)
            : 0.0);
    final buffered = enabled
        ? (widget.buffer.inMilliseconds / durationMs).clamp(0.0, 1.0)
        : 0.0;
    final shownPosition = _dragValue == null
        ? widget.position
        : Duration(milliseconds: ((_dragValue! * durationMs)).round());
    final timeStyle = theme.textTheme.labelSmall?.copyWith(
      color: scheme.outline,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );

    return Column(
      children: <Widget>[
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            activeTrackColor: scheme.primary,
            inactiveTrackColor: scheme.surfaceContainerHighest,
            secondaryActiveTrackColor: scheme.primary.withValues(alpha: 0.22),
            thumbColor: scheme.primary,
            overlayColor: scheme.primary.withValues(alpha: 0.12),
            trackShape: const RoundedRectSliderTrackShape(),
            thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 6,
              elevation: 0,
              pressedElevation: 0,
            ),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
          ),
          child: Slider(
            value: value.clamp(0.0, 1.0),
            secondaryTrackValue: buffered,
            onChangeStart: enabled
                ? (value) => setState(() => _dragValue = value)
                : null,
            onChanged: enabled
                ? (value) => setState(() => _dragValue = value)
                : null,
            onChangeEnd: enabled
                ? (value) {
                    setState(() => _dragValue = null);
                    widget.onSeek(
                      Duration(milliseconds: (value * durationMs).round()),
                    );
                  }
                : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: <Widget>[
              Text(formatDuration(shownPosition), style: timeStyle),
              const Spacer(),
              Text(formatDuration(widget.duration), style: timeStyle),
            ],
          ),
        ),
      ],
    );
  }
}

class _Controls extends ConsumerWidget {
  const _Controls({required this.state});

  final MusicState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final controller = ref.read(musicControllerProvider.notifier);
    final hasTrack = state.index >= 0;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: <Widget>[
        IconButton(
          tooltip: context.tr(state.mode.label),
          onPressed: controller.cycleMode,
          iconSize: 22,
          visualDensity: VisualDensity.compact,
          icon: Icon(
            switch (state.mode) {
              PlayMode.list => Icons.repeat,
              PlayMode.single => Icons.repeat_one,
              PlayMode.shuffle => Icons.shuffle,
            },
            color: state.mode == PlayMode.list
                ? scheme.onSurfaceVariant
                : scheme.primary,
          ),
        ),
        IconButton(
          tooltip: context.tr('上一首'),
          onPressed: hasTrack ? controller.previous : null,
          iconSize: 32,
          style: IconButton.styleFrom(
            minimumSize: const Size.square(48),
            fixedSize: const Size.square(48),
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(Icons.skip_previous),
        ),
        IconButton.filled(
          tooltip: state.playing ? context.tr('暂停') : context.tr('播放'),
          onPressed: hasTrack ? controller.toggle : null,
          iconSize: 36,
          style: IconButton.styleFrom(
            minimumSize: const Size.square(64),
            fixedSize: const Size.square(64),
            padding: EdgeInsets.zero,
            iconSize: 36,
          ),
          icon: state.preparing
              ? SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: scheme.onPrimary,
                  ),
                )
              : Icon(
                  state.playing ? Icons.pause : Icons.play_arrow,
                  color: scheme.onPrimary,
                ),
        ),
        IconButton(
          tooltip: context.tr('下一首'),
          onPressed: hasTrack ? () => controller.next() : null,
          iconSize: 32,
          style: IconButton.styleFrom(
            minimumSize: const Size.square(48),
            fixedSize: const Size.square(48),
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(Icons.skip_next),
        ),
        _SpeedButton(speed: state.speed, onSelected: controller.setSpeed),
      ],
    );
  }
}

class _SpeedButton extends StatelessWidget {
  const _SpeedButton({required this.speed, required this.onSelected});

  final double speed;
  final ValueChanged<double> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return MenuAnchor(
      menuChildren: <Widget>[
        for (final value in _speedOptions)
          MenuItemButton(
            onPressed: () => onSelected(value),
            child: Text(
              _formatSpeed(value) + (value == 1.0 ? context.tr('（默认）') : ''),
            ),
          ),
      ],
      builder: (context, menu, child) => TextButton(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        style: TextButton.styleFrom(
          minimumSize: const Size(56, 40),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          visualDensity: VisualDensity.compact,
        ),
        child: Text(
          _formatSpeed(speed),
          style: theme.textTheme.labelMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _PlaylistSheet extends ConsumerWidget {
  const _PlaylistSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(musicControllerProvider);

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Text(
              context.tr('播放列表（{count}）', {'count': state.tracks.length}),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: _PlaylistList(
              shrinkWrap: true,
              onSelected: (index) {
                ref.read(musicControllerProvider.notifier).playAt(index);
                Navigator.of(context).pop();
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaylistPane extends ConsumerWidget {
  const _PlaylistPane();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final count = ref.watch(musicControllerProvider).tracks.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Text(
            context.tr('播放列表（{count}）', {'count': count}),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const Expanded(child: _PlaylistList()),
      ],
    );
  }
}

/// 播放列表行：无序号、无封面，标题 bodyLarge（当前曲目 primary）、歌手 bodySmall，
/// 当前项右侧「播放中」，行间 outline α0.12 分隔线（与原生弹层一致）。
class _PlaylistList extends ConsumerWidget {
  const _PlaylistList({this.shrinkWrap = false, this.onSelected});

  final bool shrinkWrap;

  /// 弹层里点歌后要收起；桌面常驻列表不需要。
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final state = ref.watch(musicControllerProvider);
    final controller = ref.read(musicControllerProvider.notifier);

    return ListView.separated(
      shrinkWrap: shrinkWrap,
      padding: EdgeInsets.zero,
      itemCount: state.tracks.length,
      separatorBuilder: (context, index) => Divider(
        height: 1,
        thickness: 1,
        color: scheme.outline.withValues(alpha: 0.12),
      ),
      itemBuilder: (context, index) {
        final track = state.tracks[index];
        final selected = index == state.index;
        return InkWell(
          onTap: () {
            final callback = onSelected;
            if (callback != null) {
              callback(index);
            } else {
              controller.playAt(index);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        track.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: selected ? scheme.primary : scheme.onSurface,
                        ),
                      ),
                      Text(
                        track.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  Text(
                    context.tr('播放中'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
