import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/utils/markdown.dart';
import '../../data/repo/explore_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/markdown_view.dart';

/// 预览缓存键：`tick` 递增用于下拉刷新时跳过 24h 磁盘缓存。
typedef DocPreviewKey = ({String url, int tick});

final docPreviewProvider = FutureProvider.autoDispose
    .family<String, DocPreviewKey>((ref, key) async {
      final raw = await ref
          .watch(docRepositoryProvider)
          .rawText(key.url, force: key.tick > 0);
      return stripFrontmatter(raw);
    });

/// 文库 MD 预览：站内渲染 Markdown，正文 16dp 边距、12dp 纵向留白。
class DocPreviewScreen extends ConsumerStatefulWidget {
  const DocPreviewScreen({
    super.key,
    required this.url,
    required this.title,
    this.docId,
  });

  final String url;
  final String title;

  /// 仅保留路由参数；浏览量由文库列表统一上报，避免重复计数。
  final String? docId;

  @override
  ConsumerState<DocPreviewScreen> createState() => _DocPreviewScreenState();
}

class _DocPreviewScreenState extends ConsumerState<DocPreviewScreen> {
  int _tick = 0;

  DocPreviewKey get _key => (url: widget.url, tick: _tick);

  Future<void> _refresh() async {
    setState(() => _tick++);
    try {
      await ref.read(docPreviewProvider(_key).future);
    } catch (_) {
      // 错误态由 provider 负责展示。
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(docPreviewProvider(_key));
    return Scaffold(
      // 正文页：白底
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        title: Text(
          widget.title.isEmpty ? context.tr('文档') : widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: <Widget>[
            ContentWidth(
              maxWidth: 860,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: async.when(
                loading: () => const _PreviewSkeleton(),
                error: (error, stackTrace) => AppErrorView(
                  message: error.toString(),
                  onRetry: () => setState(() => _tick++),
                ),
                data: (text) => text.trim().isEmpty
                    ? Text(
                        context.tr('暂无内容'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      )
                    : MarkdownView(data: text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewSkeleton extends StatelessWidget {
  const _PreviewSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const <Widget>[
        SkeletonBox(height: 20, radius: 4),
        SizedBox(height: 14),
        SkeletonBox(height: 13, radius: 4),
        SizedBox(height: 8),
        SkeletonBox(height: 13, radius: 4),
        SizedBox(height: 8),
        FractionallySizedBox(
          widthFactor: 0.7,
          child: SkeletonBox(height: 13, radius: 4),
        ),
        SizedBox(height: 20),
        SkeletonBox(height: 13, radius: 4),
        SizedBox(height: 8),
        SkeletonBox(height: 13, radius: 4),
        SizedBox(height: 8),
        SkeletonBox(height: 13, radius: 4),
        SizedBox(height: 8),
        FractionallySizedBox(
          widthFactor: 0.55,
          child: SkeletonBox(height: 13, radius: 4),
        ),
      ],
    );
  }
}
