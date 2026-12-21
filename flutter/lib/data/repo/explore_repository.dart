import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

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

  Future<DocRender> render(String docId) => api.docRender(docId);

  Future<Uint8List> fileBytes(String docId) => api.docFileBytes(docId);

  Future<String> rawHtml(String docId) => api.docRawHtml(docId);

  /// 下载 PDF 到临时目录并缓存；文件损坏（大小为 0）时重新下载。
  Future<File> pdfFile(String docId, {bool force = false}) async {
    final dir = await getTemporaryDirectory();
    final hash = sha1.convert(docId.codeUnits).toString();
    final file = File('${dir.path}/doc_pdf_$hash.pdf');
    if (!force && await file.exists() && await file.length() > 0) {
      return file;
    }
    final Uint8List bytes = await api.docFileBytes(docId);
    if (bytes.isEmpty) {
      throw Exception('empty pdf');
    }
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return file;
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

  /// 「猜你想搜」的取值（一处收敛兜底，页面只读结果）：
  /// 1. `/search/hot` 热搜词；2. 失败/为空 → `/getFullTagList` 前 [limit] 个标签名；
  /// 3. 都失败 → 空列表，调用方整块不显示、不提示。
  Future<List<String>> suggestKeywords({int limit = 8}) async {
    try {
      final hot = await api.searchHot(limit: limit);
      final words = hot
          .map((word) => word.trim())
          .where((word) => word.isNotEmpty)
          .take(limit)
          .toList(growable: false);
      if (words.isNotEmpty) return words;
    } catch (error) {
      AppLog.w('search hot failed, fallback to tags: $error');
    }
    try {
      final tags = await api.tags();
      return tags
          .map((tag) => tag.name.trim())
          .where((name) => name.isNotEmpty)
          .take(limit)
          .toList(growable: false);
    } catch (error) {
      AppLog.w('search suggest fallback failed: $error');
      return const <String>[];
    }
  }

  /// 旁路统计：失败不抛错、不提示
  Future<void> recordKeyword(String word) async {
    final trimmed = word.trim();
    if (trimmed.isEmpty) return;
    try {
      await api.recordSearchKeyword(trimmed);
    } catch (error) {
      AppLog.w('record search keyword failed: $error');
    }
  }
}
