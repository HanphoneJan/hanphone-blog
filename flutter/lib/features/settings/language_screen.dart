import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/settings/app_settings.dart';

class LanguageScreen extends ConsumerWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(
      appSettingsProvider.select((settings) => settings.locale),
    );
    Future<void> select(String? value) async {
      await ref.read(appSettingsProvider.notifier).setLocale(value);
      if (context.mounted) context.pop();
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('语言'))),
      body: ListView(
        children: <Widget>[
          ListTile(
            leading: Icon(
              locale == null ? Icons.check_circle_outlined : Icons.circle_outlined,
              color: locale == null
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
            title: Text(context.tr('跟随系统')),
            onTap: () => select(null),
          ),
          ListTile(
            leading: Icon(
              locale == 'zh' ? Icons.check_circle_outlined : Icons.circle_outlined,
              color: locale == 'zh'
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
            title: const Text('简体中文'),
            onTap: () => select('zh'),
          ),
          ListTile(
            leading: Icon(
              locale == 'en' ? Icons.check_circle_outlined : Icons.circle_outlined,
              color: locale == 'en'
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
            title: const Text('English'),
            onTap: () => select('en'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              context.tr('语言切换会立即生效；部分后台页面仍在逐步翻译。'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
