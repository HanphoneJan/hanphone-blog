import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 登录 / 注册 / 改密：明文走 TLS，`md5(明文)` 作为 `passwordMd5` 一起发，
/// 只用来告诉服务端「password 字段是明文」（老服务端仍按 md5 校验）。
String md5Hex(String input) => md5.convert(utf8.encode(input)).toString();
