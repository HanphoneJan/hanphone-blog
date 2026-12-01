import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/model/user.dart';

class Avatar extends StatelessWidget {
  const Avatar({super.key, this.url, this.size = 36, this.radius = 999});

  final String? url;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final picture = url;
    final cacheWidth =
        (size * MediaQuery.devicePixelRatioOf(context) * 1.25).round();
    final radiusValue = BorderRadius.circular(radius);
    if (picture == null || picture.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.12),
          borderRadius: radiusValue,
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.person_rounded,
          size: size * 0.55,
          color: scheme.primary,
        ),
      );
    }
    return ClipRRect(
      borderRadius: radiusValue,
      child: Image.network(
        picture,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: cacheWidth,
        errorBuilder: (context, error, stackTrace) => Container(
          width: size,
          height: size,
          color: scheme.surfaceContainerHighest,
          alignment: Alignment.center,
          child: Icon(
            Icons.person_rounded,
            size: size * 0.55,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class UserLine extends StatelessWidget {
  const UserLine({
    super.key,
    required this.user,
    this.fallbackName = '匿名',
    this.subtitle,
    this.trailing,
  });

  final User? user;
  final String fallbackName;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final displayName = user?.displayName ?? fallbackName;
    return Row(
      children: <Widget>[
        Avatar(url: user?.avatar, size: 38),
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

class RecommendStar extends StatelessWidget {
  const RecommendStar({super.key, this.size = 15});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Icon(Icons.star_rounded, size: size, color: AppTones.recommend);
  }
}
