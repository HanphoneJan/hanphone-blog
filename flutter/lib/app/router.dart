import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/home/home_screen.dart';
import '../features/placeholder/placeholder_screen.dart';
import 'app_shell.dart';

final Provider<GoRouter> routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/essays',
                builder: (context, state) => const PlaceholderScreen(
                  title: '随笔',
                  note: 'M1 实现：朋友圈式列表、九宫格图片与评论',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/me',
                builder: (context, state) => const PlaceholderScreen(
                  title: '我的',
                  note: 'M2 实现：登录、资料、通知、收藏',
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/search',
        builder: (context, state) => const PlaceholderScreen(
          title: '搜索',
          note: 'M1 实现：类型筛选、防抖与结果高亮',
        ),
      ),
      GoRoute(
        path: '/blog/:id',
        builder: (context, state) => PlaceholderScreen(
          title: '文章 #${state.pathParameters['id'] ?? ''}',
          note: 'M1 实现：正文、评论、点赞、收藏与相关推荐',
        ),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const PlaceholderScreen(
          title: '设置',
          note: 'M2 / M3 实现：外观、数据管理与检查更新',
        ),
      ),
    ],
    errorBuilder: (context, state) => PlaceholderScreen(
      title: '页面不存在',
      note: state.uri.toString(),
    ),
  );
  ref.onDispose(router.dispose);
  return router;
});
