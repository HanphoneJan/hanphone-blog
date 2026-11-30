import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/link_opener.dart';
import '../../core/utils/markdown.dart';
import '../../data/repo/explore_repository.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/markdown_view.dart';

final docPreviewProvider =
    FutureProvider.autoDispose.family<String, String>((ref, url) async {
  final raw = await ref.watch(docRepositoryProvider).rawText(url);
  return stripFrontmatter(raw);
});

class DocPreviewScreen extends ConsumerStatefulWidget {
  const DocPreviewScreen({
    super.key,
    required this.url,
    required this.title,
    this.docId,
  });

  final String url;
  final String title;
  final String? docId;

  @override
  ConsumerState<DocPreviewScreen> createState() => _DocPreviewScreenState();
}

class _DocPreviewScreenState extends ConsumerState<DocPreviewScreen> {
  @override
  void initState() {
    super.initState();
    final docId = widget.docId;
    if (docId != null && docId.isNotEmpty) {
      ref.read(docRepositoryProvider).reportView(docId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(docPreviewProvider(widget.url));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          IconButton(
            tooltip: '在浏览器打开',
            onPressed: () =>
                ref.read(linkOpenerProvider).open(Uri.parse(widget.url)),
            icon: const Icon(Icons.open_in_new_rounded),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        error: (error, stackTrace) => AppErrorView(
          message: error.toString(),
          onRetry: () => ref.invalidate(docPreviewProvider(widget.url)),
        ),
        data: (text) => SingleChildScrollView(
          child: ContentWidth(
            maxWidth: 860,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: text.trim().isEmpty
                ? const Text('文件内容为空')
                : MarkdownView(data: text),
          ),
        ),
      ),
    );
  }
}
