import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';

/// 列表底部状态：对齐原生 `ListFooter`（加载中转圈 / 到底文案）。
class ListFooter extends StatelessWidget {
  const ListFooter({
    super.key,
    required this.loadingMore,
    required this.hasMore,
    this.showText = true,
  });

  final bool loadingMore;
  final bool hasMore;
  final bool showText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Center(
        child: loadingMore
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : showText && !hasMore
            ? Text(
                context.tr('— 已到底啦 —'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}
