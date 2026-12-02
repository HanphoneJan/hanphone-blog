import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/l10n.dart';
import '../../../core/net/error_mapper.dart';
import '../../../data/model/file_entry.dart';
import '../../../data/repo/admin_repository.dart';

final NotifierProvider<AdminFilesController, AdminFilesState>
adminFilesProvider = NotifierProvider<AdminFilesController, AdminFilesState>(
  AdminFilesController.new,
);

class AdminFilesState {
  const AdminFilesState({
    this.path,
    this.items = const <FileEntry>[],
    this.loading = true,
    this.uploading = false,
    this.creating = false,
    this.error,
    this.message,
  });

  final String? path;
  final List<FileEntry> items;
  final bool loading;
  final bool uploading;
  final bool creating;
  final String? error;
  final String? message;

  AdminFilesState copyWith({
    String? path,
    bool clearPath = false,
    List<FileEntry>? items,
    bool? loading,
    bool? uploading,
    bool? creating,
    String? error,
    String? message,
    bool clearError = false,
    bool clearMessage = false,
  }) {
    return AdminFilesState(
      path: clearPath ? null : (path ?? this.path),
      items: items ?? this.items,
      loading: loading ?? this.loading,
      uploading: uploading ?? this.uploading,
      creating: creating ?? this.creating,
      error: clearError ? null : (error ?? this.error),
      message: clearMessage ? null : (message ?? this.message),
    );
  }
}

class AdminFilesController extends Notifier<AdminFilesState> {
  int _seq = 0;

  @override
  AdminFilesState build() {
    Future<void>.microtask(refresh);
    return const AdminFilesState();
  }

  Future<void> open(String? target) async {
    final normalized = (target ?? '').trim().replaceAll(RegExp(r'^/+|/+$'), '');
    final next = normalized.isEmpty ? null : normalized;
    if (next == state.path) return;
    state = state.copyWith(
      path: next,
      clearPath: next == null,
      items: const <FileEntry>[],
      clearError: true,
    );
    await _load(next);
  }

  /// 返回上一级；根目录返回 false。
  Future<bool> up() async {
    final current = state.path;
    if (current == null || current.isEmpty) return false;
    final index = current.lastIndexOf('/');
    await open(index <= 0 ? null : current.substring(0, index));
    return true;
  }

  Future<void> refresh() => _load(state.path);

  void consumeMessage() => state = state.copyWith(clearMessage: true);

  Future<void> _load(String? path) async {
    final seq = ++_seq;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final result = await ref
          .read(adminRepositoryProvider)
          .files(namespace: path);
      if (!ref.mounted || seq != _seq || state.path != path) return;
      if (!result.ok) {
        state = state.copyWith(
          loading: false,
          error: result.error ?? result.message,
        );
        return;
      }
      final items = <FileEntry>[...result.items]
        ..sort((a, b) {
          if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      state = state.copyWith(items: items, loading: false);
    } catch (error) {
      if (!ref.mounted || seq != _seq) return;
      state = state.copyWith(
        loading: false,
        error: _message(error, L10n.tr('获取文件列表失败')),
      );
    }
  }

  Future<void> upload(List<XFile> files) async {
    if (files.isEmpty || state.uploading) return;
    final path = state.path;
    if (path == null) {
      state = state.copyWith(message: L10n.tr('请先进入一个命名空间再上传'));
      return;
    }
    final picked = files.take(20).toList(growable: false);
    state = state.copyWith(uploading: true, clearMessage: true);
    if (files.length > 20) {
      state = state.copyWith(message: L10n.tr('一次最多上传 20 个，本次只上传前 20 个'));
    }
    try {
      final results = await ref
          .read(adminRepositoryProvider)
          .uploadBatch(picked, namespace: path);
      final success = results.where((item) => item.success).length;
      final failed = results.length - success;
      if (!ref.mounted) return;
      state = state.copyWith(
        message: failed > 0
            ? L10n.tr('成功 {ok} 个，失败 {failed} 个', {
                'ok': success,
                'failed': failed,
              })
            : L10n.tr('成功上传 {count} 个', {'count': success}),
      );
      if (success > 0) await _load(path);
    } catch (error) {
      if (ref.mounted) {
        state = state.copyWith(message: _message(error, L10n.tr('上传失败')));
      }
    } finally {
      if (ref.mounted) state = state.copyWith(uploading: false);
    }
  }

  Future<bool> createDirectory(String name) async {
    final target = name.trim();
    if (target.isEmpty) {
      state = state.copyWith(message: L10n.tr('文件夹名称不能为空'));
      return false;
    }
    if (target.contains('/') || target.contains(r'\')) {
      state = state.copyWith(message: L10n.tr('名称不能包含 /'));
      return false;
    }
    state = state.copyWith(creating: true, clearMessage: true);
    try {
      final result = await ref
          .read(adminRepositoryProvider)
          .createDirectory(name: target, parentNamespace: state.path);
      if (!result.ok) {
        state = state.copyWith(message: result.error ?? result.message);
        return false;
      }
      await _load(state.path);
      return true;
    } catch (error) {
      state = state.copyWith(message: _message(error, L10n.tr('创建文件夹失败')));
      return false;
    } finally {
      if (ref.mounted) state = state.copyWith(creating: false);
    }
  }

  Future<void> delete(FileEntry entry) async {
    final dir = state.path;
    try {
      final result = await ref
          .read(adminRepositoryProvider)
          .deleteFileEntry(
            name: entry.name,
            namespace: dir,
            recursive: entry.isDirectory,
          );
      if (!result.ok) {
        state = state.copyWith(message: result.error ?? result.message);
        return;
      }
      if (!ref.mounted || state.path != dir) return;
      state = state.copyWith(
        items: state.items
            .where((item) => item.name != entry.name)
            .toList(growable: false),
      );
    } catch (error) {
      state = state.copyWith(message: _message(error, L10n.tr('删除失败')));
    }
  }

  String _message(Object error, String fallback) {
    if (error is DioException) return mapDioException(error).message;
    return error.toString().isEmpty ? fallback : error.toString();
  }
}
