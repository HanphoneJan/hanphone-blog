import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  (ref) => DocRepository(api: ref.watch(blogApiProvider)),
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
}

class DocRepository {
  DocRepository({required this.api});

  final BlogApi api;
  final Dio _raw = Dio();

  Future<List<Doc>> list() => api.docs();

  Future<String> rawText(String url) async {
    final response = await _raw.get<String>(
      url,
      options: Options(
        responseType: ResponseType.plain,
        receiveTimeout: const Duration(seconds: 20),
      ),
    );
    return response.data ?? '';
  }

  Future<void> reportView(String docId) async {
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
