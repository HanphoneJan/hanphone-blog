import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/net/api_client.dart';
import '../../core/net/api_client_provider.dart';
import '../../core/net/api_exception.dart';
import '../../core/utils/image_compress.dart';
import '../../core/utils/json.dart';

final Provider<FileRepository> fileRepositoryProvider =
    Provider<FileRepository>(
      (ref) => FileRepository(ref.watch(apiClientProvider)),
    );

class FileRepository {
  const FileRepository(this._client);

  final ApiClient _client;

  /// 头像上传（admin-file 公共接口，字段名 `avatar`，≤5MB）。
  Future<String> uploadAvatar(XFile file) async {
    final prepared = await compressForUpload(file);
    final multipart = await MultipartFile.fromFile(
      prepared.path,
      filename: prepared.name,
    );
    final response = await _client.file.post<dynamic>(
      'upload/avatar',
      data: FormData.fromMap(<String, Object>{'avatar': multipart}),
    );
    final json = asMap(response.data);
    if (asInt(json['code']) != 200) {
      throw ApiException(asString(json['message']) ?? '头像上传失败');
    }
    final url = asString(json['url']);
    if (url == null || url.isEmpty) {
      throw const ApiException('头像上传失败：服务端未返回地址');
    }
    return url;
  }
}

/// 桌面与移动都能用的图片选择器。
Future<XFile?> pickImageFile() {
  const typeGroup = XTypeGroup(
    label: 'images',
    extensions: <String>['jpg', 'jpeg', 'png', 'webp', 'gif'],
  );
  return openFile(acceptedTypeGroups: const <XTypeGroup>[typeGroup]);
}
