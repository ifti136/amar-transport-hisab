import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/features/cloud/cloud_controller.dart';
import 'package:transport_hisab/features/cloud/cloud_store.dart';
import 'package:transport_hisab/features/cloud/receipt_providers.dart';

void main() {
  test('signed out never creates a receipt sync service or client', () async {
    final container = ProviderContainer(
      overrides: [
        cloudControllerProvider.overrideWith(
          (ref) => CloudController(store: MemoryCloudStore()),
        ),
      ],
    );
    addTearDown(container.dispose);

    await Future<void>.delayed(Duration.zero);

    expect(container.read(receiptSyncServiceProvider), isNull);
    expect(
      container.read(receiptDisplayServiceProvider).remoteFactory(),
      isNull,
    );
  });
}
