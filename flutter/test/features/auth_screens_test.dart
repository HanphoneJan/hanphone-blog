import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/theme/app_theme.dart';
import 'package:hanphone_blog/features/auth/forgot_password_screen.dart';
import 'package:hanphone_blog/features/auth/login_screen.dart';
import 'package:hanphone_blog/features/auth/register_screen.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('登录页布局与原生字段一致', (tester) async {
    await _pump(tester, const LoginScreen());

    // 2026-12：登录页不再有品牌区，整块表单居中
    expect(find.text('登录云林有风'), findsNothing);
    expect(find.text('用户名'), findsOneWidget);
    expect(find.text('密码'), findsOneWidget);
    expect(find.text('登录'), findsOneWidget);
    expect(find.text('GitHub 登录'), findsOneWidget);
    expect(find.text('Google 登录'), findsOneWidget);
    expect(find.text('没有账号？立即注册'), findsOneWidget);
  });

  testWidgets('注册页字段顺序与原生一致', (tester) async {
    await _pump(tester, const RegisterScreen());

    // 2026-12：行式表单（label 左列、占位写选填），无品牌区
    expect(find.text('注册云林有风'), findsNothing);
    expect(find.text('用户名'), findsOneWidget);
    expect(find.text('昵称'), findsOneWidget);
    expect(find.text('邮箱'), findsOneWidget);
    expect(find.text('密码'), findsOneWidget);
    expect(find.text('验证码'), findsOneWidget);
    expect(find.text('注册并登录'), findsOneWidget);
  });

  testWidgets('找回密码页渲染原生布局', (tester) async {
    await _pump(tester, const ForgotPasswordScreen());

    expect(find.text('邮箱'), findsOneWidget);
    expect(find.text('验证码'), findsOneWidget);
    expect(find.text('新密码'), findsOneWidget);
    expect(find.text('重置密码'), findsOneWidget);
  });
}
