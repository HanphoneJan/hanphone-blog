import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/update/apk_updater.dart';
import 'package:hanphone_blog/core/update/update_service.dart';
import 'package:hanphone_blog/ui/components/update_dialog.dart';
import 'package:material_ui/material_ui.dart';

AppRelease _release() => const AppRelease(
  version: '9.9.9',
  tag: 'app-v9.9.9',
  body: '''
## 新增

- 「我的」新增「技术文档」入口
- 主题改成灰画布 + 白卡

## 修复

- 修掉进页面就转圈的下拉刷新指示器
''',
);

Widget _host() {
  return ProviderScope(
    child: MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => showUpdateOffer(context, ref, _release()),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('更新弹窗把说明当 Markdown 渲染', (tester) async {
    await tester.pumpWidget(_host());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // 标题里带版本号
    expect(find.textContaining('9.9.9'), findsWidgets);
    // 说明里的标题与列表项被解析（不是原样输出 ## / -）
    expect(find.text('新增'), findsOneWidget);
    expect(find.text('修复'), findsOneWidget);
    expect(find.text('「我的」新增「技术文档」入口'), findsOneWidget);
    expect(find.textContaining('## 新增'), findsNothing);
    // 桌面端（测试环境不是 Android）的按钮文案是「前往下载」
    expect(find.text('稍后'), findsOneWidget);
    expect(find.text('前往下载'), findsOneWidget);
  });

  testWidgets('稍后关闭弹窗', (tester) async {
    await tester.pumpWidget(_host());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('稍后'));
    await tester.pumpAndSettle();
    expect(find.text('稍后'), findsNothing);
  });

  test('架构对不上时不下载，直接进失败态', () async {
    final updater = ApkUpdater();
    // assets 为空且 target 有架构时 urlFor 会按规范名拼地址，这里用 iOS 目标
    // 让 urlFor 返回 null：os=ios 不会匹配任何 APK 后缀。
    const release = AppRelease(version: '9.9.9', tag: 'app-v9.9.9');
    const target = UpdateTarget(os: 'ios', arch: null, extension: 'ipa');
    final started = await updater.download(release, target);
    expect(started, isFalse);
    expect(updater.state.phase, ApkUpdatePhase.failed);
    updater.dispose();
  });
}
