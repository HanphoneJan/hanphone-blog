import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import 'admin_scaffold.dart';
import 'widgets.dart';

class AdminHomeScreen extends StatelessWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AdminScaffold(
      title: context.tr('管理中心'),
      child: ListView(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              context.tr('内容发布后网页详情页与列表通过 ISR 自动更新（通常 5 分钟内）；无需重新构建部署。'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          AdminSectionTitle(context.tr('内容')),
          _Entry(
            icon: Icons.edit_note_outlined,
            title: context.tr('随笔'),
            subtitle: context.tr('发布 / 编辑 / 附件上传'),
            onTap: () => context.push('/admin/essays'),
          ),
          _Entry(
            icon: Icons.description_outlined,
            title: context.tr('博客'),
            subtitle: context.tr('列表管理 · Markdown 编辑'),
            onTap: () => context.push('/admin/blogs'),
          ),
          _Entry(
            icon: Icons.mail_outline,
            title: context.tr('评论'),
            subtitle: context.tr('查看与删除'),
            onTap: () => context.push('/admin/comments'),
          ),
          _Entry(
            icon: Icons.folder_outlined,
            title: context.tr('文库'),
            subtitle: context.tr('文件 · 教程 · 参考资料'),
            onTap: () => context.push('/admin/docs'),
          ),
          AdminSectionTitle(context.tr('分类与链接')),
          _Entry(
            icon: Icons.book_outlined,
            title: context.tr('标签'),
            subtitle: context.tr('增删改 · 关联文章数'),
            onTap: () => context.push('/admin/tags'),
          ),
          _Entry(
            icon: Icons.category_outlined,
            title: context.tr('分类'),
            subtitle: context.tr('增删改 · 分类图'),
            onTap: () => context.push('/admin/types'),
          ),
          _Entry(
            icon: Icons.share_outlined,
            title: context.tr('友链'),
            subtitle: context.tr('审核 / 推荐 / 编辑'),
            onTap: () => context.push('/admin/links'),
          ),
          _Entry(
            icon: Icons.build_outlined,
            title: context.tr('项目'),
            subtitle: context.tr('作品展示维护'),
            onTap: () => context.push('/admin/projects'),
          ),
          AdminSectionTitle(context.tr('站点')),
          _Entry(
            icon: Icons.insights_outlined,
            title: context.tr('站点概览'),
            subtitle: context.tr('访问 / 评论 / 点赞趋势'),
            onTap: () => context.push('/admin/dashboard'),
          ),
          _Entry(
            icon: Icons.travel_explore_outlined,
            title: context.tr('访客明细'),
            subtitle: context.tr('UV / PV · IP 归属地 · 清理'),
            onTap: () => context.push('/admin/visitors'),
          ),
          _Entry(
            icon: Icons.local_fire_department_outlined,
            title: context.tr('聚合数据'),
            subtitle: context.tr('立即采集热点与模型榜单'),
            onTap: () => context.push('/admin/insight'),
          ),
          _Entry(
            icon: Icons.folder_open_outlined,
            title: context.tr('文件管理'),
            subtitle: context.tr('浏览 · 上传 · 删除（admin-file）'),
            onTap: () => context.push('/admin/files'),
          ),
          _Entry(
            icon: Icons.account_circle_outlined,
            title: context.tr('个人中心'),
            subtitle: context.tr('站点资料 · 技能 · 作品 · MCP 密钥'),
            onTap: () => context.push('/admin/personal'),
          ),
          _Entry(
            icon: Icons.people_outline,
            title: context.tr('用户'),
            subtitle: context.tr('编辑 · 权限 · 重置密码 · 删除'),
            onTap: () => context.push('/admin/users'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: <Widget>[
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 19, color: scheme.primary),
          ),
          title: Text(title),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Icon(Icons.chevron_right_outlined, color: scheme.outline),
          onTap: onTap,
        ),
        const AdminDivider(),
      ],
    );
  }
}
