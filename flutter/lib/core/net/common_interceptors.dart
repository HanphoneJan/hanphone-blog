import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../utils/log.dart';

/// 幂等请求标识：写接口（评论 / 留言 / 友链申请）由后端按 `X-Request-Id` 去重。
class RequestIdInterceptor extends Interceptor {
  static const Uuid _uuid = Uuid();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.method != 'GET' && options.method != 'HEAD') {
      options.headers.putIfAbsent('X-Request-Id', () => _uuid.v4());
    }
    handler.next(options);
  }
}

/// Debug 日志：只打方法与 URL，不打印请求体（可能含密码 / token）。
class DebugLogInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    AppLog.d('→ ${options.method} ${options.uri}');
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    AppLog.d(
      '← ${response.statusCode} ${response.requestOptions.uri}',
    );
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    AppLog.w(
      '✗ ${err.requestOptions.method} ${err.requestOptions.uri} '
      '${err.response?.statusCode ?? err.type.name}',
    );
    handler.next(err);
  }
}

void addCommonInterceptors(Dio dio) {
  dio.interceptors.add(RequestIdInterceptor());
  if (kDebugMode) {
    dio.interceptors.add(DebugLogInterceptor());
  }
}
