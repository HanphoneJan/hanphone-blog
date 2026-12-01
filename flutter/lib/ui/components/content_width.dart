import 'package:material_ui/material_ui.dart';

/// 宽屏下限制正文宽度，避免整屏拉满。
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = 920,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// 详情页 / 随笔列表的可读宽度：窗口宽度的 70%，最窄 760。
///
/// 窄窗（手机/小浮窗）仍由父级宽度决定，不做二次压缩。
double readableContentWidth(double screenWidth) {
  final target = screenWidth * 0.7;
  return target < 760 ? 760 : target;
}

/// 正文左右两侧的空白宽度（正文比窗口窄时才有值）。
double contentSideMargin(double screenWidth) {
  final width = readableContentWidth(screenWidth);
  return width >= screenWidth ? 0 : (screenWidth - width) / 2;
}

/// 详情页顶部留白。
///
/// 桌面端的浮动返回键放在左侧空白里，所以只要空白 ≥ 56 就只留 16；
/// 窗口窄到没有空白（正文贴边）时才让出 56，避免按钮压住标题。
double detailTopPadding(double screenWidth) {
  if (screenWidth < 640) return 16;
  return contentSideMargin(screenWidth) >= 56 ? 16 : 56;
}
