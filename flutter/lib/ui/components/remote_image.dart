import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/image_url.dart';

/// 网络图片：内存 + 磁盘缓存（对齐原生 Coil ImageCaches）、180ms 淡入、
/// 按显示宽度解码（避免大封面整张解码掉帧）；占位/失败都是静态块，不逐图转圈。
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
    final resolved = resolveImageUrl(url) ?? '';
    if (resolved.isEmpty) {
      return _Placeholder(
        width: width,
        height: height,
        radius: radius,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final logicalWidth = _logicalWidth(context, constraints);
        final decodeWidth = logicalWidth == null
            ? null
            : (logicalWidth * dpr).round();
        return ClipRRect(
          borderRadius: radius,
          child: CachedNetworkImage(
            imageUrl: resolved,
            width: width,
            height: height,
            fit: fit,
            fadeInDuration: const Duration(milliseconds: 180),
            fadeOutDuration: const Duration(milliseconds: 120),
            memCacheWidth: decodeWidth,
            maxWidthDiskCache: decodeWidth,
            placeholder: (context, url) => _Placeholder(
              width: width,
              height: height,
              radius: radius,
            ),
            errorWidget: (context, url, error) => _Placeholder(
              width: width,
              height: height,
              radius: radius,
              showIcon: true,
            ),
          ),
        );
      },
    );
  }

  /// 优先取显式宽度；height 铺满的卡片（width: infinity）用父约束宽度；
  /// 都拿不到时退回屏幕宽度，保证不会整张原图解码。
  double? _logicalWidth(BuildContext context, BoxConstraints constraints) {
    final explicit = width;
    if (explicit != null && explicit.isFinite && explicit > 0) return explicit;
    if (constraints.hasBoundedWidth &&
        constraints.maxWidth.isFinite &&
        constraints.maxWidth > 0) {
      return constraints.maxWidth;
    }
    final screen = MediaQuery.sizeOf(context).width;
    return screen.isFinite && screen > 0 ? screen : null;
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({
    this.width,
    this.height,
    required this.radius,
    this.showIcon = false,
  });

  final double? width;
  final double? height;
  final BorderRadius radius;
  final bool showIcon;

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
      child: showIcon
          ? Icon(
              Icons.image_outlined,
              size: 20,
              color: scheme.onSurfaceVariant,
            )
          : null,
    );
  }
}
