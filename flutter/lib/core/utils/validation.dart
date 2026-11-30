final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final RegExp _letterPattern = RegExp('[A-Za-z]');
final RegExp _digitPattern = RegExp(r'\d');

bool isValidEmail(String value) => _emailPattern.hasMatch(value.trim());

/// 密码规则与后端 / 网页一致：≥6 位，且同时包含字母和数字。
bool isValidPassword(String value) {
  if (value.length < 6) return false;
  return _letterPattern.hasMatch(value) && _digitPattern.hasMatch(value);
}
