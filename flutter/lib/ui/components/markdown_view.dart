import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/link_opener.dart';
import 'remote_image.dart';

/// 统一的 Markdown 渲染（文章正文 / 随笔正文 / 文库 MD 预览）。
///
/// 使用依赖 `material_ui` 的 gpt_markdown；Flutter 3.50 起 Material 已移出
/// framework，`flutter_markdown` 系列依赖旧的 `package:flutter/material.dart`，
/// 与本项目的 ThemeData 类型不兼容。
///
/// 排版对齐原生 `ui/Markdown.kt`：正文 16sp / 行高 27sp，h1–h6 显式字号。
class MarkdownView extends ConsumerWidget {
  const MarkdownView({super.key, required this.data});

  final String data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final markdownTheme = GptMarkdownTheme.of(context);

    TextStyle heading(double size, double lineHeight, FontWeight weight) {
      return TextStyle(
        fontSize: size,
        height: lineHeight / size,
        fontWeight: weight,
        color: scheme.onSurface,
      );
    }

    return GptMarkdownTheme(
      gptThemeData: markdownTheme.copyWith(
        h1: heading(26, 36, FontWeight.bold),
        h2: heading(22, 31, FontWeight.w600),
        h3: heading(19, 27, FontWeight.w600),
        h4: heading(17, 24, FontWeight.w600),
        h5: heading(16, 23, FontWeight.w600),
        h6: heading(15, 22, FontWeight.w600),
        linkColor: scheme.primary,
        autoAddDividerLineAfterH1: false,
      ),
      child: SelectionArea(
        child: GptMarkdown(
          data,
          isStreaming: false,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontSize: 16,
            height: 27 / 16,
            color: scheme.onSurface,
          ),
          onLinkTap: (url, title) {
            if (url.isEmpty) return;
            final uri = Uri.tryParse(url);
            if (uri == null) return;
            ref.read(linkOpenerProvider).open(uri);
          },
          imageBuilder: (context, imageUrl, width, height) {
            // RemoteImage 内部统一走 resolveImageUrl（含 &amp; 解码与相对路径补全）。
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: RemoteImage(
                url: imageUrl,
                fit: BoxFit.fitWidth,
                borderRadius: 8,
              ),
            );
          },
        ),
      ),
    );
  }
}
