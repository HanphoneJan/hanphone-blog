import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config.dart';
import '../../../core/platform/link_opener.dart';
import '../../../core/theme/app_theme.dart';

/// 首页宫格入口。未实现的入口明确提示，不留死路；站内页面优先系统浏览器。
class HomeEntryGrid extends ConsumerWidget {
  const HomeEntryGrid({super.key, required this.columns});

  final int columns;

  static const List<_Entry> _entries = <_Entry>[
    _Entry(label: '热点', icon: Icons.local_fire_department_outlined, route: '/hot'),
    _Entry(label: '项目', icon: Icons.folder_open_outlined, route: '/projects'),
    _Entry(label: '文库', icon: Icons.menu_book_outlined, route: '/docs'),
    _Entry(label: '音乐库', icon: Icons.music_note_outlined, route: '/music'),
    _Entry(label: '照片墙', icon: Icons.photo_library_outlined, external: true),
    _Entry(label: '留言板', icon: Icons.chat_bubble_outline_rounded, route: '/messages'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final safeColumns = columns <= 0 ? 1 : columns;
        final itemWidth =
            (constraints.maxWidth - spacing * (safeColumns - 1)) / safeColumns;
        return Wrap(
          spacing: spacing,
          runSpacing: 12,
          children: <Widget>[
            for (final entry in _entries)
              SizedBox(
                width: itemWidth,
                child: _EntryTile(
                  entry: entry,
                  onTap: () => _handleTap(context, ref, entry),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _handleTap(
    BuildContext context,
    WidgetRef ref,
    _Entry entry,
  ) async {
    final route = entry.route;
    if (route != null) {
      context.push(route);
      return;
    }
    if (entry.external) {
      final ok = await ref
          .read(linkOpenerProvider)
          .open(Uri.parse('${AppConfig.siteBase}/atlas/'));
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('无法打开浏览器')),
        );
      }
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('「${entry.label}」将在后续里程碑上线'),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _Entry {
  const _Entry({
    required this.label,
    required this.icon,
    this.route,
    this.external = false,
  });

  final String label;
  final IconData icon;
  final String? route;
  final bool external;
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.onTap});

  final _Entry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTones.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                entry.icon,
                size: 22,
                color: AppTones.primary,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              entry.label,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
