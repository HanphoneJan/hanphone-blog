import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// 行式表单：与原生 `FormCard`/`FormField`（android/.../ui/components/FormField.kt）
/// 同一套口径，值来自腾讯会议「加入会议」页实测（2026-12）：
///
/// - 白卡（圆角 24）+ 52dp 行 + label 左列 84dp（16sp 纯黑）
/// - 值 16sp；空值 `#B0B6C3`(tertiary)；聚焦只有光标，占位隐藏，没有描边框
/// - 行间 0.5dp `#EBEBEB`(outlineVariant) 发丝线：左端对齐 label 列，右端由卡片内边距内缩 20dp
/// - 错误文案放在本行下方（保留原 supportingText 的位置）
/// - 白画布下卡片与页面同色，靠 1dp 发丝边分界（与全站卡片同口径）
class FormCard extends StatelessWidget {
  const FormCard({super.key, required this.children, this.padding});

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: scheme.brightness == Brightness.dark
            ? null
            : Border.all(color: scheme.outlineVariant),
      ),
      padding:
          padding ?? const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

/// 卡内行分隔线。
class FormDivider extends StatelessWidget {
  const FormDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 0.5,
      color: Theme.of(context).colorScheme.outlineVariant,
    );
  }
}

/// 一行表单字段（Flutter 的 FormField 已被表单校验占用，这里叫 FormRow）。
///
/// [error] 非空时在行下方显示红色说明；[mask] 为密码掩码（[trailing] 放可见性切换）；
/// [stacked] 用于多行文本或窄容器（label 在上、输入在下），行高随内容增长。
class FormRow extends StatefulWidget {
  const FormRow({
    super.key,
    this.controller,
    this.initialValue,
    required this.label,
    this.placeholder,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.mask = false,
    this.enabled = true,
    this.multiLine = false,
    this.minLines,
    this.maxLines = 1,
    this.stacked = false,
    this.labelWidth = 84,
    this.error,
    this.trailing,
    this.autofocus = false,
  });

  /// 与 [initialValue] 二选一：给了 controller 就用它，否则用 initialValue 建一个内部 controller。
  final TextEditingController? controller;
  final String? initialValue;
  final String label;
  final String? placeholder;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool mask;
  final bool enabled;
  final bool multiLine;
  final int? minLines;
  final int maxLines;
  final bool stacked;
  final double labelWidth;
  final String? error;
  final Widget? trailing;
  final bool autofocus;

  @override
  State<FormRow> createState() => _FormRowState();
}

class _FormRowState extends State<FormRow> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;
  TextEditingController? _ownController;

  TextEditingController get _controller =>
      widget.controller ??
      (_ownController ??= TextEditingController(
        text: widget.initialValue ?? '',
      ));

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocus);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocus);
    _focusNode.dispose();
    _ownController?.dispose();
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
    final tertiary = theme.brightness == Brightness.dark
        ? AppTones.darkTextTertiary
        : AppTones.lightTextTertiary;
    final textStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 16,
      color: widget.enabled ? scheme.onSurface : tertiary,
    );
    final hintStyle = textStyle?.copyWith(color: tertiary);

    final field = TextField(
      controller: _controller,
      focusNode: _focusNode,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      obscureText: widget.mask,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      minLines: widget.multiLine ? widget.minLines : 1,
      maxLines: widget.multiLine ? widget.maxLines : 1,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      style: textStyle,
      cursorColor: scheme.primary,
      decoration: InputDecoration(
        hintText: _focused ? null : widget.placeholder,
        hintStyle: hintStyle,
        isDense: true,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
      ),
    );

    final errorText = widget.error == null
        ? null
        : Padding(
            padding: EdgeInsets.only(
              left: widget.stacked ? 0 : widget.labelWidth,
              top: 4,
              bottom: 8,
            ),
            child: Text(
              widget.error!,
              style: theme.textTheme.labelSmall?.copyWith(color: scheme.error),
            ),
          );

    if (widget.stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(widget.label, style: textStyle),
          ),
          const SizedBox(height: 6),
          field,
          ?errorText,
          const SizedBox(height: 12),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Row(
            crossAxisAlignment: widget.multiLine
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: <Widget>[
              SizedBox(
                width: widget.labelWidth,
                child: Padding(
                  padding: EdgeInsets.only(top: widget.multiLine ? 14 : 0),
                  child: Text(
                    widget.label,
                    style: textStyle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: widget.multiLine ? 14 : 0),
                  child: field,
                ),
              ),
              if (widget.trailing != null) ...<Widget>[
                const SizedBox(width: 8),
                widget.trailing!,
              ],
            ],
          ),
        ),
        ?errorText,
      ],
    );
  }
}

/// 卡内开关行：52dp，label 左、开关右。
class FormSwitchRow extends StatelessWidget {
  const FormSwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(fontSize: 16),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
