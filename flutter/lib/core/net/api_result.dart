import 'package:dio/dio.dart';

import '../utils/json.dart';
import 'api_exception.dart';

/// 后端统一响应：`{ flag, code, message, data }`。
class ApiResult<T> {
  const ApiResult({required this.flag, this.code, this.message, this.data});

  final bool flag;
  final int? code;
  final String? message;
  final T? data;

  factory ApiResult.fromJson(
    Map<String, dynamic> json,
    T Function(Object? data) decode,
  ) {
    final flag = json['flag'] == true;
    return ApiResult<T>(
      flag: flag,
      code: json['code'] is num ? (json['code'] as num).toInt() : null,
      message: asString(json['message']),
      data: flag ? decode(json['data']) : null,
    );
  }

  T unwrap({String fallbackMessage = '请求失败，请稍后重试'}) {
    final serverMessage = message;
    if (!flag) {
      throw ApiException(
        serverMessage != null && serverMessage.isNotEmpty
            ? serverMessage
            : fallbackMessage,
        code: code,
      );
    }
    final value = data;
    if (value == null) {
      throw ApiException(
        serverMessage != null && serverMessage.isNotEmpty
            ? serverMessage
            : fallbackMessage,
        code: code,
      );
    }
    return value;
  }
}

/// 把一次 HTTP 响应按 `Result<T>` 解码并解包。
T unwrapResult<T>(
  Response<dynamic> response,
  T Function(Object? data) decode, {
  String fallbackMessage = '请求失败，请稍后重试',
}) {
  final result = ApiResult<T>.fromJson(asMap(response.data), decode);
  return result.unwrap(fallbackMessage: fallbackMessage);
}

/// 只关心成功与否（点赞、浏览量等 `data` 为空的写接口）。
void requireOk(
  Response<dynamic> response, {
  String fallbackMessage = '操作失败，请稍后重试',
}) {
  final json = asMap(response.data);
  if (json['flag'] == true) return;
  final message = asString(json['message']);
  throw ApiException(
    message != null && message.isNotEmpty ? message : fallbackMessage,
  );
}

/// 部分接口失败时仍返回 `flag=true`，必须同时校验 `code`（验证码 / 重置密码）。
void requireCodeOk(
  Response<dynamic> response, {
  int expectedCode = 200,
  String fallbackMessage = '操作失败，请稍后重试',
}) {
  final json = asMap(response.data);
  if (json['flag'] == true && asInt(json['code']) == expectedCode) return;
  final message = asString(json['message']);
  throw ApiException(
    message != null && message.isNotEmpty ? message : fallbackMessage,
  );
}
