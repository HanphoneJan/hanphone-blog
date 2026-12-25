import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/i18n/l10n.dart';
import 'package:hanphone_blog/core/settings/app_settings.dart';
import 'package:hanphone_blog/core/settings/theme_preferences.dart';
import 'package:hanphone_blog/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('默认主题仍使用品牌固定色板', () {
    const prefs = ThemePreferences();
    final light = AppTheme.resolve(prefs, Brightness.light);
    final dark = AppTheme.resolve(prefs, Brightness.dark);
    expect(light.colorScheme.primary, const Color(0xFF0066FF));
    expect(dark.colorScheme.primary, const Color(0xFF3B82F6));
    // 白日画布是灰的（#F6F6F6），卡片才是纯白；见 app_theme.dart 顶部说明
    expect(light.scaffoldBackgroundColor, const Color(0xFFFFFFFF));
    expect(light.colorScheme.surface, const Color(0xFFFFFFFF));
  });

  test('自定义主题色不改变中性卡片底色与描边', () {
    const custom = ThemePreferences(accent: 0xFF16A34A);
    const soft = ThemePreferences(
      accent: 0xFF16A34A,
      colorStyle: AppColorStyle.soft,
    );
    for (final prefs in <ThemePreferences>[custom, soft]) {
      final light = AppTheme.resolve(prefs, Brightness.light);
      final dark = AppTheme.resolve(prefs, Brightness.dark);
      expect(light.colorScheme.primary, isNot(const Color(0xFF0066FF)));
      expect(light.colorScheme.surface, const Color(0xFFFFFFFF));
      expect(light.colorScheme.surfaceContainer, const Color(0xFFFAFAFA));
      expect(light.colorScheme.surfaceContainerHighest, const Color(0xFFEBEBEB));
      expect(light.colorScheme.outlineVariant, const Color(0xFFEBEBEB));
      expect(dark.colorScheme.surface, const Color(0xFF0F172A));
      expect(dark.colorScheme.surfaceContainer, const Color(0xFF0F172A));
      expect(dark.colorScheme.surfaceTint, Colors.transparent);
    }
  });

  test('自定义主色与配色风格生效，纯黑压暗背景', () {
    const prefs = ThemePreferences(
      accent: 0xFF16A34A,
      colorStyle: AppColorStyle.vivid,
      pureBlack: true,
    );
    final light = AppTheme.resolve(prefs, Brightness.light);
    final dark = AppTheme.resolve(prefs, Brightness.dark);
    expect(light.colorScheme.primary, isNot(const Color(0xFF0066FF)));
    expect(dark.scaffoldBackgroundColor, Colors.black);
    // 纯黑背景压到纯黑，但卡片 surface 保留一档抬升，避免卡片与背景糊在一起
    expect(dark.colorScheme.surface, const Color(0xFF0E0E0E));
    expect(dark.colorScheme.surface, isNot(dark.scaffoldBackgroundColor));
  });

  test('纯黑模式只影响深色主题', () {
    const prefs = ThemePreferences(pureBlack: true);
    final light = AppTheme.resolve(prefs, Brightness.light);
    expect(light.colorScheme.primary, const Color(0xFF0066FF));
    expect(light.colorScheme.surface, const Color(0xFFFFFFFF));
  });

  test('主题偏好 JSON 往返与旧配置迁移', () {
    const prefs = ThemePreferences(
      themeMode: ThemeMode.dark,
      accent: 0xFF7C3AED,
      colorStyle: AppColorStyle.soft,
      liquidGlass: AppLiquidGlass.ultra,
      fontFamily: 'Noto Sans CJK SC',
      textScaleEnabled: true,
      textScale: 1.15,
    );
    final decoded = ThemePreferences.fromJson(prefs.toJson());
    expect(decoded.themeMode, ThemeMode.dark);
    expect(decoded.accent, 0xFF7C3AED);
    expect(decoded.colorStyle, AppColorStyle.soft);
    expect(decoded.liquidGlass, AppLiquidGlass.ultra);
    expect(decoded.fontFamily, 'Noto Sans CJK SC');
    expect(decoded.textScale, 1.15);

    final legacy = AppSettings.fromJson(<String, Object?>{
      'themeMode': 'light',
      'backgroundBlur': 8,
    });
    expect(legacy.theme.themeMode, ThemeMode.light);
    expect(legacy.theme.tabTransition, AppTabTransition.fade);
    expect(legacy.backgroundBlur, 8);

    final oldNone = AppSettings.fromJson(<String, Object?>{
      'theme': <String, Object?>{'tabTransition': 'none'},
    });
    expect(oldNone.theme.tabTransition, AppTabTransition.fade);
    final chosenNone = AppSettings.fromJson(<String, Object?>{
      'tabTransitionMigrated': true,
      'theme': <String, Object?>{'tabTransition': 'none'},
    });
    expect(chosenNone.theme.tabTransition, AppTabTransition.none);

    final roundTrip = AppSettings.fromJson(
      const AppSettings(theme: prefs, locale: 'en').toJson(),
    );
    expect(roundTrip.locale, 'en');
    expect(roundTrip.theme, prefs);
  });

  test('运行时翻译缺失回退中文，英文命中', () {
    L10n.configure('en');
    expect(L10n.tr('首页'), 'Home');
    expect(L10n.tr('不存在的中文'), '不存在的中文');
    L10n.configure('zh');
    expect(L10n.tr('首页'), '首页');
  });

  testWidgets('语言切换会重建依赖 context.tr 的组件', (tester) async {
    Widget build(String locale) {
      return MaterialApp(
        home: L10nScope(
          locale: locale,
          child: Builder(
            builder: (context) => Text(context.tr('首页')),
          ),
        ),
      );
    }

    await tester.pumpWidget(build('en'));
    expect(find.text('Home'), findsOneWidget);

    await tester.pumpWidget(build('zh'));
    expect(find.text('首页'), findsOneWidget);
  });
}
