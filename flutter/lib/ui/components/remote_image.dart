import 'package:material_ui/material_ui.dart';

import '../../core/utils/image_url.dart';

class RemoteImage extends StatelessWidget {
  const RemoteImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 8,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final resolved = resolveImageUrl(url) ?? '';
    if (resolved.isEmpty) {
      return _Placeholder(width: width, height: height, radius: radius);
    }
    final targetWidth = width != null && width!.isFinite ? width : null;
    return ClipRRect(
      borderRadius: radius,
      child: Image.network(
        resolved,
        width: width,
        height: height,
        fit: fit,
        cacheWidth: targetWidth == null ? null : (targetWidth * dpr).round(),
        errorBuilder: (context, error, stackTrace) =>
            _Placeholder(width: width, height: height, radius: radius),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return _Placeholder(
            width: width,
            height: height,
            radius: radius,
            loading: true,
          );
        },
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    this.width,
    this.height,
    required this.radius,
    this.loading = false,
  });

  final double? width;
  final double? height;
  final BorderRadius radius;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: radius,
      ),
      alignment: Alignment.center,
      child: loading
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 1.6,
                color: scheme.onSurfaceVariant,
              ),
            )
          : Icon(
              Icons.image_outlined,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
    );
  }
}
