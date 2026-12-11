import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';

/// 桌面端浮动返回按钮：不再让只有返回键的 AppBar 独占一整行。
///
/// 手机/平板仍使用原生 44dp `AppBackBar`；桌面（宽度 >= 640）页面隐藏 AppBar，
/// 在内容左上角叠一个 40dp 圆形按钮。
class DesktopBackButton extends StatelessWidget {
  const DesktopBackButton({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      elevation: 1,
      shadowColor: scheme.shadow.withValues(alpha: 0.18),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap ?? () => Navigator.of(context).maybePop(),
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(
            Icons.arrow_back_outlined,
            size: 20,
            color: scheme.onSurface,
            semanticLabel: context.tr('返回'),
          ),
        ),
      ),
    );
  }
}
