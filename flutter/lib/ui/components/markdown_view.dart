import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/link_opener.dart';
import 'remote_image.dart';

/// 统一的 Markdown 渲染（文章正文 / 文库 MD 预览）。
///
/// 使用依赖 `material_ui` 的 gpt_markdown；Flutter 3.50 起 Material 已移出
/// framework，`flutter_markdown` 系列依赖旧的 `package:flutter/material.dart`，
/// 与本项目的 ThemeData 类型不兼容。
class MarkdownView extends ConsumerWidget {
  const MarkdownView({super.key, required this.data});

  final String data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return SelectionArea(
      child: GptMarkdown(
        data,
        isStreaming: false,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontSize: 15,
          height: 1.85,
          color: theme.colorScheme.onSurface,
        ),
        onLinkTap: (url, title) {
          if (url.isEmpty) return;
          final uri = Uri.tryParse(url);
          if (uri == null) return;
          ref.read(linkOpenerProvider).open(uri);
        },
        imageBuilder: (context, imageUrl, width, height) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: RemoteImage(
              url: imageUrl,
              width: width,
              height: height,
              fit: BoxFit.contain,
              borderRadius: 8,
            ),
          );
        },
      ),
    );
  }
}
