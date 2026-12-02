import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/platform/link_opener.dart';
import '../../data/model/friend_link.dart';
import '../../data/repo/community_repository.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/user_widgets.dart';

final FutureProvider<List<FriendLink>> friendLinksProvider =
    FutureProvider.autoDispose<List<FriendLink>>(
      (ref) => ref.watch(communityRepositoryProvider).friendLinks(),
    );

/// 友链分类展示名与展示顺序（朋友优先，其次 工具/博客/资源，与 web 友链页一致）
const List<(String, String)> _linkTypes = <(String, String)>[
  ('friend', '朋友'),
  ('tool', '工具'),
  ('blog', '博客'),
  ('resource', '资源'),
];

const double _contentMaxWidth = 860;

class FriendLinksScreen extends ConsumerStatefulWidget {
  const FriendLinksScreen({super.key});

  @override
  ConsumerState<FriendLinksScreen> createState() => _FriendLinksScreenState();
}

class _FriendLinksScreenState extends ConsumerState<FriendLinksScreen> {
  /// 当前筛选类型：null = 全部
  String? _type;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(friendLinksProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('友链')),
        actions: <Widget>[
          TextButton(
            onPressed: () => context.push('/friendlinks/apply'),
            child: Text(context.tr('申请友链')),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          _TypeFilterBar(
            active: _type,
            onSelected: (type) => setState(() => _type = type),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => ref.invalidate(friendLinksProvider),
              child: async.when(
                loading: () => const RowListSkeleton(
                  count: 6,
                  leading: 44,
                  maxWidth: _contentMaxWidth,
                ),
                error: (error, stackTrace) => ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: <Widget>[
                    AppErrorView(
                      message: error.toString(),
                      onRetry: () => ref.invalidate(friendLinksProvider),
                    ),
                  ],
                ),
                data: (links) {
                  final groups = _group(links, _type);
                  if (groups.isEmpty) {
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: <Widget>[
                        AppEmptyView(message: context.tr('暂无友链')),
                      ],
                    );
                  }
                  final children = <Widget>[];
                  for (final (type, label) in _linkTypes) {
                    final group = groups[type];
                    if (group == null || group.isEmpty) continue;
                    children.add(
                      _GroupHeader(
                        label: context.tr(label),
                        count: group.length,
                      ),
                    );
                    for (final link in group) {
                      children.add(_FriendLinkRow(link: link));
                      children.add(
                        const Divider(height: 1, indent: 16, endIndent: 16),
                      );
                    }
                  }
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(top: 6, bottom: 16),
                    children: children,
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 推荐置顶 + 按类型分组（朋友优先，其次 工具/博客/资源）
  Map<String, List<FriendLink>> _group(List<FriendLink> links, String? type) {
    // 保持接口原始顺序，只把推荐项提到前面（避免 sort 不稳定打乱同类型顺序）
    final sorted = <FriendLink>[
      ...links.where((link) => link.recommend),
      ...links.where((link) => !link.recommend),
    ];
    final groups = <String, List<FriendLink>>{};
    for (final link in sorted) {
      if (type != null && link.type != type) continue;
      (groups[link.type] ??= <FriendLink>[]).add(link);
    }
    return groups;
  }
}

class _TypeFilterBar extends StatelessWidget {
  const _TypeFilterBar({required this.active, required this.onSelected});

  final String? active;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final options = <(String?, String)>[
      (null, context.tr('全部')),
      for (final (type, label) in _linkTypes) (type, context.tr(label)),
    ];
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
        itemCount: options.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (type, label) = options[index];
          return FilterChip(
            label: Text(label),
            selected: active == type,
            onSelected: (_) => onSelected(type),
            visualDensity: VisualDensity.compact,
          );
        },
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ContentWidth(
      maxWidth: _contentMaxWidth,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            context.tr('（{count}）', {'count': count}),
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

/// 友链行：头像 44 + 名称（推荐角标）+ 单行描述 + 「前往」
class _FriendLinkRow extends ConsumerWidget {
  const _FriendLinkRow({required this.link});

  final FriendLink link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ContentWidth(
      maxWidth: _contentMaxWidth,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _open(ref),
        child: Row(
          children: <Widget>[
            Avatar(url: link.avatar, name: link.name, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          link.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (link.recommend) ...<Widget>[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const RecommendStar(size: 10),
                              const SizedBox(width: 2),
                              Text(
                                context.tr('推荐'),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (link.description.trim().isNotEmpty)
                    Text(
                      link.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              context.tr('前往'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _open(WidgetRef ref) {
    final raw = link.targetUrl.trim();
    if (raw.isEmpty) return;
    final target = raw.startsWith('http://') || raw.startsWith('https://')
        ? raw
        : 'https://$raw';
    final uri = Uri.tryParse(target);
    if (uri == null) return;
    ref.read(linkOpenerProvider).open(uri);
  }
}
