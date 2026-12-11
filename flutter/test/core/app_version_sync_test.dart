import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/config.dart';

void main() {
  test('AppConfig.version 与 pubspec.yaml 一致', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    final line = pubspec.firstWhere(
      (l) => l.startsWith('version:'),
      orElse: () => '',
    );
    expect(line, isNotEmpty, reason: 'pubspec.yaml 里没有 version 行');
    // "version: 1.1.5+16" -> 1.1.5
    final version = line.split(':').last.trim().split('+').first;
    expect(
      AppConfig.version,
      version,
      reason: '改了 pubspec.yaml 的版本号，就要同步 lib/core/config.dart 的 AppConfig.version',
    );
  });
}
