import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/image_url.dart';
import '../../data/model/user.dart';

class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    this.url,
    this.name,
    this.size = 36,
    this.radius = 999,
  });

  final String? url;
  final String? name;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final picture = resolveImageUrl(url);
    final cacheWidth = (size * MediaQuery.devicePixelRatioOf(context) * 1.25)
        .round();
    final radiusValue = BorderRadius.circular(radius);
    Widget placeholder() {
      final display = name?.trim() ?? '';
      final initial = display.isEmpty ? L10n.tr('匿') : display.substring(0, 1);
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: radiusValue,
        ),
        alignment: Alignment.center,
        child: Text(
          initial,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: scheme.onPrimaryContainer,
            fontSize: size * 0.42,
          ),
        ),
      );
    }

    if (picture == null || picture.isEmpty) {
      return placeholder();
    }
    return ClipRRect(
      borderRadius: radiusValue,
      child: CachedNetworkImage(
        imageUrl: picture,
        width: size,
        height: size,
        fit: BoxFit.cover,
        memCacheWidth: cacheWidth,
        maxWidthDiskCache: cacheWidth,
        fadeInDuration: const Duration(milliseconds: 150),
        placeholder: (context, url) => placeholder(),
        errorWidget: (context, url, error) => placeholder(),
      ),
    );
  }
}

class UserLine extends StatelessWidget {
  const UserLine({
    super.key,
    required this.user,
    this.fallbackName,
    this.subtitle,
    this.trailing,
  });

  final User? user;
  final String? fallbackName;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayName = user?.displayName ?? fallbackName ?? context.tr('匿名');
    return Row(
      children: <Widget>[
        Avatar(url: user?.avatar, name: displayName, size: 38),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.primary,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class TypeBadge extends StatelessWidget {
  const TypeBadge({super.key, required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tone = color ?? scheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: tone),
      ),
    );
  }
}

/// 博主徽章：统一「博主」胶囊（文章评论、随笔评论、留言板共用）。
class AuthorBadge extends StatelessWidget {
  const AuthorBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        context.tr('博主'),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

class RecommendStar extends StatelessWidget {
  const RecommendStar({super.key, this.size = 15});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Icon(Icons.star_rounded, size: size, color: AppTones.recommend);
  }
}
