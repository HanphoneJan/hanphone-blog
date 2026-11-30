import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/update/version.dart';

void main() {
  test('版本比较', () {
    expect(compareVersions('0.3.0', '0.3.0'), 0);
    expect(compareVersions('0.3.1', '0.3.0'), greaterThan(0));
    expect(compareVersions('0.10.0', '0.9.9'), greaterThan(0));
    expect(compareVersions('1.0.0', '0.99.99'), greaterThan(0));
    expect(compareVersions('0.3.0-beta.1', '0.3.0'), 0);
    expect(isNewerVersion('0.4.0', '0.3.0'), isTrue);
    expect(isNewerVersion('0.3.0', '0.3.0'), isFalse);
    expect(isNewerVersion('0.2.9', '0.3.0'), isFalse);
  });
}
