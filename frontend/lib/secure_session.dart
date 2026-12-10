import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureSession {
  static const _tokenKey = 'school_library_access_token';
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  Future<String?> readToken() => _storage.read(key: _tokenKey);

  Future<void> saveToken(String token) =>
      _storage.write(key: _tokenKey, value: token);

  Future<void> clear() => _storage.delete(key: _tokenKey);
}
