import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/features/vehicles/widgets/vehicle_summary_card.dart';

Future<void> pumpCard(
  WidgetTester tester,
  Locale locale, {
  Map<String, int?> expiry = const {'insurance': 3, 'fitness': 20, 'tax': 100},
}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: const TextScaler.linear(1.3),
      ),
      child: child ?? const SizedBox.shrink(),
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: VehicleSummaryCard(
          regNo: 'ঢাকা মেট্রো-গ-১১-২৩৪৫',
          type: 'Covered Van',
          icon: Icons.directions_bus,
          expiry: expiry,
          metrics: const [
            VehicleSummaryMetric(label: 'Trips (this month)', value: '12'),
            VehicleSummaryMetric(
                label: 'Profit (this month)', value: '৳১,২৩,৪৫৬'),
            VehicleSummaryMetric(label: 'Van net cash', value: '-৳৯৮,৭৬৫'),
            VehicleSummaryMetric(
                label: 'Trip outstanding (all time)', value: '৳৪,৫৬,৭৮৯'),
          ],
        ),
      ),
    ),
  ));

  expect(tester.takeException(), isNull);

  final regNoText = tester.widget<Text>(
    find.text('ঢাকা মেট্রো-গ-১১-২৩৪৫'),
  );
  expect(regNoText.textAlign, TextAlign.center);
  expect(regNoText.maxLines, 2);
  expect(regNoText.overflow, TextOverflow.ellipsis);
}

void main() {
  testWidgets('vehicle card does not overflow at 360x640 / 1.3x (bn)',
      (tester) async {
    await pumpCard(tester, const Locale('bn'));
    expect(find.text('ঢাকা মেট্রো-গ-১১-২৩৪৫'), findsOneWidget);
  });

  testWidgets('vehicle card does not overflow at 360x640 / 1.3x (en)',
      (tester) async {
    await pumpCard(tester, const Locale('en'));
    expect(find.text('ঢাকা মেট্রো-গ-১১-২৩৪৫'), findsOneWidget);
  });

  testWidgets('a document expiring today shows 0 days left, not expired',
      (tester) async {
    await pumpCard(
      tester,
      const Locale('en'),
      expiry: const {'insurance': 0},
    );
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));

    expect(
      find.textContaining(l10n.expiryDaysLeft(0)),
      findsOneWidget,
    );
    expect(find.textContaining(l10n.expiryExpired), findsNothing);
  });
}
