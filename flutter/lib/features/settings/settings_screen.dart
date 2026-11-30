import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/config.dart';
import '../../core/platform/link_opener.dart';
import '../../core/platform/platform_capabilities.dart';
import '../../core/update/update_service.dart';
import '../../ui/components/content_width.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authControllerProvider);
    final loggedIn = session?.user != null;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: <Widget>[
          ContentWidth(
            maxWidth: 760,
            child: _Card(
              children: <Widget>[
                _Row(
                  icon: Icons.info_outline_rounded,
                  label: '版本',
                  trailing: Text(
                    'v${AppConfig.version}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (PlatformCapabilities.forCurrent().isDesktop)
                  _Row(
                    icon: Icons.system_update_alt_rounded,
                    label: '检查更新',
                    trailing: Text(
                      '当前 v${AppConfig.version}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    onTap: () => _checkUpdate(context, ref),
                  ),
                if (loggedIn)
                  _Row(
                    icon: Icons.devices_other_rounded,
                    label: '登录设备',
                    onTap: () => context.push('/sessions'),
                  ),
                _Row(
                  icon: Icons.public_rounded,
                  label: '关于本站',
                  onTap: () => ref
                      .read(linkOpenerProvider)
                      .open(Uri.parse('${AppConfig.siteBase}/about')),
                ),
                _Row(
                  icon: Icons.privacy_tip_outlined,
                  label: '隐私政策',
                  onTap: () => ref
                      .read(linkOpenerProvider)
                      .open(Uri.parse('${AppConfig.siteBase}/privacy')),
                ),
                _Row(
                  icon: Icons.description_outlined,
                  label: '服务条款',
                  onTap: () => ref
                      .read(linkOpenerProvider)
                      .open(Uri.parse('${AppConfig.siteBase}/terms')),
                ),
              ],
            ),
          ),
          if (loggedIn) ...<Widget>[
            const SizedBox(height: 16),
            ContentWidth(
              maxWidth: 760,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('退出登录'),
                      content: const Text('退出后需要重新登录才能评论、收藏与接收通知。'),
                      actions: <Widget>[
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(false),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          child: const Text('退出'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed != true) return;
                  await ref.read(authControllerProvider.notifier).signOut();
                },
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('退出登录'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.error,
                  minimumSize: const Size.fromHeight(42),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Center(
            child: Text(
              '云林有风 · 多端客户端',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            ?trailing,
            if (onTap != null)
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> _checkUpdate(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    const SnackBar(
      content: Text('正在检查更新…'),
      duration: Duration(seconds: 1),
    ),
  );
  try {
    final release =
        await ref.read(updateServiceProvider).check(AppConfig.version);
    if (!context.mounted) return;
    if (release == null) {
      messenger.showSnackBar(
        SnackBar(content: Text('已是最新版本 v${AppConfig.version}')),
      );
      return;
    }
    final platform = PlatformCapabilities.forCurrent().platform;
    final suffix = switch (platform) {
      HostPlatform.linux => '.deb',
      HostPlatform.windows => '.zip',
      HostPlatform.macOS => '.dmg',
      _ => '',
    };
    final url = release.assetUrl(suffix: suffix) ?? release.htmlUrl;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('发现新版本 v${release.version}'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: SingleChildScrollView(
            child: Text(
              (release.body ?? '').trim().isEmpty
                  ? '暂无更新说明'
                  : release.body!.trim(),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('稍后'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              if (url != null && url.isNotEmpty) {
                ref.read(linkOpenerProvider).open(Uri.parse(url));
              }
            },
            child: const Text('前往下载'),
          ),
        ],
      ),
    );
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text('检查更新失败：$error')),
    );
  }
}
