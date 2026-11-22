import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/features/vehicles/widgets/vehicle_summary_card.dart';

Future<void> pumpCard(
  WidgetTester tester,
  Locale locale, {
  Map<String, int?> expiry = const {'insurance': 3, 'fitness': 20, 'tax': 100},
  String regNo = 'ঢাকা মেট্রো-গ-১১-২৩৪৫',
  double textScale = 1.3,
  bool settleGolden = false,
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
        textScaler: TextScaler.linear(textScale),
      ),
      child: child ?? const SizedBox.shrink(),
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: VehicleSummaryCard(
          regNo: regNo,
          type: 'Covered Van',
          icon: Icons.directions_bus,
          expiry: expiry,
          onTap: () {},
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

  if (settleGolden) {
    await tester.pumpAndSettle();
  }

  expect(tester.takeException(), isNull);

  final regNoText = tester.widget<Text>(find.text(regNo));
  expect(regNoText.maxLines, 1);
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

  testWidgets('three expiry chips render in one row', (tester) async {
    await pumpCard(tester, const Locale('en'));
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.textContaining(l10n.expiryInsuranceShort), findsOneWidget);
    expect(find.textContaining(l10n.expiryFitnessShort), findsOneWidget);
    expect(find.textContaining(l10n.expiryTaxShort), findsOneWidget);
  });

  testWidgets('no expiry chips when all dates are null', (tester) async {
    await pumpCard(
      tester,
      const Locale('en'),
      expiry: const {'insurance': null, 'fitness': null, 'tax': null},
    );
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.textContaining(l10n.expiryInsuranceShort), findsNothing);
  });

  testWidgets('long registration number ellipsises without overflow',
      (tester) async {
    const longName =
        'ঢাকা মেট্রো-গ-১১-২৩৪৫-একটি-অত্যন্ত-দীর্ঘ-নিবন্ধন-নম্বর';
    await pumpCard(tester, const Locale('bn'), regNo: longName);
    expect(find.text(longName), findsOneWidget);
  });

  testWidgets('no overflow at text scale 1.5', (tester) async {
    await pumpCard(tester, const Locale('en'), textScale: 1.5);
  });

  testWidgets('golden: card at 360 dp width', (tester) async {
    await pumpCard(
      tester,
      const Locale('en'),
      expiry: const {'insurance': 3, 'fitness': 20, 'tax': 100},
      textScale: 1.0,
      settleGolden: true,
    );
    await expectLater(
      find.byType(VehicleSummaryCard),
      matchesGoldenFile('goldens/vehicle_summary_card_360.png'),
    );
  });
}
