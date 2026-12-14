import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/update/update_service.dart';

/// 更新包校验（2026-12 安全评估 M-08）。
///
/// 这两件事必须钉住：
/// 1. `sha256sum` 兼容格式能被正确解析（含 `*` 二进制标记、多空格）；
/// 2. 找不到对应文件名时返回 null —— 调用方据此拒绝安装，不能放行。
void main() {
  const sums = '''
# 生成的校验和
aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  hanphone-blog_1.1.8_linux-amd64.deb
BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB *hanphone-blog_1.1.8_android-armv8.apk
cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc  hanphone-blog_1.1.8_windows-amd64-setup.exe
''';

  test('解析普通与 * 标记行，摘要统一小写', () {
    expect(
      parseSha256Sums(sums, 'hanphone-blog_1.1.8_linux-amd64.deb'),
      'a' * 64,
    );
    expect(
      parseSha256Sums(sums, 'hanphone-blog_1.1.8_android-armv8.apk'),
      'b' * 64,
    );
    expect(
      parseSha256Sums(sums, 'hanphone-blog_1.1.8_windows-amd64-setup.exe'),
      'c' * 64,
    );
  });

  test('文件名对不上返回 null（调用方必须拒绝安装）', () {
    expect(parseSha256Sums(sums, 'hanphone-blog_1.1.8_linux-arm64.rpm'), isNull);
    expect(parseSha256Sums(sums, ''), isNull);
    expect(parseSha256Sums('', 'x.apk'), isNull);
  });

  test('畸形行被忽略', () {
    const broken = '''
not-a-hash  file.apk
1234  short.apk
dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd  ok.apk
''';
    expect(parseSha256Sums(broken, 'file.apk'), isNull);
    expect(parseSha256Sums(broken, 'short.apk'), isNull);
    expect(parseSha256Sums(broken, 'ok.apk'), 'd' * 64);
  });

  test('校验和地址按规范资产名推导', () {
    const release = AppRelease(
      version: '1.1.8',
      tag: 'app-v1.1.8',
      assets: <ReleaseAsset>[],
    );
    expect(
      release.checksumUrl(),
      'https://github.com/HanphoneJan/hanphone-blog/releases/download/app-v1.1.8/SHA256SUMS-1.1.8.txt',
    );
  });
}
