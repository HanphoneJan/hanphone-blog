import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/platform/link_opener.dart';
import '../../core/utils/url.dart';
import '../../data/model/project.dart';
import '../../data/repo/explore_repository.dart';
import '../../ui/components/app_skeleton.dart';
import '../../ui/components/app_state_views.dart';
import '../../ui/components/content_width.dart';
import '../../ui/components/remote_image.dart';
import '../../ui/components/search_field.dart';
import '../../ui/components/section_header.dart';
import '../../ui/components/user_widgets.dart';

final FutureProvider<List<Project>> projectsProvider =
    FutureProvider.autoDispose<List<Project>>(
      (ref) => ref.watch(projectRepositoryProvider).all(),
    );

/// 类型展示名（与原生 `PROJECT_TYPE_NAMES` 一致）。
const Map<int, String> _projectTypeNames = <int, String>{
  1: '完整项目',
  2: '工具箱',
  3: '小游戏',
  4: '小练习',
};

/// 项目页：搜索 + 按类型分组（完整项目大卡片，其余双列/宽屏三列小卡片）。
///
/// 对齐原生 `ProjectsScreen`：搜索条件只保留在页面内，离开页面即丢弃。
class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Project> _filtered(List<Project> projects) {
    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? projects.toList(growable: false)
        : projects
              .where(
                (project) =>
                    project.title.toLowerCase().contains(query) ||
                    project.content.toLowerCase().contains(query) ||
                    project.techs.toLowerCase().contains(query),
              )
              .toList(growable: false);
    return filtered.toList()..sort(_compareProjects);
  }

  /// 推荐优先，其次保持后端 id 倒序。
  int _compareProjects(Project a, Project b) {
    if (a.recommend != b.recommend) return a.recommend ? -1 : 1;
    return b.id.compareTo(a.id);
  }

  Future<void> _refresh() async {
    try {
      await ref.read(projectRepositoryProvider).refresh();
    } catch (_) {
      // 刷新失败交给 provider 的错误态展示。
    }
    if (!mounted) return;
    ref.invalidate(projectsProvider);
    try {
      await ref.read(projectsProvider.future);
    } catch (_) {
      // 同上。
    }
  }

  Future<void> _open(Project project) async {
    final raw = project.url?.trim() ?? '';
    if (raw.isEmpty) {
      _toast(context.tr('该项目暂未提供链接'));
      return;
    }
    final uri = Uri.tryParse(normalizeHttpUrl(raw));
    if (uri == null) {
      _toast(context.tr('项目链接无效'));
      return;
    }
    final openFailed = context.tr('无法打开项目链接');
    final opened = await ref.read(linkOpenerProvider).open(uri);
    if (!opened) _toast(openFailed);
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(projectsProvider);
    final projects = async.value ?? const <Project>[];
    final filtered = _filtered(projects);

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('项目'))),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: ContentWidth(
                maxWidth: 980,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: SearchField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  placeholder: context.tr('搜索项目标题、内容或技术栈…'),
                ),
              ),
            ),
            if (async.isLoading && projects.isEmpty)
              const SliverToBoxAdapter(child: _ProjectsSkeleton())
            else if (async.hasError && projects.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: AppErrorView(
                    message: async.error.toString(),
                    onRetry: () => ref.invalidate(projectsProvider),
                  ),
                ),
              )
            else if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: AppEmptyView(
                    message: _query.trim().isEmpty
                        ? context.tr('暂无项目')
                        : context.tr('未找到相关项目'),
                  ),
                ),
              )
            else
              ..._groupSlivers(context, filtered),
          ],
        ),
      ),
    );
  }

  List<Widget> _groupSlivers(BuildContext context, List<Project> filtered) {
    final columns = MediaQuery.sizeOf(context).width >= 900 ? 3 : 2;
    final slivers = <Widget>[];
    for (final type in const <int>[1, 2, 3, 4]) {
      final items = filtered
          .where((project) => project.type == type)
          .toList(growable: false);
      if (items.isEmpty) continue;

      slivers.add(
        SliverToBoxAdapter(
          child: ContentWidth(
            maxWidth: 980,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: SectionHeader(
              title: context.tr(_projectTypeNames[type] ?? '项目'),
            ),
          ),
        ),
      );

      if (type == 1) {
        slivers.add(
          SliverList.builder(
            itemCount: items.length,
            itemBuilder: (context, index) => ContentWidth(
              maxWidth: 980,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _LargeProjectCard(
                project: items[index],
                onTap: () => _open(items[index]),
              ),
            ),
          ),
        );
      } else {
        final rows = <List<Project>>[
          for (var start = 0; start < items.length; start += columns)
            items.sublist(
              start,
              start + columns > items.length ? items.length : start + columns,
            ),
        ];
        slivers.add(
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) => ContentWidth(
              maxWidth: 980,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (var column = 0; column < columns; column++) ...<Widget>[
                    if (column > 0) const SizedBox(width: 12),
                    Expanded(
                      child: column < rows[index].length
                          ? _SmallProjectCard(
                              project: rows[index][column],
                              onTap: () => _open(rows[index][column]),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }
    }
    return slivers;
  }
}

/// 完整项目大卡片：左侧 128×132 全出血图 + 右侧标题/描述/技术栈。
class _LargeProjectCard extends StatelessWidget {
  const _LargeProjectCard({required this.project, required this.onTap});

  final Project project;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final picture = project.picUrl?.trim() ?? '';
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 128,
              height: 132,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (picture.isNotEmpty)
                    RemoteImage(
                      url: picture,
                      width: 128,
                      height: 132,
                      borderRadius: 0,
                    )
                  else
                    ColoredBox(color: scheme.surfaceContainerHigh),
                  if (project.recommend)
                    const Positioned(left: 6, top: 6, child: _RecommendBadge()),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      project.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (project.content.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        project.content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                    ],
                    if (project.techList.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      _TechChips(techs: project.techList),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 小卡片（工具箱/小游戏/小练习）：108 高全宽图 + 标题/描述/技术栈。
class _SmallProjectCard extends StatelessWidget {
  const _SmallProjectCard({required this.project, required this.onTap});

  final Project project;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final picture = project.picUrl?.trim() ?? '';
    return Card(
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: 108,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (picture.isNotEmpty)
                    RemoteImage(
                      url: picture,
                      width: double.infinity,
                      height: 108,
                      borderRadius: 0,
                    )
                  else
                    ColoredBox(color: scheme.surfaceContainerHigh),
                  if (project.recommend)
                    const Positioned(
                      right: 6,
                      top: 6,
                      child: _RecommendBadge(),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    project.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (project.content.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      project.content,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ],
                  if (project.techList.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 6),
                    _TechChips(techs: project.techList),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 推荐角标：primary 胶囊 + 金色星 + 白字（对齐原生 `RecommendBadge`）。
class _RecommendBadge extends StatelessWidget {
  const _RecommendBadge();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const RecommendStar(size: 11),
          const SizedBox(width: 3),
          Text(
            context.tr('推荐'),
            style: theme.textTheme.labelSmall?.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// 技术栈标签：全部展示，自动换行（对齐原生 `TechChips`）。
class _TechChips extends StatelessWidget {
  const _TechChips({required this.techs});

  final List<String> techs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        for (final tech in techs)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              tech,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
      ],
    );
  }
}

/// 首载骨架：分组标题 + 两张完整项目大卡片 + 双列小卡片（对齐原生）。
class _ProjectsSkeleton extends StatelessWidget {
  const _ProjectsSkeleton();

  @override
  Widget build(BuildContext context) {
    final columns = MediaQuery.sizeOf(context).width >= 900 ? 3 : 2;
    return ContentWidth(
      maxWidth: 980,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SkeletonBox(width: 96, height: 18, radius: 4),
          const SizedBox(height: 12),
          for (var index = 0; index < 2; index++) ...<Widget>[
            Card(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const SkeletonBox(width: 128, height: 132, radius: 0),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const FractionallySizedBox(
                            widthFactor: 0.8,
                            child: SkeletonBox(height: 16, radius: 4),
                          ),
                          const SizedBox(height: 8),
                          const FractionallySizedBox(
                            widthFactor: 0.95,
                            child: SkeletonBox(height: 11, radius: 4),
                          ),
                          const SizedBox(height: 6),
                          const FractionallySizedBox(
                            widthFactor: 0.6,
                            child: SkeletonBox(height: 11, radius: 4),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: const <Widget>[
                              SkeletonBox(width: 44, height: 18, radius: 4),
                              SizedBox(width: 6),
                              SkeletonBox(width: 36, height: 18, radius: 4),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 2),
          const SkeletonBox(width: 96, height: 18, radius: 4),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (var column = 0; column < columns; column++) ...<Widget>[
                if (column > 0) const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const <Widget>[
                      SkeletonBox(height: 108, radius: 0),
                      SizedBox(height: 10),
                      FractionallySizedBox(
                        widthFactor: 0.8,
                        child: SkeletonBox(height: 14, radius: 4),
                      ),
                      SizedBox(height: 8),
                      FractionallySizedBox(
                        widthFactor: 0.9,
                        child: SkeletonBox(height: 10, radius: 4),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
