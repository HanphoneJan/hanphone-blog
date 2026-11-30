import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/utils/validation.dart';

void main() {
  test('邮箱校验', () {
    expect(isValidEmail('a@b.com'), isTrue);
    expect(isValidEmail(' a@b.co '), isTrue);
    expect(isValidEmail('a@b'), isFalse);
    expect(isValidEmail('ab.com'), isFalse);
    expect(isValidEmail(''), isFalse);
  });

  test('密码规则：≥6 位且含字母和数字', () {
    expect(isValidPassword('abc123'), isTrue);
    expect(isValidPassword('123456'), isFalse);
    expect(isValidPassword('abcdef'), isFalse);
    expect(isValidPassword('a1'), isFalse);
  });
}
