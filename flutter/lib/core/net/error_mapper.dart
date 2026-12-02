import 'package:dio/dio.dart';

import '../i18n/l10n.dart';
import '../utils/json.dart';
import 'api_exception.dart';

/// 把 Dio 异常映射成可直接展示的业务错误。
ApiException mapDioException(DioException error) {
  final response = error.response;
  if (response != null) {
    final data = asMap(response.data);
    final status = response.statusCode;
    final message =
        asString(data['message']) ??
        asString(data['msg']) ??
        asString(data['error']);
    final auth = status == 401 || status == 403;
    if (auth) {
      return ApiException(
        message != null && message.isNotEmpty && !_isTokenMessage(message)
            ? message
            : L10n.tr('登录状态已失效，请重新登录'),
        code: status,
        isAuth: true,
      );
    }
    if (message != null && message.isNotEmpty) {
      return ApiException(message, code: status);
    }
    return ApiException(
      L10n.tr('服务暂时不可用（{status}）', {'status': status}),
      code: status,
    );
  }

  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.transformTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return ApiException(L10n.tr('网络连接超时，请稍后重试'), isNetwork: true);
    case DioExceptionType.connectionError:
      return ApiException(L10n.tr('无法连接服务器，请检查网络'), isNetwork: true);
    case DioExceptionType.cancel:
      return ApiException(L10n.tr('请求已取消'), isNetwork: true);
    case DioExceptionType.badCertificate:
      return ApiException(L10n.tr('服务器证书校验失败'), isNetwork: true);
    case DioExceptionType.badResponse:
    case DioExceptionType.unknown:
      return ApiException(L10n.tr('网络请求失败，请稍后重试'), isNetwork: true);
  }
}

bool _isTokenMessage(String message) {
  final lower = message.toLowerCase();
  return lower.contains('token') ||
      lower.contains('认证失败') ||
      lower.contains('登录状态已失效') ||
      lower.contains('无效的令牌');
}
