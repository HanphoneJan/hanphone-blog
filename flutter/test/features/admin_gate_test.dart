import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/auth/auth_controller.dart';
import 'package:hanphone_blog/data/model/auth_session.dart';
import 'package:hanphone_blog/data/model/user.dart';
import 'package:hanphone_blog/features/admin/admin_home_screen.dart';
import 'package:hanphone_blog/features/admin/gate.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAuthController extends AuthController {
  _FakeAuthController(this.session);

  final AuthSession? session;

  @override
  AuthSession? build() => session;
}

Widget _wrap(AuthSession? session) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(() => _FakeAuthController(session)),
    ],
    child: MaterialApp(
      home: AdminGate(child: const Scaffold(body: Text('管理中心内容'))),
    ),
  );
}

void main() {
  testWidgets('未登录提示登录，不渲染管理中心', (tester) async {
    await tester.pumpWidget(_wrap(null));
    expect(find.text('请先登录'), findsOneWidget);
    expect(find.text('管理中心内容'), findsNothing);
  });

  testWidgets('普通用户提示仅管理员可用', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const AuthSession(
          token: 't',
          user: User(id: 2, type: '0'),
        ),
      ),
    );
    expect(find.text('仅管理员可用'), findsOneWidget);
    expect(find.text('管理中心内容'), findsNothing);
  });

  testWidgets('管理员渲染子页面', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const AuthSession(
          token: 't',
          user: User(id: 1, type: '1'),
        ),
      ),
    );
    expect(find.text('管理中心内容'), findsOneWidget);
  });

  testWidgets('管理中心首页在桌面宽度可渲染', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FakeAuthController(
              const AuthSession(
                token: 't',
                user: User(id: 1, type: '1'),
              ),
            ),
          ),
        ],
        child: const MaterialApp(home: AdminHomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('管理中心'), findsOneWidget);
    expect(find.text('随笔'), findsOneWidget);
  });
}
