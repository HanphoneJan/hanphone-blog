import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// 轻量日志：解析失败、刷新失败、能力降级必须有痕迹，不能静默 catch。
abstract final class AppLog {
  static void d(String message) {
    if (kDebugMode) {
      developer.log(message, name: 'hanphone');
    }
  }

  static void w(String message, [Object? error, StackTrace? stackTrace]) {
    developer.log(
      message,
      name: 'hanphone',
      level: 900,
      error: error,
      stackTrace: stackTrace,
    );
  }

  static void e(String message, [Object? error, StackTrace? stackTrace]) {
    developer.log(
      message,
      name: 'hanphone',
      level: 1000,
      error: error,
      stackTrace: stackTrace,
    );
  }
}
