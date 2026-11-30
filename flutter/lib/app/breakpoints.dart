enum AppBreakpoint { compact, medium, expanded }

/// 三档断点：手机 / 平板与小窗 / 桌面。
AppBreakpoint breakpointOf(double width) {
  if (width < 640) return AppBreakpoint.compact;
  if (width < 1024) return AppBreakpoint.medium;
  return AppBreakpoint.expanded;
}

extension AppBreakpointLayout on AppBreakpoint {
  bool get isCompact => this == AppBreakpoint.compact;
  bool get isExpanded => this == AppBreakpoint.expanded;
  bool get showsSidebar => this != AppBreakpoint.compact;

  /// 正文最大宽度，宽屏下避免整屏拉满。
  double get contentMaxWidth => isExpanded ? 920 : 760;
}
