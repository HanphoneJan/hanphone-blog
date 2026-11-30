/// 业务错误：优先展示服务端返回的中文 `message`。
class ApiException implements Exception {
  const ApiException(this.message, {this.code, this.isNetwork = false});

  final String message;
  final int? code;
  final bool isNetwork;

  @override
  String toString() => message;
}
