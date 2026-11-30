import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/link_opener.dart';
import '../../data/model/friend_link.dart';
import '../../data/repo/community_repository.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/user_widgets.dart';

final FutureProvider<List<FriendLink>> friendLinksProvider =
    FutureProvider.autoDispose<List<FriendLink>>(
  (ref) => ref.watch(communityRepositoryProvider).friendLinks(),
);

class FriendLinksScreen extends ConsumerWidget {
  const FriendLinksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(friendLinksProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('友链'),
        actions: <Widget>[
          TextButton(
            onPressed: () => context.push('/friendlinks/apply'),
            child: const Text('申请友链'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(friendLinksProvider),
        child: async.when(
          loading: () => const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (error, stackTrace) => ListView(
            children: <Widget>[
              AppErrorView(
                message: error.toString(),
                onRetry: () => ref.invalidate(friendLinksProvider),
              ),
            ],
          ),
          data: (links) {
            if (links.isEmpty) {
              return ListView(
                children: const <Widget>[
                  AppEmptyView(message: '还没有友链'),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: links.length,
              separatorBuilder: (context, index) =>
                  const Divider(height: 1, indent: 16, endIndent: 16),
              itemBuilder: (context, index) {
                final link = links[index];
                return ContentWidth(
                  maxWidth: 860,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      if (link.targetUrl.isEmpty) return;
                      ref
                          .read(linkOpenerProvider)
                          .open(Uri.parse(link.targetUrl));
                    },
                    child: Row(
                      children: <Widget>[
                        Avatar(url: link.avatar, size: 44, radius: 10),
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
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  if (link.recommend) ...<Widget>[
                                    const SizedBox(width: 5),
                                    const RecommendStar(size: 14),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                link.description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                      height: 1.45,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.open_in_new_rounded,
                          size: 16,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
