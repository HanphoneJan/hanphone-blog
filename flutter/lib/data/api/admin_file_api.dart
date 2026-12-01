import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';

import '../../core/net/api_client.dart';
import '../model/file_entry.dart';

/// admin-file（https://hanphone.top）带 Token 的接口。
class AdminFileApi {
  const AdminFileApi(this._client);

  final ApiClient _client;

  Future<UploadFileResult> upload(
    XFile file, {
    required String namespace,
  }) async {
    final multipart = await MultipartFile.fromFile(
      file.path,
      filename: file.name,
    );
    final form = FormData();
    form.files.add(MapEntry('file', multipart));
    final response = await _client.adminFile.post<dynamic>(
      'upload',
      data: form,
      queryParameters: <String, Object?>{'namespace': namespace},
    );
    return UploadFileResult.fromJson(_map(response.data));
  }

  Future<List<UploadBatchItem>> uploadBatch(
    List<XFile> files, {
    required String namespace,
  }) async {
    final form = FormData();
    for (final file in files) {
      final multipart = await MultipartFile.fromFile(
        file.path,
        filename: file.name,
      );
      form.files.add(MapEntry('files', multipart));
    }
    final response = await _client.adminFile.post<dynamic>(
      'upload/batch',
      data: form,
      queryParameters: <String, Object?>{'namespace': namespace},
    );
    final json = _map(response.data);
    final results = json['results'];
    if (results is! List) return const <UploadBatchItem>[];
    return results
        .whereType<Map>()
        .map(
          (item) => UploadBatchItem.fromJson(
            item.map((key, value) => MapEntry(key.toString(), value)),
          ),
        )
        .toList(growable: false);
  }

  Future<FilesResult> files({String? namespace}) async {
    final response = await _client.adminFile.get<dynamic>(
      'files',
      queryParameters: namespace == null || namespace.trim().isEmpty
          ? null
          : <String, Object?>{'namespace': namespace},
    );
    return FilesResult.fromJson(_map(response.data));
  }

  Future<SimpleFileResult> delete({
    required String name,
    String? namespace,
    bool recursive = false,
  }) async {
    final response = await _client.adminFile.delete<dynamic>(
      'delete',
      data: <String, Object?>{
        'name': name,
        if (namespace != null && namespace.trim().isNotEmpty)
          'namespace': namespace,
        'recursive': recursive,
      },
    );
    return SimpleFileResult.fromJson(_map(response.data));
  }

  Future<SimpleFileResult> createDirectory({
    required String name,
    String? parentNamespace,
  }) async {
    final response = await _client.adminFile.post<dynamic>(
      'directory',
      data: <String, Object?>{
        'name': name,
        if (parentNamespace != null && parentNamespace.trim().isNotEmpty)
          'parentNamespace': parentNamespace,
      },
    );
    return SimpleFileResult.fromJson(_map(response.data));
  }

  Map<String, dynamic> _map(Object? data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) {
      return data.map((key, value) => MapEntry(key.toString(), value));
    }
    return const <String, dynamic>{};
  }
}
