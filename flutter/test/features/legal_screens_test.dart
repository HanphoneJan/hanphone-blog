import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/theme/app_theme.dart';
import 'package:hanphone_blog/features/legal/legal_screens.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: screen));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('隐私政策是客户端原生页面', (tester) async {
    await _pump(tester, const PrivacyPolicyScreen());

    expect(find.text('隐私政策'), findsOneWidget);
    expect(find.text('适用范围'), findsOneWidget);
    expect(find.textContaining('本 App 不读取通讯录'), findsOneWidget);
  });

  testWidgets('服务条款是客户端原生页面', (tester) async {
    await _pump(tester, const TermsScreen());

    expect(find.text('服务条款'), findsOneWidget);
    expect(find.text('账号与安全'), findsOneWidget);
    expect(find.textContaining('使用本 App 即表示你同意本条款'), findsOneWidget);
  });
}
