import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/auth/jwt.dart';

String tokenWithPayload(Map<String, Object?> payload) {
  final header = base64Url.encode(utf8.encode('{"alg":"none","typ":"JWT"}'));
  final body = base64Url.encode(utf8.encode(jsonEncode(payload)));
  return '$header.$body.signature';
}

void main() {
  group('decodeJwtPayload', () {
    test('读取 claims', () {
      final token = tokenWithPayload(<String, Object?>{
        'sub': '7',
        'exp': 1893456000,
      });
      expect(decodeJwtPayload(token)?['sub'], '7');
    });

    test('非 JWT 返回 null', () {
      expect(decodeJwtPayload('not-a-jwt'), isNull);
      expect(decodeJwtPayload('a.b'), isNull);
    });
  });

  group('isTokenExpired', () {
    test('未来时间未过期', () {
      final token = tokenWithPayload(<String, Object?>{
        'exp': DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000,
      });
      expect(isTokenExpired(token), isFalse);
    });

    test('过去时间已过期', () {
      final token = tokenWithPayload(<String, Object?>{
        'exp': DateTime.now()
                .subtract(const Duration(minutes: 1))
                .millisecondsSinceEpoch ~/
            1000,
      });
      expect(isTokenExpired(token), isTrue);
    });

    test('leeway 覆盖即将过期', () {
      final token = tokenWithPayload(<String, Object?>{
        'exp': DateTime.now()
                .add(const Duration(seconds: 30))
                .millisecondsSinceEpoch ~/
            1000,
      });
      expect(isTokenExpired(token), isFalse);
      expect(
        isTokenExpired(token, leeway: const Duration(seconds: 120)),
        isTrue,
      );
    });

    test('无法解析按过期处理', () {
      expect(isTokenExpired('broken'), isTrue);
    });
  });
}
