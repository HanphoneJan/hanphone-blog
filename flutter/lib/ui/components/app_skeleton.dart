import 'package:material_ui/material_ui.dart';

import 'content_width.dart';

class SkeletonBox extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest
            .withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(radius),
      ),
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
