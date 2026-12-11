import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config.dart';
import '../../../core/i18n/l10n.dart';
import '../../../core/platform/link_opener.dart';

/// 首页宫格入口：与原生 `HomeEntryGrid` 一致（图标圆形底、3 列、卡片承载）。
class HomeEntryGrid extends ConsumerWidget {
  const HomeEntryGrid({super.key, required this.columns});

  final int columns;

  static const List<_Entry> _entries = <_Entry>[
    _Entry(label: '热点', icon: Icons.local_fire_department_outlined, route: '/hot'),
    _Entry(label: '项目', icon: Icons.build_outlined, route: '/projects'),
    _Entry(label: '文库', icon: Icons.format_list_bulleted_outlined, route: '/docs'),
    _Entry(label: '音乐库', icon: Icons.library_music_outlined, route: '/music'),
    _Entry(label: '照片墙', icon: Icons.photo_library_outlined, external: true),
    _Entry(label: '留言板', icon: Icons.email_outlined, route: '/messages'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final safeColumns = columns <= 0 ? 1 : columns;
    final rows = <List<_Entry>>[
      for (var i = 0; i < _entries.length; i += safeColumns)
        _entries.sublist(
          i,
          i + safeColumns > _entries.length ? _entries.length : i + safeColumns,
        ),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: <Widget>[
            for (final row in rows)
              Row(
                children: <Widget>[
                  for (final entry in row)
                    Expanded(
                      child: _EntryTile(
                        entry: entry,
                        onTap: () => _handleTap(context, ref, entry),
                      ),
                    ),
                  for (var i = row.length; i < safeColumns; i++) const Spacer(),
                ],
              ),
          ],
        ),
      ),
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.tr('无法打开浏览器'))));
      }
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.tr('「{label}」将在后续里程碑上线', {'label': context.tr(entry.label)}),
        ),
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
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          children: <Widget>[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                entry.icon,
                size: 20,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.tr(entry.label),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium,
            ),
          ],
        ),
      ),
    );
  }
}
