import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/features/cloud/cloud_config.dart';

String _jwt(Map<String, dynamic> payload) {
  String part(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part(payload)}.signature';
}

void main() {
  test('normalizes a valid project URL', () {
    final config = CloudConfig.parse(
      ' https://demo.supabase.co/ ',
      'sb_publishable_abcdefghijklmnopqrstuv',
    );
    expect(config.projectUrl, 'https://demo.supabase.co');
    expect(config.host, 'demo.supabase.co');
  });

  test('rejects non-https and lookalike hosts', () {
    const key = 'sb_publishable_abcdefghijklmnopqrstuv';
    expect(() => CloudConfig.parse('http://demo.supabase.co', key),
        throwsA(isA<CloudConfigException>()));
    expect(() => CloudConfig.parse('https://demo.example.com', key),
        throwsA(isA<CloudConfigException>()));
    expect(() => CloudConfig.parse('https://supabase.co', key),
        throwsA(isA<CloudConfigException>()));
    expect(() => CloudConfig.parse('https://demo.supabase.co/rest/v1', key),
        throwsA(isA<CloudConfigException>()));
    expect(() => CloudConfig.parse('demo.supabase.co', key),
        throwsA(isA<CloudConfigException>()));
  });

  test('accepts a legacy anon JWT and rejects service_role', () {
    final anon = CloudConfig.parse(
      'https://demo.supabase.co',
      _jwt({'role': 'anon', 'iss': 'supabase'}),
    );
    expect(anon.publishableKey, startsWith('eyJ'));

    expect(
      () => CloudConfig.parse(
        'https://demo.supabase.co',
        _jwt({'role': 'service_role'}),
      ),
      throwsA(isA<CloudConfigException>()
          .having((e) => e.error, 'error', CloudConfigError.secretKey)),
    );
  });

  test('rejects new secret keys and malformed keys', () {
    expect(
      () => CloudConfig.parse(
          'https://demo.supabase.co', 'sb_secret_abcdefghijklmnop'),
      throwsA(isA<CloudConfigException>()
          .having((e) => e.error, 'error', CloudConfigError.secretKey)),
    );
    for (final key in [
      '',
      'anon-key',
      'eyJ.invalid',
      'sb_publishable_short',
      'sb_publishable_ abcdefghijklmnopqrst'
    ]) {
      expect(
        () => CloudConfig.parse('https://demo.supabase.co', key),
        throwsA(isA<CloudConfigException>()),
        reason: key,
      );
    }
  });
}
