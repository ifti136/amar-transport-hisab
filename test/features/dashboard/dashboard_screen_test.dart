import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transport_hisab/core/services/business_name_provider.dart';
import 'package:transport_hisab/core/theme/app_theme.dart';
import 'package:transport_hisab/domain/accounting/models.dart';
import 'package:transport_hisab/features/dashboard/dashboard_provider.dart';
import 'package:transport_hisab/features/dashboard/dashboard_screen.dart';

DashboardData _dashboard({List<ExpiryAlert> expiryAlerts = const []}) =>
    DashboardData(
      totalRevenuePaisa: 123456789,
      totalExpensePaisa: 4567890,
      operatingProfitPaisa: 12345678,
      salaryExpensePaisa: 2345678,
      loanInterestPaisa: 123456,
      profitPaisa: 9876544,
      cashReceivedPaisa: 123456789,
      cashPaidPaisa: 98765432,
      cashBalancePaisa: 24691357,
      cashOpeningBalancePaisa: 99999999,
      cashClosingBalancePaisa: 123456789,
      vanNetCashTotalPaisa: 0,
      unallocatedCashPaisa: 123456789,
      totalOutstandingPaisa: 4567890,
      refundDuePaisa: 0,
      totalCreditPaisa: 123456,
      loanOutstandingPaisa: 9876543,
      driverBalancePaisa: 2345678,
      vanSummaries: const [],
      expiryAlerts: expiryAlerts,
    );

void main() {
  testWidgets('figure captions use label small and fit 360x640 / 1.3x (bn)',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final l10n = await AppLocalizations.delegate.load(const Locale('bn'));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dashboardProvider.overrideWith((ref) async => _dashboard()),
          initialBusinessNameProvider.overrideWithValue('টেস্ট'),
        ],
        child: MaterialApp(
          locale: const Locale('bn'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: lightTheme(true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final caption = tester.widget<Text>(
      find.textContaining(l10n.profitOperatingLabel).first,
    );
    expect(caption.style?.fontSize, 11);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expiry strip shows 0 days left today and only negatives expired',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final now = DateTime.now();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dashboardProvider.overrideWith(
            (ref) async => _dashboard(
              expiryAlerts: [
                ExpiryAlert(
                  vehicleId: 1,
                  vehicleRegNo: 'VAN-1',
                  type: 'insurance',
                  expiryDate: now,
                  daysLeft: 0,
                ),
                ExpiryAlert(
                  vehicleId: 2,
                  vehicleRegNo: 'VAN-2',
                  type: 'insurance',
                  expiryDate: now.subtract(const Duration(days: 1)),
                  daysLeft: -1,
                ),
              ],
            ),
          ),
          initialBusinessNameProvider.overrideWithValue('Test'),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: lightTheme(false),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: const DashboardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
          'VAN-1 • ${l10n.documentInsurance}: ${l10n.expiryDaysLeft(0)}'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
          'VAN-1 • ${l10n.documentInsurance}: ${l10n.expiryExpired}'),
      findsNothing,
    );
    expect(
      find.textContaining(
          'VAN-2 • ${l10n.documentInsurance}: ${l10n.expiryExpired}'),
      findsOneWidget,
    );
  });
}
