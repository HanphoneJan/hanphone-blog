import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/config.dart';
import '../../core/i18n/l10n.dart';
import '../../core/platform/link_opener.dart';
import '../../core/platform/platform_capabilities.dart';
import '../../core/settings/app_settings.dart';
import '../../core/update/update_service.dart';
import '../../ui/components/content_width.dart';

/// 设置页：入口列表（外观 / 数据管理 / 登录设备 / 检查更新 + 启动检查开关）+ 关于 + 退出登录。
///
/// 对齐原生 `SettingsScreen.kt`：卡片圆角 12、elevation 1，页面 padding 16、间距 20；
/// 行样式为「标题 bodyLarge + 描述 labelSmall + 箭头」，无前导图标。
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _checking = false;

  /// 二次确认；确认后弹窗保持打开并显示「退出中…」，与原生一致。
  Future<void> _confirmLogout() async {
    var loggingOut = false;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: !loggingOut,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          return AlertDialog(
            title: Text(context.tr('退出登录？')),
            content: Text(context.tr('退出后需要重新登录才能聊天、评论，并同步收藏与通知。')),
            actions: <Widget>[
              TextButton(
                onPressed: loggingOut
                    ? null
                    : () => Navigator.of(dialogContext).pop(false),
                child: Text(context.tr('取消')),
              ),
              TextButton(
                onPressed: loggingOut
                    ? null
                    : () async {
                        setDialogState(() => loggingOut = true);
                        try {
                          await ref
                              .read(authControllerProvider.notifier)
                              .signOut();
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop(true);
                          }
                        } catch (error) {
                          if (!dialogContext.mounted) return;
                          setDialogState(() => loggingOut = false);
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            SnackBar(
                              content: Text(
                                L10n.tr('退出登录失败：{error}', {'error': error}),
                              ),
                            ),
                          );
                        }
                      },
                child: Text(
                  loggingOut ? context.tr('退出中…') : context.tr('退出登录'),
                ),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(L10n.tr('已退出登录'))));
    if (context.canPop()) context.pop();
  }

  Future<void> _checkUpdate() async {
    if (_checking) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _checking = true);
    try {
      final release = await ref
          .read(updateServiceProvider)
          .check(AppConfig.version);
      if (!mounted) return;
      if (release == null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              context.tr('已是最新版本 v{version}', {'version': AppConfig.version}),
            ),
          ),
        );
        return;
      }
      final platform = PlatformCapabilities.forCurrent().platform;
      final suffix = switch (platform) {
        HostPlatform.android => '.apk',
        HostPlatform.linux => '.deb',
        HostPlatform.windows => '.zip',
        HostPlatform.macOS => '.dmg',
        _ => null,
      };
      final url = suffix == null
          ? release.htmlUrl
          : (release.assetUrlFor(suffix: suffix, arch: currentAbiName()) ??
                release.htmlUrl);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            context.tr('发现新版本 v{version}', {'version': release.version}),
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 360),
            child: SingleChildScrollView(
              child: Text(
                (release.body ?? '').trim().isEmpty
                    ? context.tr('暂无更新说明')
                    : release.body!.trim(),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.tr('稍后')),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                if (url != null && url.isNotEmpty) {
                  ref.read(linkOpenerProvider).open(Uri.parse(url));
                }
              },
              child: Text(context.tr('前往下载')),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(context.tr('检查更新失败：{error}', {'error': error}))),
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _openLink(String url) async {
    final opened = await ref.read(linkOpenerProvider).open(Uri.parse(url));
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('无法打开链接：{url}', {'url': url}))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authControllerProvider);
    final loggedIn = session?.user != null;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final autoCheck = ref.watch(
      appSettingsProvider.select((settings) => settings.autoCheckUpdate),
    );
    final locale = ref.watch(
      appSettingsProvider.select((settings) => settings.locale),
    );
    final languageLabel = switch (locale) {
      'en' => 'English',
      'zh' => '简体中文',
      _ => context.tr('跟随系统'),
    };

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('设置'))),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: <Widget>[
          ContentWidth(
            maxWidth: 760,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 20,
              children: <Widget>[
                // ===== 设置项入口 =====
                Card(
                  child: Column(
                    children: <Widget>[
                      _SettingsRow(
                        title: context.tr('外观'),
                        description: context.tr('主题 · 颜色 · 字体 · 动画 · 背景'),
                        onTap: () => context.push('/settings/appearance'),
                      ),
                      _CardDivider(),
                      _SettingsRow(
                        title: context.tr('语言'),
                        description: languageLabel,
                        onTap: () => context.push('/settings/language'),
                      ),
                      _CardDivider(),
                      _SettingsRow(
                        title: context.tr('数据管理'),
                        description: context.tr('各页缓存占用与清理'),
                        onTap: () => context.push('/settings/data'),
                      ),
                      // 登录设备：未登录时不显示（连同分隔线一起省略）
                      if (loggedIn) ...<Widget>[
                        _CardDivider(),
                        _SettingsRow(
                          title: context.tr('登录设备'),
                          description: context.tr('查看并下线其他设备'),
                          onTap: () => context.push('/sessions'),
                        ),
                      ],
                      _CardDivider(),
                      _SettingsRow(
                        title: context.tr('检查更新'),
                        description: _checking
                            ? context.tr('检查中…')
                            : context.tr('当前 v{version}', {
                                'version': AppConfig.version,
                              }),
                        onTap: _checking ? null : _checkUpdate,
                      ),
                      _CardDivider(),
                      _SettingsSwitchRow(
                        title: context.tr('启动时检查更新'),
                        description: context.tr('打开 App 时自动检查并提示新版本'),
                        value: autoCheck,
                        onChanged: (value) => ref
                            .read(appSettingsProvider.notifier)
                            .setAutoCheckUpdate(value),
                      ),
                    ],
                  ),
                ),

                // ===== 关于 =====
                Text(
                  context.tr('关于'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Card(
                  child: Column(
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          spacing: 12,
                          children: <Widget>[
                            ClipOval(
                              child: Image.asset(
                                'assets/tray_icon.png',
                                width: 44,
                                height: 44,
                                fit: BoxFit.cover,
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    context.tr('云林有风'),
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    context.tr('Flutter 多端客户端 · 记录与分享'),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      _CardDivider(),
                      _AboutLinkRow(
                        title: context.tr('访问博客网站'),
                        subtitle: 'hanphone.cn',
                        onTap: () => _openLink(AppConfig.siteBase),
                      ),
                      _CardDivider(),
                      _AboutLinkRow(
                        title: context.tr('作者 GitHub'),
                        subtitle: 'HanphoneJan',
                        onTap: () =>
                            _openLink('https://github.com/HanphoneJan'),
                      ),
                      _CardDivider(),
                      _AboutLinkRow(
                        title: context.tr('隐私政策'),
                        onTap: () => context.push('/legal/privacy'),
                      ),
                      _CardDivider(),
                      _AboutLinkRow(
                        title: context.tr('服务条款'),
                        onTap: () => context.push('/legal/terms'),
                      ),
                      _CardDivider(),
                      _AboutLinkRow(
                        title: context.tr('关于本站'),
                        onTap: () => _openLink('${AppConfig.siteBase}/about/'),
                      ),
                    ],
                  ),
                ),

                // ===== 退出登录（仅登录后显示）=====
                if (loggedIn)
                  Center(
                    child: OutlinedButton.icon(
                      onPressed: _confirmLogout,
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: Text(context.tr('退出登录')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.onSurfaceVariant,
                        disabledForegroundColor: scheme.onSurfaceVariant
                            .withValues(alpha: 0.6),
                        side: BorderSide(
                          color: scheme.outline.withValues(alpha: 0.5),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Divider(
      height: 1,
      thickness: 0.5,
      indent: 16,
      endIndent: 16,
      color: scheme.outline.withValues(alpha: 0.12),
    );
  }
}

/// 设置项入口行：标题 + 描述 + 箭头（无前导图标）。
class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.title,
    required this.description,
    this.onTap,
  });

  final String title;
  final String description;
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: theme.textTheme.bodyLarge),
                  Text(
                    description,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 22, color: scheme.outline),
          ],
        ),
      ),
    );
  }
}

/// 设置开关行：整行可点，右侧 Switch。
class _SettingsSwitchRow extends StatelessWidget {
  const _SettingsSwitchRow({
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          spacing: 12,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: theme.textTheme.bodyLarge),
                  Text(
                    description,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// 关于区链接行：标题 + 副标题（可省略）+ 箭头。
class _AboutLinkRow extends StatelessWidget {
  const _AboutLinkRow({
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = subtitle ?? '';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          spacing: 8,
          children: <Widget>[
            Expanded(child: Text(title, style: theme.textTheme.bodyLarge)),
            if (text.isNotEmpty)
              Text(
                text,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.outline,
                ),
              ),
            Icon(Icons.chevron_right_rounded, size: 22, color: scheme.outline),
          ],
        ),
      ),
    );
  }
}
