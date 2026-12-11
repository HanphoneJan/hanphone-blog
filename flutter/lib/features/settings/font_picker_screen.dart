import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/l10n.dart';
import '../../core/platform/font_catalog.dart';
import '../../core/settings/app_settings.dart';
import '../../ui/components/search_field.dart';

/// 字体选择：默认 + 系统字体目录 + 手填字体名。
class FontPickerScreen extends ConsumerStatefulWidget {
  const FontPickerScreen({super.key});

  @override
  ConsumerState<FontPickerScreen> createState() => _FontPickerScreenState();
}

class _FontPickerScreenState extends ConsumerState<FontPickerScreen> {
  final TextEditingController _search = TextEditingController();
  final TextEditingController _custom = TextEditingController();
  List<String>? _fonts;
  String _keyword = '';

  @override
  void initState() {
    super.initState();
    FontCatalog.load().then((fonts) {
      if (mounted) setState(() => _fonts = fonts);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _custom.dispose();
    super.dispose();
  }

  Future<void> _select(String? family) async {
    await ref.read(appSettingsProvider.notifier).updateTheme(
      (theme) => theme.copyWith(
        fontFamily: family,
        clearFontFamily: family == null,
      ),
    );
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(
      appSettingsProvider.select((settings) => settings.theme.fontFamily),
    );
    final all = _fonts ?? const <String>[];
    final keyword = _keyword.trim().toLowerCase();
    final filtered = keyword.isEmpty
        ? all
        : all
              .where((font) => font.toLowerCase().contains(keyword))
              .toList(growable: false);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('字体'))),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SearchField(
              controller: _search,
              onChanged: (value) => setState(() => _keyword = value),
              placeholder: context.tr('搜索系统字体'),
            ),
          ),
          ListTile(
            leading: Icon(
              current == null ? Icons.check_circle_outlined : Icons.circle_outlined,
              color: current == null ? Theme.of(context).colorScheme.primary : null,
            ),
            title: Text(context.tr('系统默认')),
            subtitle: Text(context.tr('跟随系统字体与中文回退')),
            onTap: () => _select(null),
          ),
          if (_fonts == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            for (final font in filtered)
              ListTile(
                leading: Icon(
                  current == font
                      ? Icons.check_circle_outlined
                      : Icons.circle_outlined,
                  color: current == font
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                title: Text(
                  font,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: font),
                ),
                subtitle: Text(
                  'Aa 云林有风',
                  style: TextStyle(fontFamily: font),
                ),
                onTap: () => _select(font),
              ),
          const Divider(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: <Widget>[
                Text(
                  context.tr('手动输入字体名称'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                TextField(
                  controller: _custom,
                  decoration: InputDecoration(
                    hintText: context.tr('例如：Noto Sans CJK SC'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onSubmitted: (value) {
                    final family = value.trim();
                    if (family.isNotEmpty) _select(family);
                  },
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () {
                      final family = _custom.text.trim();
                      if (family.isNotEmpty) _select(family);
                    },
                    child: Text(context.tr('使用该字体')),
                  ),
                ),
                Text(
                  context.tr('若系统未安装该字体，会自动回退到默认中文字体。'),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.outline,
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
