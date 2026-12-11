import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';

/// 底部评论输入条：对齐原生 `CommentInputBar`。
///
/// 细分割线 + 背景色；左侧 leading（如点赞）、胶囊输入框、40dp 发送按钮、右侧 trailing
/// （收藏/分享）。回复时在输入框上方显示「回复 @昵称」。
class CommentInputBar extends StatelessWidget {
  const CommentInputBar({
    super.key,
    required this.controller,
    required this.onSend,
    required this.placeholder,
    this.replyName,
    this.onCancelReply,
    this.leading,
    this.trailing,
    this.autoFocus = false,
    this.bottomSafe = false,
  });

  final TextEditingController controller;
  final VoidCallback onSend;
  final String placeholder;
  final String? replyName;
  final VoidCallback? onCancelReply;
  final Widget? leading;
  final Widget? trailing;
  final bool autoFocus;
  final bool bottomSafe;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bottomInset = bottomSafe ? MediaQuery.paddingOf(context).bottom : 0.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Divider(color: scheme.outline.withValues(alpha: 0.15)),
        ColoredBox(
          // 详情页是白底，操作条也跟着白，不要压一条灰带
          color: scheme.surface,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (replyName != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 16, top: 2, right: 4),
                    child: Row(
                      children: <Widget>[
                        Text(
                          context.tr('回复 @{name}', {'name': replyName}),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          onPressed: onCancelReply,
                          tooltip: context.tr('取消回复'),
                          iconSize: 16,
                          constraints: const BoxConstraints.tightFor(
                            width: 28,
                            height: 28,
                          ),
                          padding: EdgeInsets.zero,
                          icon: Icon(Icons.close_outlined, color: scheme.outline),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Row(
                    children: <Widget>[
                      ?leading,
                      const SizedBox(width: 4),
                      Expanded(
                        child: TextField(
                          controller: controller,
                          autofocus: autoFocus,
                          minLines: 1,
                          maxLines: 1,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => onSend(),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurface,
                          ),
                          decoration: InputDecoration(
                            hintText: placeholder,
                            hintStyle: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.outline,
                            ),
                            isDense: true,
                            filled: true,
                            fillColor: scheme.surfaceContainerHigh,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: controller,
                        builder: (context, value, child) {
                          final enabled = value.text.trim().isNotEmpty;
                          return IconButton(
                            onPressed: enabled ? onSend : null,
                            tooltip: context.tr('发送'),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 40,
                              height: 40,
                            ),
                            iconSize: 20,
                            icon: Icon(
                              Icons.send_outlined,
                              color: enabled ? scheme.primary : scheme.outline,
                            ),
                          );
                        },
                      ),
                      ?trailing,
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 详情页底部操作项：图标 + 文字单行，父容器用 `MainAxisAlignment.spaceEvenly`。
class BottomActionItem extends StatelessWidget {
  const BottomActionItem({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.tint,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = tint ?? scheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
