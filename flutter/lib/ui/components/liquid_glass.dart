import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/settings/theme_preferences.dart';

/// 把当前玻璃强度向下传给导航栏/侧栏等玻璃表面。
class LiquidGlassScope extends InheritedWidget {
  const LiquidGlassScope({super.key, required this.mode, required super.child});

  final AppLiquidGlass mode;

  static AppLiquidGlass of(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<LiquidGlassScope>()
            ?.mode ??
        AppLiquidGlass.none;
  }

  @override
  bool updateShouldNotify(LiquidGlassScope oldWidget) => mode != oldWidget.mode;
}

/// 近似液态玻璃：背景模糊 + 半透明 tint + 顶部高光/细边框。
///
/// 这是 Flutter 内置滤镜能做到的近似效果，不是 iOS 26 的实时折射 shader。
class LiquidGlassSurface extends StatelessWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    required this.fallbackColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final Color fallbackColor;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final mode = LiquidGlassScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    if (mode == AppLiquidGlass.none) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: fallbackColor,
          borderRadius: borderRadius,
        ),
        child: Padding(padding: padding, child: child),
      );
    }

    final ultra = mode == AppLiquidGlass.ultra;
    final blur = ultra ? 24.0 : 12.0;
    final tintAlpha = ultra ? 0.38 : 0.55;
    final tint = scheme.surface.withValues(alpha: tintAlpha);
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: blur,
          sigmaY: blur,
          tileMode: TileMode.clamp,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tint,
            borderRadius: borderRadius,
            border: Border.all(
              color: Colors.white.withValues(alpha: ultra ? 0.40 : 0.28),
              width: 0.8,
            ),
          ),
          child: Stack(
            children: <Widget>[
              // 主题色在玻璃里轻微晕开，避免纯色背景上看起来只是普通底色。
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[
                        scheme.primary.withValues(alpha: ultra ? 0.18 : 0.10),
                        scheme.primary.withValues(alpha: 0),
                      ],
                      stops: const <double>[0, 0.55],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: <Color>[
                        Colors.white.withValues(alpha: ultra ? 0.62 : 0.42),
                        Colors.white.withValues(alpha: 0.04),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
  }
}
