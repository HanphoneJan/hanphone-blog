import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/i18n/l10n.dart';
import '../../core/platform/link_opener.dart';
import '../../core/utils/url.dart';
import '../../data/model/bookmark.dart';
import '../../data/repo/account_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import 'bookmark_store.dart';

final FutureProvider<List<BookmarkItem>> bookmarkListProvider =
    FutureProvider.autoDispose<List<BookmarkItem>>((ref) {
      final session = ref.watch(authControllerProvider);
      if (session?.user == null) {
        return Future<List<BookmarkItem>>.value(const <BookmarkItem>[]);
      }
      return ref.watch(accountRepositoryProvider).bookmarks();
    });

class BookmarksScreen extends ConsumerStatefulWidget {
  const BookmarksScreen({super.key});

  @override
  ConsumerState<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends ConsumerState<BookmarksScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(bookmarkListProvider);
    await ref.read(bookmarkListProvider.future);
  }

  Future<void> _remove(BookmarkItem item) async {
    try {
      await ref
          .read(bookmarkStoreProvider.notifier)
          .toggle(item.type, item.key);
      ref.invalidate(bookmarkListProvider);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  void _open(BookmarkItem item) {
    if (item.type == 'BLOG') {
      context.push('/blog/${item.key}');
      return;
    }
    if (item.type == 'ESSAY') {
      context.push('/essays/${item.key}');
      return;
    }
    final url = item.url;
    if (url != null && url.isNotEmpty) {
      ref.read(linkOpenerProvider).open(Uri.parse(normalizeHttpUrl(url)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider);
    final loggedIn = session?.user != null;
    final async = ref.watch(bookmarkListProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('我的收藏')),
        // 对齐原生：未登录不显示分类 Tab。
        bottom: loggedIn
            ? TabBar(
                controller: _tabs,
                tabs: <Widget>[
                  Tab(text: context.tr('博客')),
                  Tab(text: context.tr('随笔')),
                  Tab(text: context.tr('文档')),
                ],
              )
            : null,
      ),
      body: !loggedIn
          ? _LoginPrompt(onLogin: () => context.push('/login'))
          : RefreshIndicator(onRefresh: _refresh, child: _buildBody(async)),
    );
  }

  Widget _buildBody(AsyncValue<List<BookmarkItem>> async) {
    final items = async.value;
    if (items == null && async.isLoading && !async.hasError) {
      return const _BookmarkSkeleton();
    }
    if (items == null && async.hasError) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          AppErrorView(
            message: async.error?.toString() ?? L10n.tr('加载失败'),
            onRetry: () => ref.invalidate(bookmarkListProvider),
          ),
        ],
      );
    }
    final all = items ?? const <BookmarkItem>[];
    return TabBarView(
      controller: _tabs,
      children: <Widget>[
        _BookmarkTab(
          items: all.where((item) => item.type == 'BLOG').toList(),
          onOpen: _open,
          onRemove: _remove,
        ),
        _BookmarkTab(
          items: all.where((item) => item.type == 'ESSAY').toList(),
          onOpen: _open,
          onRemove: _remove,
        ),
        _BookmarkTab(
          items: all.where((item) => item.type == 'DOC').toList(),
          onOpen: _open,
          onRemove: _remove,
        ),
      ],
    );
  }
}

class _BookmarkTab extends StatelessWidget {
  const _BookmarkTab({
    required this.items,
    required this.onOpen,
    required this.onRemove,
  });

  final List<BookmarkItem> items;
  final ValueChanged<BookmarkItem> onOpen;
  final ValueChanged<BookmarkItem> onRemove;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: <Widget>[
            SizedBox(
              height: constraints.maxHeight,
              child: Center(child: AppEmptyView(message: L10n.tr('还没有收藏'))),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return ContentWidth(
          maxWidth: 860,
          padding: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _BookmarkTile(
                item: item,
                onTap: () => onOpen(item),
                onRemove: () => onRemove(item),
              ),
              Divider(
                height: 1,
                thickness: 1,
                color: Theme.of(context).colorScheme.outline
                    .withValues(alpha: 0.1),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 收藏条目：类型徽标 + 标题/副标题 + 取消收藏（右侧固定 40dp 点击区）。
class _BookmarkTile extends StatelessWidget {
  const _BookmarkTile({
    required this.item,
    required this.onTap,
    required this.onRemove,
  });

  final BookmarkItem item;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final subtitle = item.subtitle?.trim() ?? '';
    final title = item.title.trim();
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(left: 16, right: 4, top: 10, bottom: 10),
        child: Row(
          children: <Widget>[
            _BookmarkTypeBadge(type: item.type),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title.isEmpty ? context.tr('（无标题）') : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: context.tr('取消收藏'),
              onPressed: onRemove,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              iconSize: 22,
              icon: Icon(Icons.bookmark_border, color: scheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

/// 34×34 圆角 6 的类型徽标：博客 primary / 随笔 tertiary / 文档 secondary。
class _BookmarkTypeBadge extends StatelessWidget {
  const _BookmarkTypeBadge({required this.type});

  final String type;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (String label, Color tone) = switch (type.toUpperCase()) {
      'ESSAY' => (context.tr('随笔'), scheme.tertiary),
      'DOC' => (context.tr('文档'), scheme.secondary),
      _ => (context.tr('博客'), scheme.primary),
    };
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: theme.textTheme.labelMedium?.copyWith(
          color: tone,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _LoginPrompt extends StatelessWidget {
  const _LoginPrompt({required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(context.tr('请先登录'), style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              context.tr('登录后可收藏博客、随笔与文档'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onLogin, child: Text(context.tr('去登录'))),
          ],
        ),
      ),
    );
  }
}

/// 收藏列表骨架：类型徽标 + 标题/副标题 + 右侧收藏图标。
class _BookmarkSkeleton extends StatelessWidget {
  const _BookmarkSkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 4),
      children: <Widget>[
        for (var index = 0; index < 6; index++)
          ContentWidth(
            maxWidth: 860,
            padding: EdgeInsets.zero,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(
                    left: 16,
                    right: 4,
                    top: 10,
                    bottom: 10,
                  ),
                  child: Row(
                    children: <Widget>[
                      const SkeletonBox(width: 46, height: 20, radius: 6),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            FractionallySizedBox(
                              widthFactor: 0.55,
                              child: SkeletonBox(height: 16, radius: 4),
                            ),
                            SizedBox(height: 5),
                            FractionallySizedBox(
                              widthFactor: 0.35,
                              child: SkeletonBox(height: 11, radius: 4),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const SkeletonBox(width: 22, height: 22, radius: 4),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: scheme.outline.withValues(alpha: 0.1),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
