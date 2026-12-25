import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/i18n/l10n.dart';
import '../core/settings/app_settings.dart';
import '../core/settings/theme_preferences.dart';
import '../data/chat/chat_socket.dart';
import '../ui/components/liquid_glass.dart';
import 'breakpoints.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  /// 与原生 `MainTab` 一致：未选中线性、选中实心（颜色之外多一层形状差异），文案 4 个。
  static List<_NavItem> _items(BuildContext context) => <_NavItem>[
    _NavItem(
      label: context.tr('首页'),
      icon: Icons.home_outlined,
      selectedIcon: Icons.home,
    ),
    _NavItem(
      label: context.tr('随笔'),
      icon: Icons.edit_outlined,
      selectedIcon: Icons.edit,
    ),
    _NavItem(
      label: context.tr('消息'),
      icon: Icons.email_outlined,
      selectedIcon: Icons.email,
    ),
    _NavItem(
      label: context.tr('我的'),
      icon: Icons.person_outlined,
      selectedIcon: Icons.person,
    ),
  ];

  void _goBranch(int index) {
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final breakpoint = breakpointOf(MediaQuery.sizeOf(context).width);
    final chatSocket = ref.watch(chatSocketProvider);
    chatSocket.setMessageTabVisible(shell.currentIndex == 2);
    final imeVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
    final motion = ref.watch(
      appSettingsProvider.select((settings) => settings.theme.tabTransition),
    );
    final body = _BranchTransition(
      index: shell.currentIndex,
      transition: motion,
      child: shell,
    );

    return ValueListenableBuilder<int>(
      valueListenable: chatSocket.unreadTotal,
      builder: (context, chatUnread, child) {
        if (breakpoint == AppBreakpoint.compact) {
          return Scaffold(
            body: body,
            bottomNavigationBar: imeVisible
                ? null
                : _CompactBottomBar(
                    selectedIndex: shell.currentIndex,
                    chatUnread: chatUnread,
                    onSelected: _goBranch,
                  ),
          );
        }

        if (breakpoint == AppBreakpoint.medium) {
          return Scaffold(
            body: Row(
              children: <Widget>[
                SafeArea(
                  child: LiquidGlassSurface(
                    fallbackColor: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.zero,
                    child: NavigationRail(
                      selectedIndex: shell.currentIndex,
                      onDestinationSelected: _goBranch,
                      labelType: NavigationRailLabelType.all,
                      destinations: <NavigationRailDestination>[
                        for (
                          var index = 0;
                          index < _items(context).length;
                          index++
                        )
                          NavigationRailDestination(
                            icon: _RailIcon(
                              item: _items(context)[index],
                              selected: false,
                              hasUnread: index == 2 && chatUnread > 0,
                            ),
                            selectedIcon: _RailIcon(
                              item: _items(context)[index],
                              selected: true,
                              hasUnread: index == 2 && chatUnread > 0,
                            ),
                            label: Text(_items(context)[index].label),
                          ),
                      ],
                    ),
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            ),
          );
        }

        return Scaffold(
          body: Row(
            children: <Widget>[
              _SideBar(
                selectedIndex: shell.currentIndex,
                chatUnread: chatUnread,
                onSelected: _goBranch,
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ],
          ),
        );
      },
    );
  }
}

class _CompactBottomBar extends StatelessWidget {
  const _CompactBottomBar({
    required this.selectedIndex,
    required this.chatUnread,
    required this.onSelected,
  });

  final int selectedIndex;
  final int chatUnread;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return LiquidGlassSurface(
      fallbackColor: scheme.surface,
      borderRadius: BorderRadius.zero,
      child: Material(
        color: Colors.transparent,
        elevation: 8,
        shadowColor: scheme.shadow.withValues(alpha: 0.12),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 54,
            child: Row(
              children: <Widget>[
                for (
                  var index = 0;
                  index < AppShell._items(context).length;
                  index++
                )
                  Expanded(
                    child: InkWell(
                      onTap: () => onSelected(index),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          _BottomIcon(
                            item: AppShell._items(context)[index],
                            selected: index == selectedIndex,
                            hasUnread: index == 2 && chatUnread > 0,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppShell._items(context)[index].label,
                            maxLines: 1,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: index == selectedIndex
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomIcon extends StatelessWidget {
  const _BottomIcon({
    required this.item,
    required this.selected,
    required this.hasUnread,
  });

  final _NavItem item;
  final bool selected;
  final bool hasUnread;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 26,
      height: 26,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Align(
            alignment: Alignment.center,
            child: Icon(
              selected ? item.selectedIcon : item.icon,
              size: 24,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
          if (hasUnread)
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: scheme.error,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RailIcon extends StatelessWidget {
  const _RailIcon({
    required this.item,
    required this.selected,
    required this.hasUnread,
  });

  final _NavItem item;
  final bool selected;
  final bool hasUnread;

  @override
  Widget build(BuildContext context) {
    return _BottomIcon(item: item, selected: selected, hasUnread: hasUnread);
  }
}

class _BranchTransition extends StatefulWidget {
  const _BranchTransition({
    required this.index,
    required this.transition,
    required this.child,
  });

  final int index;
  final AppTabTransition transition;
  final Widget child;

  @override
  State<_BranchTransition> createState() => _BranchTransitionState();
}

class _BranchTransitionState extends State<_BranchTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  @override
  void didUpdateWidget(covariant _BranchTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index &&
        widget.transition != AppTabTransition.none) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.transition == AppTabTransition.none || reduce) {
      return widget.child;
    }
    if (widget.transition == AppTabTransition.fade) {
      return FadeTransition(opacity: _curve, child: widget.child);
    }
    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.035, 0),
        end: Offset.zero,
      ).animate(_curve),
      child: FadeTransition(opacity: _curve, child: widget.child),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _SideBar extends StatelessWidget {
  const _SideBar({
    required this.selectedIndex,
    required this.chatUnread,
    required this.onSelected,
  });

  final int selectedIndex;
  final int chatUnread;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LiquidGlassSurface(
      fallbackColor: Colors.transparent,
      borderRadius: BorderRadius.zero,
      child: SizedBox(
        width: 232,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 20, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: <Widget>[
                      ClipOval(
                        child: Image.asset(
                          'assets/tray_icon.png',
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        context.tr(AppConfig.appName),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                for (
                  var index = 0;
                  index < AppShell._items(context).length;
                  index++
                )
                  _SideBarItem(
                    item: AppShell._items(context)[index],
                    selected: index == selectedIndex,
                    hasUnread: index == 2 && chatUnread > 0,
                    onTap: () => onSelected(index),
                  ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    'v${AppConfig.version}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SideBarItem extends StatelessWidget {
  const _SideBarItem({
    required this.item,
    required this.selected,
    required this.hasUnread,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final bool hasUnread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Align(
                        alignment: Alignment.center,
                        child: Icon(
                          selected ? item.selectedIcon : item.icon,
                          size: 21,
                          color: selected
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      if (hasUnread)
                        Positioned(
                          right: 0,
                          top: 0,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: scheme.error,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? scheme.primary : scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
