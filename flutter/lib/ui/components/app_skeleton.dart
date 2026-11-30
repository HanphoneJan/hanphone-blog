import 'package:material_ui/material_ui.dart';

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
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class ArticleSkeleton extends StatelessWidget {
  const ArticleSkeleton({super.key, this.count = 4});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: <Widget>[
        for (var index = 0; index < count; index++)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      SkeletonBox(height: 16),
                      SizedBox(height: 10),
                      SkeletonBox(height: 12),
                      SizedBox(height: 6),
                      FractionallySizedBox(
                        widthFactor: 0.6,
                        child: SkeletonBox(height: 12),
                      ),
                      SizedBox(height: 14),
                      FractionallySizedBox(
                        widthFactor: 0.35,
                        child: SkeletonBox(height: 10),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                SkeletonBox(width: 104, height: 78, radius: 8),
              ],
            ),
          ),
      ],
    );
  }
}
