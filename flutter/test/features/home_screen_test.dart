import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/theme/app_theme.dart';
import 'package:hanphone_blog/data/model/blog.dart';
import 'package:hanphone_blog/data/model/site_stats.dart';
import 'package:hanphone_blog/features/home/home_controller.dart';
import 'package:hanphone_blog/features/home/home_data.dart';
import 'package:hanphone_blog/features/home/home_screen.dart';
import 'package:material_ui/material_ui.dart';

class _FakeHomeController extends HomeController {
  @override
  Future<HomeData> build() async {
    return HomeData(
      stats: const SiteStats(
        blogCount: 45,
        essayCount: 6,
        projectCount: 27,
        messageCount: 12,
        docCount: 47,
      ),
      blogs: <Blog>[
        Blog(
          id: 1,
          title: '测试文章标题',
          description: '这是一段摘要',
          views: 458,
          recommend: true,
          createTime: DateTime(2026, 8, 25),
          type: const BlogType(id: 1, name: '技术'),
        ),
      ],
      cachedAt: DateTime(2026, 12, 1),
    );
  }
}

Future<void> _pumpHome(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [homeControllerProvider.overrideWith(_FakeHomeController.new)],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: HomeScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('桌面宽度渲染首页内容', (tester) async {
    await _pumpHome(tester, const Size(1280, 900));

    expect(find.text('搜索博客、随笔、文档…'), findsOneWidget);
    expect(find.text('最新文章'), findsOneWidget);
    expect(find.text('测试文章标题'), findsOneWidget);
    expect(find.text('热点'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('筛选面板覆盖显示，不推动主内容', (tester) async {
    await _pumpHome(tester, const Size(1280, 900));
    final before = tester.getTopLeft(find.text('最新文章'));

    await tester.tap(find.byTooltip('筛选'));
    await tester.pumpAndSettle();

    expect(find.text('视图'), findsOneWidget);
    expect(find.text('排序'), findsOneWidget);
    expect(tester.getTopLeft(find.text('最新文章')), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏布局不溢出', (tester) async {
    await _pumpHome(tester, const Size(390, 844));

    expect(find.text('测试文章标题'), findsOneWidget);
    expect(find.text('照片墙'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
