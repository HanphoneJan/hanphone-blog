import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/data/model/admin_insight.dart';
import 'package:hanphone_blog/data/model/admin_stats.dart';
import 'package:hanphone_blog/data/model/admin_visitor.dart';
import 'package:hanphone_blog/data/model/blog.dart';
import 'package:hanphone_blog/data/model/file_entry.dart';
import 'package:hanphone_blog/data/model/person_info.dart';
import 'package:hanphone_blog/features/admin/blogs/blogs_controller.dart';
import 'package:hanphone_blog/features/admin/blogs/blogs_screen.dart';
import 'package:hanphone_blog/features/admin/dashboard/dashboard_controller.dart';
import 'package:hanphone_blog/features/admin/dashboard/dashboard_screen.dart';
import 'package:hanphone_blog/features/admin/files/files_controller.dart';
import 'package:hanphone_blog/features/admin/files/files_screen.dart';
import 'package:hanphone_blog/features/admin/insight/insight_controller.dart';
import 'package:hanphone_blog/features/admin/insight/insight_screen.dart';
import 'package:hanphone_blog/features/admin/list_controller.dart';
import 'package:hanphone_blog/features/admin/personal/personal_controller.dart';
import 'package:hanphone_blog/features/admin/personal/personal_screen.dart';
import 'package:material_ui/material_ui.dart';

class _FakeDashboard extends AdminDashboardController {
  @override
  AdminDashboardState build() {
    return const AdminDashboardState(
      stats: AdminStats(
        blogCount: 12,
        viewCount: 3456,
        commentCount: 78,
        likeCount: 90,
      ),
      monthly: <AdminMonthly>[
        AdminMonthly(label: '2026-06', value: 1),
        AdminMonthly(label: '2026-07', value: 2),
        AdminMonthly(label: '2026-08', value: 3),
      ],
      tags: <TagBlogCount>[
        TagBlogCount(id: 1, name: 'Flutter', blogsNumber: 3),
      ],
      types: <AdminTypeStat>[
        AdminTypeStat(id: 1, name: '技术', blogIds: <int>[1, 2]),
      ],
      areas: <AdminVisitorArea>[
        AdminVisitorArea(name: 'China', visitorCount: 5, level: 'country'),
      ],
      loading: false,
    );
  }
}

class _FakeBlogs extends AdminBlogsController {
  @override
  AdminListState<Blog> build() {
    return const AdminListState<Blog>(
      items: <Blog>[
        Blog(
          id: 1,
          title: '测试文章',
          content: '正文',
          published: true,
          type: BlogType(id: 1, name: '技术'),
        ),
      ],
      loading: false,
    );
  }
}

class _FakeFiles extends AdminFilesController {
  @override
  AdminFilesState build() {
    return const AdminFilesState(
      items: <FileEntry>[
        FileEntry(name: 'blog', isDirectory: true),
        FileEntry(name: 'a.jpg', size: 1024),
      ],
      loading: false,
    );
  }
}

class _FakePersonal extends AdminPersonalController {
  @override
  AdminPersonalState build() {
    return const AdminPersonalState(
      nickname: '管理员',
      email: 'a@b.com',
      items: <PersonInfo>[PersonInfo(id: 1, category: 'work', name: '作品')],
      loading: false,
    );
  }
}

class _FakeInsight extends AdminInsightController {
  @override
  AdminInsightState build() {
    return const AdminInsightState(
      loading: false,
      runs: <AdminCollectRun>[
        AdminCollectRun(
          id: 1,
          triggerType: 'MANUAL',
          totalSources: 5,
          successCount: 4,
          failedCount: 1,
        ),
      ],
      runTotal: 1,
    );
  }
}

Widget _app(Widget child, List<Object> overrides) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(home: child),
  );
}

Future<void> _pumpAt(
  WidgetTester tester,
  Widget child,
  List<Object> overrides,
  Size size,
) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(_app(child, overrides));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('概览在桌面/手机宽度可渲染', (tester) async {
    final overrides = [adminDashboardProvider.overrideWith(_FakeDashboard.new)];
    await _pumpAt(
      tester,
      const AdminDashboardScreen(),
      overrides,
      const Size(1440, 900),
    );
    await _pumpAt(
      tester,
      const AdminDashboardScreen(),
      overrides,
      const Size(390, 844),
    );
  });

  testWidgets('博客列表在手机宽度可渲染', (tester) async {
    await _pumpAt(tester, const AdminBlogsScreen(), [
      adminBlogsProvider.overrideWith(_FakeBlogs.new),
    ], const Size(390, 844));
  });

  testWidgets('文件管理在手机宽度可渲染', (tester) async {
    await _pumpAt(tester, const AdminFilesScreen(), [
      adminFilesProvider.overrideWith(_FakeFiles.new),
    ], const Size(390, 844));
  });

  testWidgets('个人中心在手机宽度可渲染', (tester) async {
    await _pumpAt(tester, const AdminPersonalScreen(), [
      adminPersonalProvider.overrideWith(_FakePersonal.new),
    ], const Size(390, 844));
  });

  testWidgets('聚合数据在手机宽度可渲染', (tester) async {
    await _pumpAt(tester, const AdminInsightScreen(), [
      adminInsightProvider.overrideWith(_FakeInsight.new),
    ], const Size(390, 844));
  });
}
