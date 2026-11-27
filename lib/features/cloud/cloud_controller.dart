import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase/supabase.dart';

import 'cloud_config.dart';
import 'cloud_store.dart';

enum CloudError {
  invalidUrl,
  invalidKey,
  secretKey,
  invalidCredentials,
  emailNotConfirmed,
  userExists,
  weakPassword,
  rateLimited,
  notFound,
  network,
  server,
  unknown,
}

enum CloudNotice {
  saved,
  signedIn,
  signedUp,
  confirmEmail,
  signedOut,
  connectionOk,
}

class CloudState {
  final bool ready;
  final CloudConfig? config;
  final String? email;
  final String? userId;
  final bool busy;
  final CloudNotice? notice;
  final CloudError? error;

  const CloudState({
    this.ready = false,
    this.config,
    this.email,
    this.userId,
    this.busy = false,
    this.notice,
    this.error,
  });

  bool get isConfigured => config != null;
  bool get isSignedIn => email != null;

  static const _unset = Object();

  CloudState copyWith({
    bool? ready,
    Object? config = _unset,
    Object? email = _unset,
    Object? userId = _unset,
    bool? busy,
    Object? notice = _unset,
    Object? error = _unset,
  }) {
    return CloudState(
      ready: ready ?? this.ready,
      config: identical(config, _unset) ? this.config : config as CloudConfig?,
      email: identical(email, _unset) ? this.email : email as String?,
      userId: identical(userId, _unset) ? this.userId : userId as String?,
      busy: busy ?? this.busy,
      notice: identical(notice, _unset) ? this.notice : notice as CloudNotice?,
      error: identical(error, _unset) ? this.error : error as CloudError?,
    );
  }
}

typedef CloudProbe = Future<CloudError?> Function(CloudConfig config);
typedef SupabaseClientFactory = SupabaseClient Function(CloudConfig config);

SupabaseClient defaultSupabaseClientFactory(CloudConfig config) {
  return SupabaseClient(
    config.projectUrl,
    config.publishableKey,
    authOptions: const AuthClientOptions(autoRefreshToken: true),
  );
}

/// Verifies the URL and key with a REST request. No table schema is required.
Future<CloudError?> probeCloudConnection(CloudConfig config) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client
        .getUrl(Uri.parse('${config.projectUrl}/rest/v1/'))
        .timeout(const Duration(seconds: 8));
    request.headers.set('apikey', config.publishableKey);
    request.headers.set('Authorization', 'Bearer ${config.publishableKey}');
    final response = await request.close().timeout(const Duration(seconds: 8));
    await response.drain<void>();
    if (response.statusCode >= 200 && response.statusCode < 300) return null;
    if (response.statusCode == 401 || response.statusCode == 403) {
      return CloudError.invalidKey;
    }
    if (response.statusCode == 404) return CloudError.notFound;
    return CloudError.server;
  } on SocketException {
    return CloudError.network;
  } on HandshakeException {
    return CloudError.network;
  } on TimeoutException {
    return CloudError.network;
  } on HttpException {
    return CloudError.network;
  } finally {
    client.close(force: true);
  }
}

class CloudController extends StateNotifier<CloudState> {
  final CloudStore _store;
  final SupabaseClientFactory _clientFactory;
  final CloudProbe _probe;
  final List<StreamSubscription<AuthState>> _subscriptions = [];
  SupabaseClient? _client;

  CloudController({
    CloudStore? store,
    SupabaseClientFactory? clientFactory,
    CloudProbe? probe,
  })  : _store = store ?? SecureCloudStore(),
        _clientFactory = clientFactory ?? defaultSupabaseClientFactory,
        _probe = probe ?? probeCloudConnection,
        super(const CloudState()) {
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    try {
      final config = await _store.readConfig();
      if (config != null) {
        await _activate(config, restoreSession: true);
      }
      if (mounted) state = state.copyWith(ready: true);
    } catch (_) {
      if (mounted) {
        state = state.copyWith(ready: true, error: CloudError.unknown);
      }
    }
  }

  Future<void> saveConfig(String url, String key) async {
    final config = _parse(url, key);
    if (config == null) return;

    state = state.copyWith(busy: true, notice: null, error: null);
    try {
      await _store.saveConfig(config);
      await _store.clearSession();
      await _activate(config);
      if (mounted)
        state = state.copyWith(busy: false, notice: CloudNotice.saved);
    } catch (_) {
      if (mounted) {
        state = state.copyWith(busy: false, error: CloudError.unknown);
      }
    }
  }

  Future<void> testConnection(String url, String key) async {
    final config = _parse(url, key);
    if (config == null) return;

    state = state.copyWith(busy: true, notice: null, error: null);
    CloudError? error;
    try {
      error = await _probe(config);
    } catch (_) {
      error = CloudError.unknown;
    }
    if (!mounted) return;
    state = state.copyWith(
      busy: false,
      notice: error == null ? CloudNotice.connectionOk : null,
      error: error,
    );
  }

  Future<void> signIn(String email, String password) async {
    final client = _client;
    if (client == null) return;
    state = state.copyWith(busy: true, notice: null, error: null);
    try {
      await client.auth
          .signInWithPassword(email: email.trim(), password: password);
      if (mounted)
        state = state.copyWith(busy: false, notice: CloudNotice.signedIn);
    } catch (error) {
      if (mounted) {
        state = state.copyWith(busy: false, error: _mapAuthError(error));
      }
    }
  }

  Future<void> signUp(String email, String password) async {
    final client = _client;
    if (client == null) return;
    state = state.copyWith(busy: true, notice: null, error: null);
    try {
      final response = await client.auth.signUp(
        email: email.trim(),
        password: password,
      );
      if (!mounted) return;
      state = state.copyWith(
        busy: false,
        notice: response.session == null
            ? CloudNotice.confirmEmail
            : CloudNotice.signedUp,
      );
    } catch (error) {
      if (mounted) {
        state = state.copyWith(busy: false, error: _mapAuthError(error));
      }
    }
  }

  Future<void> signOut() async {
    final client = _client;
    if (client == null) return;
    state = state.copyWith(busy: true, notice: null, error: null);
    try {
      await client.auth.signOut();
      await _store.clearSession();
      if (mounted) {
        state = state.copyWith(
          busy: false,
          email: null,
          userId: null,
          notice: CloudNotice.signedOut,
        );
      }
    } catch (_) {
      if (mounted) {
        state = state.copyWith(busy: false, error: CloudError.unknown);
      }
    }
  }

  Future<void> removeConfig() async {
    await _deactivate();
    await _store.clearConfig();
    if (mounted) {
      state = const CloudState(ready: true);
    }
  }

  SupabaseClient? get client => _client;

  void clearFeedback() {
    if (!mounted) return;
    state = state.copyWith(notice: null, error: null);
  }

  CloudConfig? _parse(String url, String key) {
    try {
      return CloudConfig.parse(url, key);
    } on CloudConfigException catch (e) {
      if (mounted) {
        state = state.copyWith(
          busy: false,
          notice: null,
          error: switch (e.error) {
            CloudConfigError.invalidUrl => CloudError.invalidUrl,
            CloudConfigError.invalidKey => CloudError.invalidKey,
            CloudConfigError.secretKey => CloudError.secretKey,
          },
        );
      }
      return null;
    }
  }

  Future<void> _activate(CloudConfig config,
      {bool restoreSession = false}) async {
    await _deactivate();
    final client = _clientFactory(config);
    _client = client;
    _subscriptions.add(client.auth.onAuthStateChange.listen(_persistSession));

    if (restoreSession) {
      final stored = await _store.readSession();
      if (stored != null) {
        try {
          await client.auth.setInitialSession(stored);
        } catch (_) {
          await _store.clearSession();
        }
      }
    }

    if (!mounted) return;
    state = state.copyWith(
      config: config,
      email: client.auth.currentUser?.email,
      userId: client.auth.currentUser?.id,
      error: null,
    );
  }

  Future<void> _deactivate() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    final client = _client;
    _client = null;
    if (client != null) await client.dispose();
  }

  void _persistSession(AuthState authState) {
    final session = authState.session;
    if (session == null) {
      unawaited(_store.clearSession());
      if (mounted) state = state.copyWith(email: null, userId: null);
      return;
    }
    unawaited(_store.saveSession(jsonEncode(session.toJson())));
    if (mounted) {
      state =
          state.copyWith(email: session.user.email, userId: session.user.id);
    }
  }

  CloudError _mapAuthError(Object error) {
    if (error is SocketException ||
        error is TimeoutException ||
        error is AuthRetryableFetchException) {
      return CloudError.network;
    }
    if (error is AuthException) {
      return switch (error.code) {
        'invalid_credentials' ||
        'invalid_grant' =>
          CloudError.invalidCredentials,
        'email_not_confirmed' => CloudError.emailNotConfirmed,
        'user_already_exists' || 'email_exists' => CloudError.userExists,
        'weak_password' => CloudError.weakPassword,
        'over_email_send_rate_limit' ||
        'over_request_rate_limit' =>
          CloudError.rateLimited,
        _ => CloudError.unknown,
      };
    }
    return CloudError.unknown;
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
    final client = _client;
    _client = null;
    if (client != null) unawaited(client.dispose());
    super.dispose();
  }
}

final cloudControllerProvider =
    StateNotifierProvider<CloudController, CloudState>((ref) {
  return CloudController();
});
