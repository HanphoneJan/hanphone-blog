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
  const MarkdownView({super.key, required this.data, this.compact = false});

  final String data;

  /// 弹窗里的紧凑排版：字号整体降一档、不放大标题，正文 14/22
  final bool compact;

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

    final bodySize = compact ? 14.0 : 16.0;
    final bodyHeight = compact ? 22.0 : 27.0;

    return GptMarkdownTheme(
      gptThemeData: markdownTheme.copyWith(
        h1: heading(compact ? 20 : 26, compact ? 28 : 36, FontWeight.bold),
        h2: heading(compact ? 17 : 22, compact ? 24 : 31, FontWeight.w600),
        h3: heading(compact ? 16 : 19, compact ? 23 : 27, FontWeight.w600),
        h4: heading(compact ? 15 : 17, compact ? 22 : 24, FontWeight.w600),
        h5: heading(compact ? 14 : 16, compact ? 21 : 23, FontWeight.w600),
        h6: heading(compact ? 14 : 15, compact ? 21 : 22, FontWeight.w600),
        linkColor: scheme.primary,
        autoAddDividerLineAfterH1: false,
      ),
      child: SelectionArea(
        child: GptMarkdown(
          data,
          isStreaming: false,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontSize: bodySize,
            height: bodyHeight / bodySize,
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
