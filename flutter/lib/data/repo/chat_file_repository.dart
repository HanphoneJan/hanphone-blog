import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/jwt.dart';
import '../../core/config.dart';
import '../../core/i18n/l10n.dart';
import '../../core/net/api_client_provider.dart';
import '../../core/net/api_exception.dart';
import '../../core/net/error_mapper.dart';
import '../../core/utils/json.dart';
import '../model/chat.dart';

final Provider<ChatFileRepository> chatFileRepositoryProvider =
    Provider<ChatFileRepository>((ref) => ChatFileRepository(ref));

/// 私信附件上传 / 下载（`/chat-api/api/files`，Bearer 鉴权）。
///
/// `chat` 这个 Dio 的 AuthInterceptor 只负责自动加 `Authorization: Bearer`，
/// 且 `refreshOn401: false`（与原生端一致）。access 只有 30 分钟，因此这里
/// 在请求前检查是否临近过期、过期先刷新；请求仍返回 401 时再刷新重试一次。
class ChatFileRepository {
  ChatFileRepository(this._ref);

  final Ref _ref;

  /// 单文件上限，与服务端 `MAX_FILE_SIZE` 一致。
  static const int maxFileSize = 20 * 1024 * 1024;
  static const Duration _refreshLeeway = Duration(seconds: 120);

  String? get _token => _ref.read(authControllerProvider)?.token;

  /// 图片预览地址（`image/webp`，最长边 ≤1600，已去 EXIF）。
  static String previewUrl(String fileId) {
    final base = AppConfig.chatBase.endsWith('/')
        ? AppConfig.chatBase
        : '${AppConfig.chatBase}/';
    return '${base}api/files/${Uri.encodeComponent(fileId)}/preview';
  }

  /// 确保当前 access 不在续期窗口内；必要时先刷新。返回可用的 token。
  Future<String> ensureFreshToken() async {
    var token = _token;
    if (token == null || token.isEmpty) {
      throw ApiException(L10n.tr('请先登录'));
    }
    if (isTokenExpired(token, leeway: _refreshLeeway)) {
      final ok = await _ref
          .read(authControllerProvider.notifier)
          .refresh(staleToken: token);
      token = _token;
      if (!ok || token == null || token.isEmpty) {
        throw ApiException(L10n.tr('登录状态已失效，请重新登录'));
      }
    }
    return token;
  }

  /// 上传私信附件（`scope=private`），返回服务端文件元信息。
  Future<FileMessageMeta> uploadPrivateFile(
    XFile file, {
    void Function(int sent, int total)? onSendProgress,
  }) async {
    final requestToken = await ensureFreshToken();
    Future<Response<dynamic>> send() async {
      final multipart = await MultipartFile.fromFile(
        file.path,
        filename: file.name,
      );
      return _ref
          .read(apiClientProvider)
          .chat
          .post<dynamic>(
            'api/files',
            data: FormData.fromMap(<String, Object>{
              'scope': 'private',
              'file': multipart,
            }),
            onSendProgress: onSendProgress,
          );
    }

    try {
      final response = await send();
      return _parseUpload(response.data);
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) {
        throw _mapDioError(error);
      }
      final ok = await _ref
          .read(authControllerProvider.notifier)
          .refresh(staleToken: requestToken);
      final next = _token;
      if (!ok || next == null || next.isEmpty) {
        throw _mapDioError(error);
      }
      try {
        final response = await send();
        return _parseUpload(response.data);
      } on DioException catch (retryError) {
        throw _mapDioError(retryError);
      }
    }
  }

  /// 下载原文件字节（`?download=1`）。
  Future<Uint8List> downloadOriginal(
    String fileId, {
    void Function(int received, int total)? onReceiveProgress,
  }) async {
    final id = fileId.trim();
    if (id.isEmpty) {
      throw ApiException(L10n.tr('下载失败'));
    }
    final requestToken = await ensureFreshToken();
    final path = 'api/files/${Uri.encodeComponent(id)}';
    Future<Response<dynamic>> download() => _ref
        .read(apiClientProvider)
        .chat
        .get<dynamic>(
          path,
          queryParameters: const <String, Object?>{'download': 1},
          options: Options(responseType: ResponseType.bytes),
          onReceiveProgress: onReceiveProgress,
        );

    try {
      final response = await download();
      return _toBytes(response.data);
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) {
        throw _mapDioError(error);
      }
      final ok = await _ref
          .read(authControllerProvider.notifier)
          .refresh(staleToken: requestToken);
      final next = _token;
      if (!ok || next == null || next.isEmpty) {
        throw _mapDioError(error);
      }
      try {
        final response = await download();
        return _toBytes(response.data);
      } on DioException catch (retryError) {
        throw _mapDioError(retryError);
      }
    }
  }

  FileMessageMeta _parseUpload(Object? data) {
    final json = asMap(data);
    if (!asBool(json['success'])) {
      final message = asString(json['message']);
      throw ApiException(
        message != null && message.isNotEmpty ? message : L10n.tr('文件上传失败'),
      );
    }
    final rawFile = json['file'];
    if (rawFile is! Map) {
      throw ApiException(L10n.tr('文件上传失败'));
    }
    final meta = FileMessageMeta.fromJson(asMap(rawFile));
    if (meta.fileId.isEmpty) {
      throw ApiException(L10n.tr('文件上传失败'));
    }
    return meta;
  }

  ApiException _mapDioError(DioException error) {
    final response = error.response;
    final status = response?.statusCode;
    if (status == 401) {
      return ApiException(L10n.tr('登录状态已失效，请重新登录'), code: status, isAuth: true);
    }
    final message = _errorMessage(response?.data);
    if (message != null && message.isNotEmpty) {
      return ApiException(message, code: status);
    }
    return mapDioException(error);
  }

  /// 下载接口 `ResponseType.bytes` 下错误体是 UTF-8 JSON 字节，需要自己解出 message。
  String? _errorMessage(Object? data) {
    if (data is Map) {
      final json = asMap(data);
      return asString(json['message']) ??
          asString(json['msg']) ??
          asString(json['error']);
    }
    if (data is List<int>) {
      try {
        final decoded = jsonDecode(utf8.decode(data));
        if (decoded is Map) {
          final json = asMap(decoded);
          return asString(json['message']) ??
              asString(json['msg']) ??
              asString(json['error']);
        }
      } catch (_) {
        // 非 JSON 错误体走 mapDioException 的通用文案。
      }
    }
    return null;
  }

  Uint8List _toBytes(Object? data) {
    if (data is Uint8List) return data;
    if (data is List<int>) return Uint8List.fromList(data);
    if (data is ByteBuffer) return data.asUint8List();
    if (data is String) return Uint8List.fromList(utf8.encode(data));
    return Uint8List(0);
  }
}
