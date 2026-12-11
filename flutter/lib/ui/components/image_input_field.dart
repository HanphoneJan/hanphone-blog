import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/utils/image_url.dart';
import '../../core/utils/url.dart';

/// 通用图片字段：本地上传 + 手填 http(s) URL。
///
/// 后台所有图片字段统一用它；手填只接受 http/https，拒绝 javascript:/data:。
class ImageInputField extends StatefulWidget {
  const ImageInputField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.uploading = false,
    this.onPick,
    this.aspectRatio = 16 / 9,
    this.round = false,
    this.enabled = true,
    this.hint,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String label;
  final bool uploading;
  final VoidCallback? onPick;
  final double aspectRatio;
  final bool round;
  final bool enabled;
  final String? hint;

  @override
  State<ImageInputField> createState() => _ImageInputFieldState();
}

class _ImageInputFieldState extends State<ImageInputField> {
  late final TextEditingController _controller;
  final FocusNode _focusNode = FocusNode();
  String? _error;
  bool _broken = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant ImageInputField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value &&
        widget.value != _controller.text &&
        normalizeHttpUrl(_controller.text) != widget.value) {
      _controller.text = widget.value;
      _error = null;
      _broken = false;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus) _validate();
  }

  void _validate() {
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = null);
      return;
    }
    if (!isHttpUrl(raw)) {
      setState(() => _error = context.tr('请输入 http:// 或 https:// 开头的图片地址'));
    } else {
      setState(() => _error = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final preview = _broken ? null : resolveImageUrl(widget.value);
    final double? width = widget.round ? 96 : null;
    final double? height = widget.round ? 96 : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(widget.label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        InkWell(
          onTap: widget.enabled && !widget.uploading ? widget.onPick : null,
          borderRadius: BorderRadius.circular(widget.round ? 48 : 10),
          child: Container(
            width: width,
            height: height,
            constraints: widget.round
                ? const BoxConstraints.tightFor(width: 96, height: 96)
                : null,
            child: widget.round
                ? ClipOval(child: _preview(preview, scheme))
                : AspectRatio(
                    aspectRatio: widget.aspectRatio,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _preview(preview, scheme),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          focusNode: _focusNode,
          enabled: widget.enabled,
          keyboardType: TextInputType.url,
          onChanged: (next) {
            _error = null;
            _broken = false;
            if (next.trim().isEmpty) {
              widget.onChanged('');
            } else if (isHttpUrl(next)) {
              widget.onChanged(normalizeHttpUrl(next));
            }
            setState(() {});
          },
          decoration: InputDecoration(
            labelText: context.tr('图片 URL'),
            hintText: 'https://…',
            errorText: _error,
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: context.tr('清除'),
                    icon: const Icon(Icons.close_outlined),
                    onPressed: () {
                      _controller.clear();
                      widget.onChanged('');
                      setState(() {
                        _error = null;
                        _broken = false;
                      });
                    },
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _error ?? widget.hint ?? context.tr('可从本地选择，也可直接填 http(s) 图片地址。'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: _error != null ? scheme.error : scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _preview(String? url, ColorScheme scheme) {
    if (url == null || url.isEmpty) {
      return Container(
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.add_photo_alternate_outlined,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 4),
            Text(
              widget.uploading ? context.tr('上传中…') : context.tr('点击选择图片'),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Image.network(
          url,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            return Container(
              color: scheme.surfaceContainerHighest,
              alignment: Alignment.center,
              child: Text(
                context.tr('图片无法加载'),
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            );
          },
        ),
        if (widget.uploading)
          Container(
            color: Colors.black45,
            alignment: Alignment.center,
            child: const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
          ),
        Positioned(
          top: 6,
          right: 6,
          child: InkWell(
            onTap: () {
              _controller.clear();
              widget.onChanged('');
              setState(() {
                _error = null;
                _broken = false;
              });
            },
            child: Container(
              width: 26,
              height: 26,
              decoration: const BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 15, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}
