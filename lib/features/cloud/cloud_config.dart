import 'dart:convert';

/// Credentials for the owner's own Supabase project.
///
/// The URL and publishable key are entered by the user at runtime. They are
/// never compiled into the app or committed to the repository.
class CloudConfig {
  final String projectUrl;
  final String publishableKey;

  const CloudConfig({
    required this.projectUrl,
    required this.publishableKey,
  });

  String get host => Uri.parse(projectUrl).host;

  Map<String, String> toJson() => {
        'project_url': projectUrl,
        'publishable_key': publishableKey,
      };

  static CloudConfig? fromJson(Map<String, dynamic> json) {
    final url = json['project_url'];
    final key = json['publishable_key'];
    if (url is! String || key is! String) return null;
    try {
      return parse(url, key);
    } on CloudConfigException {
      return null;
    }
  }

  /// Validates and normalizes a project URL and publishable key.
  ///
  /// Throws [CloudConfigException] with a stable [CloudConfigError] code so
  /// the UI can show a localized message.
  static CloudConfig parse(String rawUrl, String rawKey) {
    final url = _normalizeUrl(rawUrl);
    final key = rawKey.trim();

    if (key.isEmpty || key.contains(RegExp(r'\s'))) {
      throw const CloudConfigException(CloudConfigError.invalidKey);
    }
    if (key.startsWith('sb_secret_')) {
      throw const CloudConfigException(CloudConfigError.secretKey);
    }

    if (key.startsWith('sb_publishable_')) {
      if (key.length < 24) {
        throw const CloudConfigException(CloudConfigError.invalidKey);
      }
    } else if (key.startsWith('eyJ')) {
      final role = _jwtRole(key);
      if (role == 'service_role') {
        throw const CloudConfigException(CloudConfigError.secretKey);
      }
      if (role != 'anon') {
        throw const CloudConfigException(CloudConfigError.invalidKey);
      }
    } else {
      throw const CloudConfigException(CloudConfigError.invalidKey);
    }

    return CloudConfig(projectUrl: url, publishableKey: key);
  }

  static String _normalizeUrl(String raw) {
    final trimmed = raw.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        (uri.port != 443 && uri.port != 0) ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      throw const CloudConfigException(CloudConfigError.invalidUrl);
    }

    final host = uri.host;
    if (!host.endsWith('.supabase.co') ||
        host == '.supabase.co' ||
        host.contains('..')) {
      throw const CloudConfigException(CloudConfigError.invalidUrl);
    }

    return 'https://$host';
  }

  /// Reads the `role` claim without verifying the signature. This is only
  /// used to reject secret keys; the server still verifies every token.
  static String? _jwtRole(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final payload =
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
      final decoded = jsonDecode(payload);
      if (decoded is! Map<String, dynamic>) return null;
      final role = decoded['role'];
      return role is String ? role : null;
    } catch (_) {
      return null;
    }
  }
}

enum CloudConfigError { invalidUrl, invalidKey, secretKey }

class CloudConfigException implements Exception {
  final CloudConfigError error;

  const CloudConfigException(this.error);
}
