import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../utils/log.dart';

/// 安全存储：移动端 Keystore / Keychain，桌面 Keychain / DPAPI / libsecret。
///
/// Linux 没有运行中的 keyring 时会抛 `PlatformException(KeyringLocked)`。
/// 此时降级为「仅本次登录」：值只留在内存，不写明文文件。
class SecureStore {
  SecureStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const String authKey = 'hanphone.auth.session';

  final FlutterSecureStorage _storage;
  final Map<String, String> _memory = <String, String>{};
  bool _degraded = false;

  bool get isDegraded => _degraded;

  Future<String?> read(String key) async {
    if (_degraded) return _memory[key];
    try {
      return await _storage.read(key: key);
    } on PlatformException catch (error) {
      _degraded = true;
      AppLog.w('secure storage unavailable, fallback to memory', error);
      return _memory[key];
    } catch (error) {
      _degraded = true;
      AppLog.w('secure storage read failed, fallback to memory', error);
      return _memory[key];
    }
  }

  Future<void> write(String key, String value) async {
    _memory[key] = value;
    if (_degraded) return;
    try {
      await _storage.write(key: key, value: value);
    } on PlatformException catch (error) {
      _degraded = true;
      AppLog.w('secure storage unavailable, fallback to memory', error);
    } catch (error) {
      _degraded = true;
      AppLog.w('secure storage write failed, fallback to memory', error);
    }
  }

  Future<void> delete(String key) async {
    _memory.remove(key);
    if (_degraded) return;
    try {
      await _storage.delete(key: key);
    } on PlatformException catch (error) {
      _degraded = true;
      AppLog.w('secure storage delete failed', error);
    } catch (error) {
      AppLog.w('secure storage delete failed', error);
    }
  }
}
