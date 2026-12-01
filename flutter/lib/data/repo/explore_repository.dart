import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cache/disk_cache.dart';
import '../../core/cache/memory_cache.dart';
import '../../core/utils/log.dart';
import '../api/blog_api.dart';
import '../model/doc.dart';
import '../model/project.dart';
import '../model/search_result.dart';
import 'blog_repository.dart';

final Provider<ProjectRepository> projectRepositoryProvider =
    Provider<ProjectRepository>(
      (ref) => ProjectRepository(
        api: ref.watch(blogApiProvider),
        memory: ref.watch(memoryCacheProvider),
      ),
    );

final Provider<DocRepository> docRepositoryProvider = Provider<DocRepository>(
  (ref) => DocRepository(
    api: ref.watch(blogApiProvider),
    disk: ref.watch(diskCacheProvider),
  ),
);

final Provider<SearchRepository> searchRepositoryProvider =
    Provider<SearchRepository>(
      (ref) => SearchRepository(ref.watch(blogApiProvider)),
    );

class ProjectRepository {
  ProjectRepository({required this.api, required this.memory});

  final BlogApi api;
  final MemoryCache memory;

  Future<List<Project>> all({bool force = false}) async {
    const key = 'projects.v1';
    if (!force) {
      final cached = memory.get<List<Project>>(key);
      if (cached != null) return cached;
    }
    final fresh = await api.projects();
    memory.put(key, fresh, ttl: const Duration(minutes: 10));
    return fresh;
  }

  /// 下拉刷新：跳过内存缓存重新拉取（对齐原生 `refresh`）。
  Future<List<Project>> refresh() {
    memory.remove('projects.v1');
    return all();
  }
}

class DocRepository {
  DocRepository({required this.api, required this.disk});

  final BlogApi api;
  final DiskCache disk;
  final Dio _raw = Dio();

  static const Duration _rawTtl = Duration(hours: 24);

  Future<List<Doc>> list() => api.docs();

  /// 拉取文档原文（MD 预览用）。磁盘缓存 24h，命中直接返回；
  /// [force] 为下拉刷新，跳过缓存重新下载并覆盖。
  Future<String> rawText(String url, {bool force = false}) async {
    final key = 'doc.raw.v1.$url';
    Map<dynamic, dynamic>? cached;
    final stored = await disk.read(key);
    if (stored is Map) {
      cached = stored;
      final timestamp = stored['ts'];
      final text = stored['text'];
      if (!force &&
          timestamp is int &&
          text is String &&
          DateTime.now().millisecondsSinceEpoch - timestamp <
              _rawTtl.inMilliseconds) {
        return text;
      }
    }
    try {
      final response = await _raw.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 20),
        ),
      );
      final text = response.data ?? '';
      await disk.write(key, <String, Object>{
        'ts': DateTime.now().millisecondsSinceEpoch,
        'text': text,
      });
      return text;
    } catch (error) {
      // 网络失败时退回过期缓存，避免预览页直接白屏。
      final text = cached?['text'];
      if (text is String && text.isNotEmpty) return text;
      rethrow;
    }
  }

  Future<void> reportView(String docId) async {
    if (docId.isEmpty) return;
    try {
      await api.incrementDocView(docId);
    } catch (error) {
      AppLog.w('doc view report failed: $docId $error');
    }
  }
}

class SearchRepository {
  const SearchRepository(this.api);

  final BlogApi api;

  Future<List<SearchResultItem>> search(String query, {String? type}) {
    return api.search(query, type: type);
  }
}
