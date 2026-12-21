import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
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
    expect(
      parseSha256Sums(sums, 'hanphone-blog_1.1.8_linux-arm64.rpm'),
      isNull,
    );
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

  const release = AppRelease(version: '1.2.1', tag: 'app-v1.2.1');
  const apk = 'hanphone-blog_1.2.1_android-armv8.apk';
  const validSums =
      '''
aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  $apk
''';

  test('校验和请求网络超时后会重试并成功', () async {
    final adapter = _ScriptedAdapter([
      (options) async => throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionTimeout,
      ),
      (options) async => ResponseBody.fromString(
        validSums,
        200,
        headers: <String, List<String>>{
          Headers.contentTypeHeader: <String>['text/plain'],
        },
      ),
    ]);
    final dio = Dio()..httpClientAdapter = adapter;
    final digest = await fetchReleaseSha256(
      release,
      apk,
      dio: dio,
      retryDelay: Duration.zero,
    );
    expect(digest, 'a' * 64);
    expect(adapter.calls, 2);
  });

  test('校验和 HTTP 404 不重试且提示真实状态码', () async {
    final adapter = _ScriptedAdapter([
      (options) async => ResponseBody.fromString('', 404),
    ]);
    final dio = Dio()..httpClientAdapter = adapter;
    await expectLater(
      fetchReleaseSha256(release, apk, dio: dio, retryDelay: Duration.zero),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          '获取校验和失败：HTTP 404',
        ),
      ),
    );
    expect(adapter.calls, 1);
  });

  test('校验和清单缺少目标 APK 时明确提示文件名', () async {
    final adapter = _ScriptedAdapter([
      (options) async => ResponseBody.fromString(
        '${'b' * 64}  hanphone-blog_1.2.1_android-armv7.apk\n',
        200,
      ),
    ]);
    final dio = Dio()..httpClientAdapter = adapter;
    await expectLater(
      fetchReleaseSha256(release, apk, dio: dio, retryDelay: Duration.zero),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          '校验和清单中没有 $apk 的摘要，已拒绝安装',
        ),
      ),
    );
  });

  test('校验和清单为空或格式异常时提示对应原因', () async {
    final emptyAdapter = _ScriptedAdapter([
      (options) async => ResponseBody.fromString('', 200),
    ]);
    await expectLater(
      fetchReleaseSha256(
        release,
        apk,
        dio: Dio()..httpClientAdapter = emptyAdapter,
        retryDelay: Duration.zero,
      ),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          '校验和清单为空，已拒绝安装',
        ),
      ),
    );

    final brokenAdapter = _ScriptedAdapter([
      (options) async => ResponseBody.fromString('not a checksum\n', 200),
    ]);
    await expectLater(
      fetchReleaseSha256(
        release,
        apk,
        dio: Dio()..httpClientAdapter = brokenAdapter,
        retryDelay: Duration.zero,
      ),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          '校验和清单格式异常，已拒绝安装',
        ),
      ),
    );
  });

  test('网络异常转成可读原因', () {
    final timeout = DioException(
      requestOptions: RequestOptions(path: '/'),
      type: DioExceptionType.connectionTimeout,
    );
    expect(describeUpdateError(timeout), '网络连接超时，请重试');
    expect(
      describeUpdateError(const UpdateException('获取校验和失败：HTTP 500')),
      '获取校验和失败：HTTP 500',
    );
  });
}

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this.handlers);

  final List<Future<ResponseBody> Function(RequestOptions options)> handlers;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final index = calls++;
    if (index >= handlers.length) {
      throw StateError('unexpected request #$index');
    }
    return handlers[index](options);
  }

  @override
  void close({bool force = false}) {}
}
