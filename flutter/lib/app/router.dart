import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/i18n/l10n.dart';

import '../features/article/article_screen.dart';
import '../features/auth/forgot_password_screen.dart';
import '../features/admin/admin_home_screen.dart';
import '../features/admin/blogs/blog_edit_screen.dart';
import '../features/admin/blogs/blogs_screen.dart';
import '../features/admin/comments/comments_screen.dart';
import '../features/admin/dashboard/dashboard_screen.dart';
import '../features/admin/docs/docs_screen.dart';
import '../features/admin/essays/essay_edit_screen.dart';
import '../features/admin/essays/essays_screen.dart';
import '../features/admin/files/files_screen.dart';
import '../features/admin/gate.dart';
import '../features/admin/insight/insight_screen.dart';
import '../features/admin/links/links_screen.dart';
import '../features/admin/personal/personal_screen.dart';
import '../features/admin/projects/projects_screen.dart';
import '../features/admin/taxonomy/tags_screen.dart';
import '../features/admin/taxonomy/types_screen.dart';
import '../features/admin/users/users_screen.dart';
import '../features/admin/visitors/visitors_screen.dart';
import '../data/model/blog.dart';
import '../data/model/chat.dart';
import '../data/model/essay.dart';
import '../features/chat/chat_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/register_screen.dart';
import '../features/bookmark/bookmarks_screen.dart';
import '../features/docs/doc_preview_screen.dart';
import '../features/docs/doc_reader_screen.dart';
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
import '../features/settings/font_picker_screen.dart';
import '../features/settings/language_screen.dart';
import '../features/settings/sessions_screen.dart';
import '../features/settings/settings_screen.dart';
import 'app_shell.dart';

final Provider<GoRouter> routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/',
    routes: <RouteBase>[
      StatefulShellRoute(
        builder: (context, state, shell) => AppShell(shell: shell),
        navigatorContainerBuilder: (context, shell, children) =>
            BranchTransitionContainer(
              currentIndex: shell.currentIndex,
              children: children,
            ),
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
        path: '/admin',
        builder: (context, state) => const AdminGate(child: AdminHomeScreen()),
        routes: <RouteBase>[
          GoRoute(
            path: 'dashboard',
            builder: (context, state) =>
                const AdminGate(child: AdminDashboardScreen()),
          ),
          GoRoute(
            path: 'visitors',
            builder: (context, state) =>
                const AdminGate(child: AdminVisitorsScreen()),
          ),
          GoRoute(
            path: 'essays',
            builder: (context, state) =>
                const AdminGate(child: AdminEssaysScreen()),
            routes: <RouteBase>[
              GoRoute(
                path: 'new',
                builder: (context, state) =>
                    const AdminGate(child: AdminEssayEditScreen()),
              ),
              GoRoute(
                path: ':id/edit',
                builder: (context, state) {
                  final id = int.tryParse(state.pathParameters['id'] ?? '');
                  final extra = state.extra;
                  return AdminGate(
                    child: AdminEssayEditScreen(
                      id: id,
                      initial: extra is Essay ? extra : null,
                    ),
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: 'blogs',
            builder: (context, state) =>
                const AdminGate(child: AdminBlogsScreen()),
            routes: <RouteBase>[
              GoRoute(
                path: 'new',
                builder: (context, state) =>
                    const AdminGate(child: AdminBlogEditScreen()),
              ),
              GoRoute(
                path: ':id/edit',
                builder: (context, state) {
                  final id = int.tryParse(state.pathParameters['id'] ?? '');
                  final extra = state.extra;
                  return AdminGate(
                    child: AdminBlogEditScreen(
                      id: id,
                      initial: extra is Blog ? extra : null,
                    ),
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: 'comments',
            builder: (context, state) =>
                const AdminGate(child: AdminCommentsScreen()),
          ),
          GoRoute(
            path: 'docs',
            builder: (context, state) =>
                const AdminGate(child: AdminDocsScreen()),
          ),
          GoRoute(
            path: 'tags',
            builder: (context, state) =>
                const AdminGate(child: AdminTagsScreen()),
          ),
          GoRoute(
            path: 'types',
            builder: (context, state) =>
                const AdminGate(child: AdminTypesScreen()),
          ),
          GoRoute(
            path: 'links',
            builder: (context, state) =>
                const AdminGate(child: AdminLinksScreen()),
          ),
          GoRoute(
            path: 'projects',
            builder: (context, state) =>
                const AdminGate(child: AdminProjectsScreen()),
          ),
          GoRoute(
            path: 'files',
            builder: (context, state) =>
                const AdminGate(child: AdminFilesScreen()),
          ),
          GoRoute(
            path: 'personal',
            builder: (context, state) =>
                const AdminGate(child: AdminPersonalScreen()),
          ),
          GoRoute(
            path: 'users',
            builder: (context, state) =>
                const AdminGate(child: AdminUsersScreen()),
          ),
          GoRoute(
            path: 'insight',
            builder: (context, state) =>
                const AdminGate(child: AdminInsightScreen()),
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
        path: '/chat/public',
        builder: (context, state) => const ChatPublicConversationScreen(),
      ),
      GoRoute(
        path: '/chat/:userId',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['userId'] ?? '');
          if (id == null) {
            return PlaceholderScreen(title: context.tr('会话不存在'));
          }
          final extra = state.extra;
          return ChatConversationScreen(
            userId: id,
            initialUser: extra is ChatUser ? extra : null,
          );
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
            return PlaceholderScreen(title: context.tr('文章不存在'));
          }
          return ArticleScreen(id: id);
        },
      ),
      GoRoute(
        path: '/essays/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          if (id == null) {
            return PlaceholderScreen(title: context.tr('随笔不存在'));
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
            title: query['title'] ?? context.tr('文库'),
            docId: query['docId'],
          );
        },
      ),
      GoRoute(
        path: '/docs/reader',
        builder: (context, state) {
          final query = state.uri.queryParameters;
          return DocReaderScreen(
            docId: query['docId'] ?? '',
            title: query['title'] ?? context.tr('文库'),
            type: query['type'] ?? '',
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
        path: '/settings/language',
        builder: (context, state) => const LanguageScreen(),
      ),
      GoRoute(
        path: '/settings/font',
        builder: (context, state) => const FontPickerScreen(),
      ),
      GoRoute(
        path: '/settings/data',
        builder: (context, state) => const DataManagementScreen(),
      ),
    ],
    errorBuilder: (context, state) => PlaceholderScreen(
      title: context.tr('页面不存在'),
      note: state.uri.toString(),
    ),
  );
  ref.onDispose(router.dispose);
  return router;
});
