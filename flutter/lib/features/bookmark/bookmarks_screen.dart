import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/platform/link_opener.dart';
import '../../core/utils/format.dart';
import '../../data/model/bookmark.dart';
import '../../data/repo/account_repository.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/remote_image.dart';
import '../../ui/components/user_widgets.dart';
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

  Future<void> _remove(BookmarkItem item) async {
    try {
      await ref.read(bookmarkStoreProvider.notifier).toggle(item.type, item.key);
      ref.invalidate(bookmarkListProvider);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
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
      ref.read(linkOpenerProvider).open(Uri.parse(url));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider);
    final loggedIn = session?.user != null;
    final async = ref.watch(bookmarkListProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('我的收藏'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const <Widget>[
            Tab(text: '博客'),
            Tab(text: '随笔'),
            Tab(text: '文档'),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新',
            onPressed: () {
              ref.invalidate(bookmarkListProvider);
              ref.read(bookmarkStoreProvider.notifier).refresh();
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: !loggedIn
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(Icons.bookmark_border_rounded, size: 42),
                  const SizedBox(height: 10),
                  const Text('登录后查看收藏'),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () => context.push('/login'),
                    child: const Text('去登录'),
                  ),
                ],
              ),
            )
          : async.when(
              loading: () => const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              error: (error, stackTrace) => AppErrorView(
                message: error.toString(),
                onRetry: () => ref.invalidate(bookmarkListProvider),
              ),
              data: (items) => TabBarView(
                controller: _tabs,
                children: <Widget>[
                  _BookmarkTab(
                    items: items.where((item) => item.type == 'BLOG').toList(),
                    onOpen: _open,
                    onRemove: _remove,
                  ),
                  _BookmarkTab(
                    items: items.where((item) => item.type == 'ESSAY').toList(),
                    onOpen: _open,
                    onRemove: _remove,
                  ),
                  _BookmarkTab(
                    items: items.where((item) => item.type == 'DOC').toList(),
                    onOpen: _open,
                    onRemove: _remove,
                  ),
                ],
              ),
            ),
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
      return const AppEmptyView(message: '这个分类还没有收藏');
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: items.length,
      separatorBuilder: (context, index) =>
          const Divider(height: 1, indent: 16, endIndent: 16),
      itemBuilder: (context, index) {
        final item = items[index];
        return ContentWidth(
          maxWidth: 860,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: _BookmarkTile(
            item: item,
            onTap: () => onOpen(item),
            onRemove: () => onRemove(item),
          ),
        );
      },
    );
  }
}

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
    final cover = item.cover;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: <Widget>[
            if (cover != null && cover.isNotEmpty) ...<Widget>[
              RemoteImage(url: cover, width: 64, height: 48, borderRadius: 8),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      TypeBadge(label: item.typeLabel),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (item.subtitle != null && item.subtitle!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      item.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 3),
                  Text(
                    formatDate(item.createdAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '取消收藏',
              onPressed: onRemove,
              icon: Icon(
                Icons.bookmark_remove_outlined,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
