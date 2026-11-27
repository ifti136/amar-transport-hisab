import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/features/cloud/cloud_config.dart';
import 'package:transport_hisab/features/cloud/cloud_controller.dart';

Future<(HttpServer, CloudConfig)> _server(int status) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    expect(request.uri.path, '/rest/v1/');
    expect(request.headers.value('apikey'), 'sb_publishable_test_key_123456');
    request.response.statusCode = status;
    await request.response.close();
  });
  return (
    server,
    CloudConfig(
      projectUrl: 'http://127.0.0.1:${server.port}',
      publishableKey: 'sb_publishable_test_key_123456',
    ),
  );
}

void main() {
  test('200 means connected', () async {
    final (server, config) = await _server(200);
    addTearDown(() => server.close(force: true));
    expect(await probeCloudConnection(config), isNull);
  });

  test('401 and 403 mean a bad key', () async {
    for (final status in [401, 403]) {
      final (server, config) = await _server(status);
      expect(await probeCloudConnection(config), CloudError.invalidKey);
      await server.close(force: true);
    }
  });

  test('404 means a bad project URL', () async {
    final (server, config) = await _server(404);
    addTearDown(() => server.close(force: true));
    expect(await probeCloudConnection(config), CloudError.notFound);
  });

  test('5xx means a server error', () async {
    final (server, config) = await _server(503);
    addTearDown(() => server.close(force: true));
    expect(await probeCloudConnection(config), CloudError.server);
  });
}
