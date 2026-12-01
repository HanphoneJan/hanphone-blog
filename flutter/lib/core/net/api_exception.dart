/// 业务错误：优先展示服务端返回的中文 `message`。
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.code,
    this.isNetwork = false,
    this.isAuth = false,
  });

  final String message;
  final int? code;
  final bool isNetwork;

  /// 登录态失效（401/403 或服务端明确的会话错误）。
  final bool isAuth;

  @override
  String toString() => message;
}
