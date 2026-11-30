import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 登录 / 注册 / 改密都用 `md5(明文)` 传输（后端校验 `bcrypt(md5)`）。
String md5Hex(String input) => md5.convert(utf8.encode(input)).toString();
