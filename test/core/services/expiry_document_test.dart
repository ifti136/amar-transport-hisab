import 'dart:ui' show Locale;

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/services/expiry_alert_service.dart';
import 'package:transport_hisab/features/vehicles/vehicle_provider.dart';

void main() {
  test('document keys normalise legacy English labels and localise', () async {
    expect(expiryDocumentKey('Insurance'), kExpiryDocumentInsurance);
    expect(expiryDocumentKey('fitness'), kExpiryDocumentFitness);
    expect(expiryDocumentKey('Tax Token'), kExpiryDocumentTaxToken);
    expect(expiryDocumentKey('tax'), kExpiryDocumentTaxToken);
    expect(expiryDocumentKey('tax_token'), kExpiryDocumentTaxToken);
    expect(expiryDocumentKey('route_permit'), 'route_permit');

    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final bn = await AppLocalizations.delegate.load(const Locale('bn'));

    // Legacy labels still render the localised document name.
    expect(expiryDocumentLabel(en, 'Insurance'), en.documentInsurance);
    expect(expiryDocumentLabel(en, 'Tax Token'), en.documentTaxToken);
    expect(expiryDocumentLabel(en, 'fitness'), en.documentFitness);
    expect(expiryDocumentLabel(bn, 'insurance'), bn.documentInsurance);
    // Unknown values pass through untouched.
    expect(expiryDocumentLabel(en, 'route_permit'), 'route_permit');
  });

  test('expiry alert list honours the settings toggle', () async {
    SharedPreferences.setMockInitialValues({'expiry_alerts_enabled': false});
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final now = DateTime.now();
    await db.into(db.vehicles).insert(
          VehiclesCompanion.insert(
            regNo: 'EXP-1',
            insuranceExpiry: Value(
              DateTime(now.year, now.month, now.day + 5),
            ),
          ),
        );

    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    await container.read(expiryAlertsEnabledProvider.notifier).setEnabled(false);
    await container.read(activeVehiclesProvider.future);
    expect(container.read(vehicleExpiryAlertsListProvider), isEmpty);

    await container.read(expiryAlertsEnabledProvider.notifier).setEnabled(true);
    final alerts = container.read(vehicleExpiryAlertsListProvider);
    expect(alerts, hasLength(1));
    expect(alerts.single.documentType, kExpiryDocumentInsurance);
  });
}
