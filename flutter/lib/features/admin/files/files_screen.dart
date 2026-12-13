import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config.dart';
import '../../../core/i18n/l10n.dart';
import '../../../core/platform/link_opener.dart';
import '../../../core/utils/format.dart';
import '../../../data/model/file_entry.dart';
import '../admin_scaffold.dart';
import '../widgets.dart';
import 'files_controller.dart';

class AdminFilesScreen extends ConsumerStatefulWidget {
  const AdminFilesScreen({super.key});

  @override
  ConsumerState<AdminFilesScreen> createState() => _AdminFilesScreenState();
}

class _AdminFilesScreenState extends ConsumerState<AdminFilesScreen> {
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(adminFilesProvider);
    final controller = ref.read(adminFilesProvider.notifier);
    ref.listen<String?>(adminFilesProvider.select((value) => value.message), (
      previous,
      next,
    ) {
      if (next == null || next.isEmpty) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(next)));
    });

    final atRoot = state.path == null;
    return PopScope(
      canPop: atRoot,
      onPopInvokedWithResult: (didPop, result) async {
        if (!didPop) await controller.up();
      },
      child: AdminScaffold(
        title: context.tr('文件管理'),
        actions: <Widget>[
          TextButton.icon(
            onPressed: state.uploading || atRoot
                ? null
                : () async {
                    final files = await openFiles();
                    if (files.isNotEmpty) await controller.upload(files);
                  },
            icon: state.uploading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.upload_file_outlined, size: 18),
            label: Text(
              state.uploading ? context.tr('上传中…') : context.tr('上传'),
            ),
          ),
          TextButton(
            onPressed: state.creating
                ? null
                : () => _createDirectory(controller),
            child: Text(context.tr('新建文件夹')),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _Breadcrumb(path: state.path, onNavigate: controller.open),
            if (atRoot)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  context.tr('根目录只展示命名空间；请先进入一个命名空间再上传文件。'),
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: Theme.of(context).colorScheme.outline),
                ),
              ),
            if (state.error != null && state.items.isEmpty)
              AdminEmpty(state.error!)
            else if (state.loading && state.items.isEmpty)
              const AdminLoading()
            else if (state.items.isEmpty)
              AdminEmpty(context.tr('这个目录还是空的'))
            else
              Expanded(
                child: RefreshIndicator(
                  onRefresh: controller.refresh,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: state.items.length,
                    separatorBuilder: (context, index) => const AdminDivider(),
                    itemBuilder: (context, index) {
                      final entry = state.items[index];
                      return _FileRow(
                        entry: entry,
                        onOpen: () {
                          if (entry.isDirectory) {
                            controller.open(
                              state.path == null
                                  ? entry.name
                                  : '${state.path}/${entry.name}',
                            );
                          } else {
                            ref
                                .read(linkOpenerProvider)
                                .open(
                                  Uri.parse(_fileUrl(state.path, entry.name)),
                                );
                          }
                        },
                        onDelete: () async {
                          final ok = await confirmAdmin(
                            context,
                            title: entry.isDirectory
                                ? context.tr('删除文件夹')
                                : context.tr('删除文件'),
                            message: entry.isDirectory
                                ? (atRoot
                                      ? context.tr(
                                          '「{name}」是一个根级命名空间，删除会清空其中全部内容（所有附件/文档），且不可恢复。确定继续？',
                                          {'name': entry.name},
                                        )
                                      : context.tr(
                                          '将删除「{name}」及其中全部内容，且不可恢复。确定继续？',
                                          {'name': entry.name},
                                        ))
                                : context.tr('确定删除「{name}」？删除后不可恢复。', {
                                    'name': entry.name,
                                  }),
                            confirmText: context.tr('删除'),
                            destructive: true,
                          );
                          if (ok) await controller.delete(entry);
                        },
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _createDirectory(AdminFilesController controller) async {
    final path = ref.read(adminFilesProvider).path;
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (context) =>
            _CreateDirectoryPage(controller: controller, path: path),
      ),
    );
    if (created != true && mounted) {
      final message = ref.read(adminFilesProvider).message;
      if (message != null && message.isNotEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  String _fileUrl(String? namespace, String name) {
    final segments = <String>[
      ...?namespace?.split('/').where((part) => part.isNotEmpty),
      name,
    ];
    return '${AppConfig.fileBase}/${segments.map(Uri.encodeComponent).join('/')}';
  }
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({required this.path, required this.onNavigate});

  final String? path;
  final ValueChanged<String?> onNavigate;

  @override
  Widget build(BuildContext context) {
    final crumbs = <(String?, String)>[(null, context.tr('根目录'))];
    if (path != null && path!.isNotEmpty) {
      var acc = '';
      for (final segment in path!.split('/').where((part) => part.isNotEmpty)) {
        acc = acc.isEmpty ? segment : '$acc/$segment';
        crumbs.add((acc, segment));
      }
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: <Widget>[
          for (var index = 0; index < crumbs.length; index++) ...<Widget>[
            if (index > 0)
              Text(
                '/',
                style: TextStyle(color: Theme.of(context).colorScheme.outline),
              ),
            InkWell(
              onTap: index == crumbs.length - 1
                  ? null
                  : () => onNavigate(crumbs[index].$1),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  crumbs[index].$2,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: index == crumbs.length - 1
                        ? Theme.of(context).colorScheme.onSurface
                        : Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.entry,
    required this.onOpen,
    required this.onDelete,
  });

  final FileEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: <Widget>[
            Icon(
              entry.isDirectory ? Icons.folder_outlined : Icons.description_outlined,
              color: entry.isDirectory
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  Text(
                    entry.isDirectory
                        ? context.tr('文件夹')
                        : '${_size(entry.size)}${formatDateTime(entry.mtime).isEmpty ? '' : ' · ${formatDateTime(entry.mtime)}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            AdminRowMenu(<AdminMenuAction>[
              AdminMenuAction(context.tr('打开'), onTap: onOpen),
              AdminMenuAction(
                context.tr('删除'),
                onTap: onDelete,
                destructive: true,
              ),
            ]),
          ],
        ),
      ),
    );
  }

  String _size(int bytes) {
    if (bytes <= 0) return '0 Bytes';
    const units = <String>['Bytes', 'KB', 'MB', 'GB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return unit == 0
        ? '$bytes Bytes'
        : '${value.toStringAsFixed(2)} ${units[unit]}';
  }
}

/// 新建文件夹：整页（原先是弹窗，只有一个字段也要和后台其它表单一致）。
class _CreateDirectoryPage extends StatefulWidget {
  const _CreateDirectoryPage({required this.controller, required this.path});

  final AdminFilesController controller;
  final String? path;

  @override
  State<_CreateDirectoryPage> createState() => _CreateDirectoryPageState();
}

class _CreateDirectoryPageState extends State<_CreateDirectoryPage> {
  final TextEditingController _name = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _name.text.trim().isEmpty) return;
    setState(() => _saving = true);
    final ok = await widget.controller.createDirectory(_name.text);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return AdminFormPage(
      title: context.tr('新建文件夹'),
      onSave: _save,
      saving: _saving,
      saveText: context.tr('创建'),
      children: <Widget>[
        AdminField(
          controller: _name,
          label: context.tr('文件夹名称'),
          hint: context.tr('例如：essay-2026'),
        ),
        const SizedBox(height: 8),
        Text(
          widget.path == null
              ? context.tr('将创建在根目录下')
              : context.tr('将创建在 {path} 下', {'path': widget.path!}),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}
