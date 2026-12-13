import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';

/// 搜索胶囊：与原生 `SearchField`（android/.../ui/components/Common.kt）同一套口径，
/// 值来自腾讯会议安卓版实测（2026-12）：
///
/// - 44dp 高、全圆角 22、左右内边距 16dp、无聚焦框
/// - 图标 20dp，色 `#4E5461`(tertiary)；占位 15sp `#7B818F`(onSurfaceVariant) 全不透明
/// - 白底，与页面用 1px `#EBEBEB`(outlineVariant) 发丝线分界；聚焦时占位隐藏
///
/// [readOnly] + [onTap]：首页那种「点击进搜索页」的入口，视觉与可输入版完全一致。
/// [trailing]：右侧附加控件（首页的筛选按钮），给了就不再显示清除按钮。
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    this.controller,
    this.onChanged,
    required this.placeholder,
    this.onSubmitted,
    this.autofocus = false,
    this.readOnly = false,
    this.onTap,
    this.trailing,
  });

  /// 可输入时必填；readOnly 模式可省略。
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final String placeholder;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final bool readOnly;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocus);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    super.dispose();
  }

  void _handleFocus() {
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 15,
      color: scheme.onSurface,
    );
    final hintStyle = textStyle?.copyWith(color: scheme.onSurfaceVariant);

    // 白画布：白底 + 发丝边；深色沿用原来的 surfaceContainerHigh 底色、无描边
    final dark = theme.brightness == Brightness.dark;
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: dark ? scheme.surfaceContainerHigh : scheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: dark ? null : Border.all(color: scheme.outlineVariant),
      ),
      padding: EdgeInsets.only(
        left: 16,
        right: widget.trailing != null ? 4 : 12,
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.search_outlined, size: 20, color: scheme.tertiary),
          const SizedBox(width: 8),
          Expanded(
            child: widget.readOnly
                ? GestureDetector(
                    onTap: widget.onTap,
                    behavior: HitTestBehavior.opaque,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        widget.placeholder,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: hintStyle,
                      ),
                    ),
                  )
                : TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    autofocus: widget.autofocus,
                    maxLines: 1,
                    textInputAction: TextInputAction.search,
                    onChanged: widget.onChanged,
                    onSubmitted: widget.onSubmitted,
                    style: textStyle,
                    cursorColor: scheme.primary,
                    decoration: InputDecoration(
                      // 聚焦时隐藏占位：否则光标与占位叠在一起（文库页实测过）
                      hintText: _focused ? null : widget.placeholder,
                      hintStyle: hintStyle,
                      isDense: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
          ),
          if (widget.trailing != null)
            widget.trailing!
          else if (!widget.readOnly && widget.controller != null)
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: widget.controller!,
              builder: (context, value, child) {
                if (value.text.isEmpty) return const SizedBox(width: 4);
                return SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    onPressed: () {
                      widget.controller!.clear();
                      widget.onChanged?.call('');
                    },
                    tooltip: context.tr('清除搜索'),
                    padding: EdgeInsets.zero,
                    iconSize: 18,
                    icon: Icon(
                      Icons.close_outlined,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            )
          else
            const SizedBox(width: 4),
        ],
      ),
    );
  }
}
