import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/features/cloud/cloud_controller.dart';
import 'package:transport_hisab/features/cloud/cloud_store.dart';

void main() {
  test('starts unconfigured and ready without creating a client', () async {
    final controller = CloudController(store: MemoryCloudStore());
    addTearDown(controller.dispose);
    await Future<void>.delayed(Duration.zero);

    expect(controller.state.ready, isTrue);
    expect(controller.state.config, isNull);
    expect(controller.state.error, isNull);
  });

  test('invalid URL sets an error and does not persist config', () async {
    final store = MemoryCloudStore();
    final controller = CloudController(store: store);
    addTearDown(controller.dispose);
    await Future<void>.delayed(Duration.zero);

    await controller.saveConfig(
      'http://demo.supabase.co',
      'sb_publishable_abcdefghijklmnopqrstuv',
    );

    expect(controller.state.error, CloudError.invalidUrl);
    expect(store.config, isNull);
  });

  test('valid config is persisted and activated', () async {
    final store = MemoryCloudStore();
    final controller = CloudController(store: store);
    addTearDown(controller.dispose);
    await Future<void>.delayed(Duration.zero);

    await controller.saveConfig(
      'https://demo.supabase.co/',
      'sb_publishable_abcdefghijklmnopqrstuv',
    );

    expect(controller.state.error, isNull);
    expect(controller.state.notice, CloudNotice.saved);
    expect(controller.state.config?.projectUrl, 'https://demo.supabase.co');
    expect(store.config?.projectUrl, 'https://demo.supabase.co');
  });

  test('service_role key is rejected before saving', () async {
    final store = MemoryCloudStore();
    final controller = CloudController(store: store);
    addTearDown(controller.dispose);
    await Future<void>.delayed(Duration.zero);

    await controller.saveConfig(
      'https://demo.supabase.co',
      'sb_secret_abcdefghijklmnopqrstuv',
    );

    expect(controller.state.error, CloudError.secretKey);
    expect(store.config, isNull);
  });
}
