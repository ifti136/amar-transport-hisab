import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'cloud_config.dart';

/// Persistence boundary for cloud configuration and the auth session.
///
/// All values are kept in Android Keystore-backed secure storage. The session
/// is stored separately from the project credentials so signing out does not
/// wipe the project setup.
abstract class CloudStore {
  Future<CloudConfig?> readConfig();
  Future<void> saveConfig(CloudConfig config);
  Future<void> clearConfig();
  Future<String?> readSession();
  Future<void> saveSession(String sessionJson);
  Future<void> clearSession();
}

class SecureCloudStore implements CloudStore {
  static const _urlKey = 'cloud_project_url';
  static const _keyKey = 'cloud_publishable_key';
  static const _sessionKey = 'cloud_auth_session';

  final FlutterSecureStorage _storage;

  SecureCloudStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
                resetOnError: true,
              ),
            );

  @override
  Future<CloudConfig?> readConfig() async {
    final url = await _storage.read(key: _urlKey);
    final key = await _storage.read(key: _keyKey);
    if (url == null || key == null) return null;
    return CloudConfig.fromJson({
      'project_url': url,
      'publishable_key': key,
    });
  }

  @override
  Future<void> saveConfig(CloudConfig config) async {
    await _storage.write(key: _urlKey, value: config.projectUrl);
    await _storage.write(key: _keyKey, value: config.publishableKey);
  }

  @override
  Future<void> clearConfig() async {
    await _storage.delete(key: _urlKey);
    await _storage.delete(key: _keyKey);
    await clearSession();
  }

  @override
  Future<String?> readSession() => _storage.read(key: _sessionKey);

  @override
  Future<void> saveSession(String sessionJson) =>
      _storage.write(key: _sessionKey, value: sessionJson);

  @override
  Future<void> clearSession() => _storage.delete(key: _sessionKey);
}

/// Test double used by unit tests; keeps values in memory only.
class MemoryCloudStore implements CloudStore {
  CloudConfig? config;
  String? session;

  MemoryCloudStore({this.config, this.session});

  @override
  Future<CloudConfig?> readConfig() async => config;

  @override
  Future<void> saveConfig(CloudConfig value) async => config = value;

  @override
  Future<void> clearConfig() async {
    config = null;
    session = null;
  }

  @override
  Future<String?> readSession() async => session;

  @override
  Future<void> saveSession(String sessionJson) async => session = sessionJson;

  @override
  Future<void> clearSession() async => session = null;
}
