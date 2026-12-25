import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'content_width.dart';

/// 全局骨架屏呼吸动画宿主：所有 SkeletonBox 共用一个 1200ms 控制器，
/// 页面离开/骨架消失后自动停表（不在每块骨架上各开一个 Ticker）。
class SkeletonPulseScope extends StatefulWidget {
  const SkeletonPulseScope({super.key, required this.child});

  final Widget child;

  @override
  State<SkeletonPulseScope> createState() => _SkeletonPulseScopeState();
}

class _SkeletonPulseScopeState extends State<SkeletonPulseScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  int _active = 0;

  void _acquire() {
    _active++;
    if (!_controller.isAnimating) _controller.repeat();
  }

  void _release() {
    if (_active > 0) _active--;
    if (_active == 0) _controller.stop();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SkeletonPulseInherited(
      controller: _controller,
      acquire: _acquire,
      release: _release,
      child: widget.child,
    );
  }
}

class _SkeletonPulseInherited extends InheritedWidget {
  const _SkeletonPulseInherited({
    required this.controller,
    required this.acquire,
    required this.release,
    required super.child,
  });

  final AnimationController controller;
  final VoidCallback acquire;
  final VoidCallback release;

  static _SkeletonPulseInherited? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<_SkeletonPulseInherited>();
  }

  @override
  bool updateShouldNotify(_SkeletonPulseInherited oldWidget) =>
      oldWidget.controller != controller ||
      oldWidget.acquire != acquire ||
      oldWidget.release != release;
}

class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    required this.height,
    this.width,
    this.radius = 6,
  });

  final double height;
  final double? width;
  final double radius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox> {
  _SkeletonPulseInherited? _pulse;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final pulse = _SkeletonPulseInherited.maybeOf(context);
    if (identical(pulse, _pulse)) return;
    _pulse?.release();
    _pulse = pulse;
    _pulse?.acquire();
  }

  @override
  void dispose() {
    _pulse?.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget box(double alpha) => Container(
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: alpha),
        borderRadius: BorderRadius.circular(widget.radius),
      ),
    );
    final controller = _pulse?.controller;
    if (controller == null) return box(0.65);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final wave = 0.5 - 0.5 * math.cos(controller.value * 2 * math.pi);
        return box(0.45 + 0.4 * wave);
      },
    );
  }
}

class ArticleSkeleton extends StatelessWidget {
  const ArticleSkeleton({super.key, this.count = 3});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: <Widget>[
        for (var index = 0; index < count; index++)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: SkeletonBox(height: double.infinity, radius: 0),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      FractionallySizedBox(
                        widthFactor: 0.85,
                        child: SkeletonBox(height: 17, radius: 4),
                      ),
                      const SizedBox(height: 8),
                      FractionallySizedBox(
                        widthFactor: 0.55,
                        child: SkeletonBox(height: 17, radius: 4),
                      ),
                      const SizedBox(height: 10),
                      FractionallySizedBox(
                        widthFactor: 0.92,
                        child: SkeletonBox(height: 12, radius: 4),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          SkeletonBox(width: 52, height: 18, radius: 50),
                          const Spacer(),
                          SkeletonBox(width: 76, height: 11, radius: 4),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 通用行列表骨架：头像 / 两到三行文字 / 右侧时间或操作占位。
///
/// 页面用同一个 [maxWidth]（通知 820、消息 820、友链 860…）包裹，
/// 保证加载前后列表的左右位置一致。
class RowListSkeleton extends StatelessWidget {
  const RowListSkeleton({
    super.key,
    this.count = 6,
    this.leading = 40,
    this.leadingRadius,
    this.maxWidth,
    this.contentPadding = 16,
    this.verticalPadding = 12,
    this.lineCount = 2,
    this.trailingWidth,
    this.showDividers = false,
    this.outerPadding = EdgeInsets.zero,
  });

  final int count;
  final double? leading;
  final double? leadingRadius;
  final double? maxWidth;
  final double contentPadding;
  final double verticalPadding;
  final int lineCount;
  final double? trailingWidth;
  final bool showDividers;
  final EdgeInsetsGeometry outerPadding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rows = <Widget>[];
    for (var index = 0; index < count; index++) {
      rows.add(
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: contentPadding,
            vertical: verticalPadding,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (leading != null) ...<Widget>[
                SkeletonBox(
                  width: leading!,
                  height: leading!,
                  radius: leadingRadius ?? leading! / 2,
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    FractionallySizedBox(
                      widthFactor: lineCount >= 3 ? 0.5 : 0.45,
                      child: const SkeletonBox(height: 14, radius: 4),
                    ),
                    for (var line = 1; line < lineCount; line++) ...<Widget>[
                      const SizedBox(height: 7),
                      FractionallySizedBox(
                        widthFactor: line == 1 ? 0.78 : 0.62,
                        child: const SkeletonBox(height: 12, radius: 4),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailingWidth != null) ...<Widget>[
                const SizedBox(width: 12),
                SkeletonBox(width: trailingWidth!, height: 11, radius: 4),
              ],
            ],
          ),
        ),
      );
      if (showDividers && index < count - 1) {
        rows.add(
          Divider(
            height: 1,
            thickness: 1,
            color: scheme.outline.withValues(alpha: 0.1),
          ),
        );
      }
    }

    final content = Column(children: rows);
    if (maxWidth == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: outerPadding,
        children: rows,
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: outerPadding,
      children: <Widget>[
        ContentWidth(
          maxWidth: maxWidth!,
          padding: EdgeInsets.zero,
          child: content,
        ),
      ],
    );
  }
}
