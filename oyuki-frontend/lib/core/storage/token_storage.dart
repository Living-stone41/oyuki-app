import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the JWT access and refresh tokens in the phone's secure storage,
/// with an in-memory copy so every request doesn't hit the disk.
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _accessKey = 'oyuki_access_token';
  static const _refreshKey = 'oyuki_refresh_token';

  final FlutterSecureStorage _storage;
  String? _access;
  String? _refresh;
  bool _loaded = false;

  Future<void> _load() async {
    if (_loaded) return;
    try {
      _access = await _storage.read(key: _accessKey);
      _refresh = await _storage.read(key: _refreshKey);
    } catch (_) {
      // Corrupted storage (e.g. after an app reinstall): start signed out.
      _access = null;
      _refresh = null;
    }
    _loaded = true;
  }

  Future<String?> get accessToken async {
    await _load();
    return _access;
  }

  Future<String?> get refreshToken async {
    await _load();
    return _refresh;
  }

  Future<void> save({required String access, String? refresh}) async {
    await _load();
    _access = access;
    await _storage.write(key: _accessKey, value: access);
    if (refresh != null) {
      _refresh = refresh;
      await _storage.write(key: _refreshKey, value: refresh);
    }
  }

  Future<void> clear() async {
    _access = null;
    _refresh = null;
    _loaded = true;
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
  }
}
