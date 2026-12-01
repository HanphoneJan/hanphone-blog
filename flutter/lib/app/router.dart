import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/article/article_screen.dart';
import '../features/auth/forgot_password_screen.dart';
import '../features/chat/chat_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/bookmark/bookmarks_screen.dart';
import '../features/docs/doc_preview_screen.dart';
import '../features/docs/docs_screen.dart';
import '../features/friendlink/apply_friend_link_screen.dart';
import '../features/friendlink/friend_links_screen.dart';
import '../features/essay/essay_detail_screen.dart';
import '../features/essay/essays_screen.dart';
import '../features/home/home_screen.dart';
import '../features/hot/hot_screen.dart';
import '../features/legal/legal_screens.dart';
import '../features/message/messages_screen.dart';
import '../features/music/music_screen.dart';
import '../features/notification/notifications_screen.dart';
import '../features/placeholder/placeholder_screen.dart';
import '../features/profile/profile_edit_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/project/projects_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/appearance_screen.dart';
import '../features/settings/data_management_screen.dart';
import '../features/settings/sessions_screen.dart';
import '../features/settings/settings_screen.dart';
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
                builder: (context, state) => const EssaysScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/chat',
                builder: (context, state) => const ChatScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/me',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/search',
        builder: (context, state) => const SearchScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/me/edit',
        builder: (context, state) => const ProfileEditScreen(),
      ),
      GoRoute(
        path: '/chat/:userId',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['userId'] ?? '');
          if (id == null) {
            return const PlaceholderScreen(title: '会话不存在');
          }
          return ChatConversationScreen(userId: id);
        },
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/bookmarks',
        builder: (context, state) => const BookmarksScreen(),
      ),
      GoRoute(
        path: '/sessions',
        builder: (context, state) => const SessionsScreen(),
      ),
      GoRoute(
        path: '/legal/privacy',
        builder: (context, state) => const PrivacyPolicyScreen(),
      ),
      GoRoute(
        path: '/legal/terms',
        builder: (context, state) => const TermsScreen(),
      ),
      GoRoute(
        path: '/blog/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) {
            return const PlaceholderScreen(title: '文章不存在');
          }
          return ArticleScreen(id: id);
        },
      ),
      GoRoute(
        path: '/essays/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) {
            return const PlaceholderScreen(title: '随笔不存在');
          }
          return EssayDetailScreen(id: id);
        },
      ),
      GoRoute(path: '/hot', builder: (context, state) => const HotScreen()),
      GoRoute(path: '/music', builder: (context, state) => const MusicScreen()),
      GoRoute(
        path: '/messages',
        builder: (context, state) => const MessagesScreen(),
      ),
      GoRoute(
        path: '/friendlinks',
        builder: (context, state) => const FriendLinksScreen(),
      ),
      GoRoute(
        path: '/friendlinks/apply',
        builder: (context, state) => const ApplyFriendLinkScreen(),
      ),
      GoRoute(
        path: '/projects',
        builder: (context, state) => const ProjectsScreen(),
      ),
      GoRoute(path: '/docs', builder: (context, state) => const DocsScreen()),
      GoRoute(
        path: '/docs/preview',
        builder: (context, state) {
          final query = state.uri.queryParameters;
          return DocPreviewScreen(
            url: query['url'] ?? '',
            title: query['title'] ?? '文库',
            docId: query['docId'],
          );
        },
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/settings/appearance',
        builder: (context, state) => const AppearanceScreen(),
      ),
      GoRoute(
        path: '/settings/data',
        builder: (context, state) => const DataManagementScreen(),
      ),
    ],
    errorBuilder: (context, state) =>
        PlaceholderScreen(title: '页面不存在', note: state.uri.toString()),
  );
  ref.onDispose(router.dispose);
  return router;
});
