import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/features/cloud/cloud_backups_screen.dart';
import 'package:transport_hisab/features/cloud/cloud_controller.dart';
import 'package:transport_hisab/features/cloud/cloud_store.dart';

Future<void> pumpScreen(WidgetTester tester, Locale locale) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        cloudControllerProvider.overrideWith(
          (ref) => CloudController(store: MemoryCloudStore()),
        ),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
        home: const CloudBackupsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('asks for sign-in at 360x640 / 1.3x (en)', (tester) async {
    await pumpScreen(tester, const Locale('en'));
    expect(find.text('Sign in to manage cloud backups.'), findsOneWidget);
    expect(find.text('Open cloud setup'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('asks for sign-in at 360x640 / 1.3x (bn)', (tester) async {
    await pumpScreen(tester, const Locale('bn'));
    expect(find.text('ক্লাউড ব্যাকআপ পরিচালনা করতে সাইন ইন করুন।'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
