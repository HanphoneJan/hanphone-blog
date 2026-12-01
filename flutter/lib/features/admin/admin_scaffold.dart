import 'package:material_ui/material_ui.dart';

import '../../app/breakpoints.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/desktop_back_button.dart';

/// 管理中心页面骨架。
///
/// 手机保留 44dp AppBar；桌面（≥640）隐藏 AppBar，顶部放标题+操作区，
/// 左上角浮动返回键，内容宽度上限 920。
class AdminScaffold extends StatelessWidget {
  const AdminScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions = const <Widget>[],
    this.fab,
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final Widget? fab;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final compact = breakpointOf(MediaQuery.sizeOf(context).width).isCompact;
    return Scaffold(
      appBar: compact ? AppBar(title: Text(title), actions: actions) : null,
      floatingActionButton: fab,
      body: Stack(
        children: <Widget>[
          Positioned.fill(
            child: SafeArea(
              child: ContentWidth(
                maxWidth: 920,
                padding: padding,
                child: Padding(
                  padding: EdgeInsets.only(top: compact ? 8 : 56),
                  child: !compact
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            _DesktopHeader(title: title, actions: actions),
                            const SizedBox(height: 8),
                            Expanded(child: child),
                          ],
                        )
                      : child,
                ),
              ),
            ),
          ),
          if (!compact)
            const Positioned(top: 12, left: 12, child: DesktopBackButton()),
        ],
      ),
    );
  }
}

class _DesktopHeader extends StatelessWidget {
  const _DesktopHeader({required this.title, required this.actions});

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: <Widget>[
        const SizedBox(width: 44),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ...actions,
      ],
    );
  }
}
