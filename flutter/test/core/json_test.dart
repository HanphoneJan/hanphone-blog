import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/utils/json.dart';

void main() {
  group('parseApiDate', () {
    test('毫秒数', () {
      final date = parseApiDate(1735689600000);
      expect(date?.millisecondsSinceEpoch, 1735689600000);
    });

    test('数字字符串', () {
      final date = parseApiDate('1735689600000');
      expect(date?.millisecondsSinceEpoch, 1735689600000);
    });

    test('ISO 字符串', () {
      expect(parseApiDate('2025-01-01T00:00:00Z'), isNotNull);
    });

    test('null / 空串 / 垃圾值不抛异常', () {
      expect(parseApiDate(null), isNull);
      expect(parseApiDate(''), isNull);
      expect(parseApiDate('  '), isNull);
      expect(parseApiDate('not-a-date'), isNull);
      expect(parseApiDate(<String, dynamic>{}), isNull);
    });
  });

  group('宽松读取', () {
    test('asInt', () {
      expect(asInt(3), 3);
      expect(asInt(3.9), 3);
      expect(asInt('42'), 42);
      expect(asInt('x', 7), 7);
      expect(asInt(null, 1), 1);
    });

    test('asBool', () {
      expect(asBool(true), isTrue);
      expect(asBool(1), isTrue);
      expect(asBool('true'), isTrue);
      expect(asBool('0'), isFalse);
      expect(asBool('whatever', true), isTrue);
    });

    test('asList 忽略非 Map 元素', () {
      final list = asList<int>(
        <Object?>[
          <String, dynamic>{'value': 1},
          'oops',
          null,
          <String, dynamic>{'value': 2},
        ],
        (json) => asInt(json['value']),
      );
      expect(list, <int>[1, 2]);
    });

    test('asMap 兼容非字符串 key', () {
      expect(asMap(<Object?, Object?>{1: 'a'}), <String, dynamic>{'1': 'a'});
      expect(asMap('x'), isEmpty);
    });
  });
}
