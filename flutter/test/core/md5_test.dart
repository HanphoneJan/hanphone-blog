import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/auth/md5.dart';

void main() {
  test('md5 与后端约定一致', () {
    expect(md5Hex('123456'), 'e10adc3949ba59abbe56e057f20f883e');
    expect(md5Hex(''), 'd41d8cd98f00b204e9800998ecf8427e');
  });
}
