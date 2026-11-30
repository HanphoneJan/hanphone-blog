import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/net/api_exception.dart';
import 'package:hanphone_blog/core/net/api_result.dart';
import 'package:dio/dio.dart';

Response<dynamic> responseWith(Map<String, dynamic> data) {
  return Response<dynamic>(
    requestOptions: RequestOptions(path: '/test'),
    data: data,
  );
}

void main() {
  test('flag=true 时解码 data', () {
    final result = ApiResult<String>.fromJson(
      <String, dynamic>{'flag': true, 'code': 200, 'message': 'ok', 'data': 'hi'},
      (data) => data.toString(),
    );
    expect(result.unwrap(), 'hi');
  });

  test('flag=false 抛服务端文案', () {
    final result = ApiResult<String>.fromJson(
      <String, dynamic>{'flag': false, 'code': 400, 'message': '用户名已存在'},
      (data) => data.toString(),
    );
    expect(
      () => result.unwrap(),
      throwsA(
        isA<ApiException>()
            .having((error) => error.message, 'message', '用户名已存在')
            .having((error) => error.code, 'code', 400),
      ),
    );
  });

  test('flag=true 但 data 为 null 也抛错', () {
    final result = ApiResult<String?>.fromJson(
      <String, dynamic>{'flag': true, 'message': '空'},
      (data) => data as String?,
    );
    expect(() => result.unwrap(), throwsA(isA<ApiException>()));
  });

  test('缺少 flag 按失败处理', () {
    final result = ApiResult<String>.fromJson(
      <String, dynamic>{'message': '系统错误'},
      (data) => data.toString(),
    );
    expect(result.flag, isFalse);
    expect(() => result.unwrap(), throwsA(isA<ApiException>()));
  });

  test('requireCodeOk 同时校验 flag 与 code', () {
    expect(
      () => requireCodeOk(
        responseWith(<String, dynamic>{'flag': true, 'code': 200}),
      ),
      returnsNormally,
    );
    expect(
      () => requireCodeOk(
        responseWith(
          <String, dynamic>{'flag': true, 'code': 201, 'message': '验证码错误'},
        ),
      ),
      throwsA(
        isA<ApiException>()
            .having((error) => error.message, 'message', '验证码错误'),
      ),
    );
  });
}
