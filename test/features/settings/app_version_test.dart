import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:transport_hisab/core/services/app_info_provider.dart';
import 'package:transport_hisab/core/widgets/app_version_text.dart';

const _version = AppVersion(version: '1.6.0', buildNumber: '31');

Future<void> _pumpVersionText(
  WidgetTester tester,
  Locale locale, {
  AppVersionTextBuilder? builder,
  Future<AppVersion> Function()? version,
}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appVersionProvider.overrideWith(
          (ref) => version != null ? version() : Future.value(_version),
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
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: AppVersionText(builder: builder),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  test('appVersionProvider maps PackageInfo version and build number',
      () async {
    PackageInfo.setMockInitialValues(
      appName: 'Amar Transport Hisab',
      packageName: 'com.amartransporthisab.transport_hisab',
      version: '1.6.0',
      buildNumber: '31',
      buildSignature: 'test-signature',
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final result = await container.read(appVersionProvider.future);

    expect(result.version, '1.6.0');
    expect(result.buildNumber, '31');
  });

  testWidgets('default version text uses Bengali digits at 360x640 / 1.3x',
      (tester) async {
    await _pumpVersionText(tester, const Locale('bn'));
    await tester.pumpAndSettle();

    expect(find.text('ভার্সন ১.৬.০ (বিল্ড ৩১)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('default version text uses Latin digits at 360x640 / 1.3x',
      (tester) async {
    await _pumpVersionText(tester, const Locale('en'));
    await tester.pumpAndSettle();

    expect(find.text('Version 1.6.0 (Build 31)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings subtitle is localized at 360x640 / 1.3x (bn)',
      (tester) async {
    await _pumpVersionText(
      tester,
      const Locale('bn'),
      builder: (context, l10n, version, buildNumber) =>
          l10n.settingsAboutSubtitle(
        l10n.appTitle,
        version,
        buildNumber,
        l10n.developerName,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'আমার ট্রান্সপোর্ট হিসাব ভার্সন ১.৬.০ (বিল্ড ৩১) • ইফতেখারুল ইসলাম (ifti136)',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings subtitle is localized at 360x640 / 1.3x (en)',
      (tester) async {
    await _pumpVersionText(
      tester,
      const Locale('en'),
      builder: (context, l10n, version, buildNumber) =>
          l10n.settingsAboutSubtitle(
        l10n.appTitle,
        version,
        buildNumber,
        l10n.developerName,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Amar Transport Hisab v1.6.0 (Build 31) • Iftekharul Islam (ifti136)',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a localized loading fallback', (tester) async {
    await _pumpVersionText(
      tester,
      const Locale('en'),
      version: () => Completer<AppVersion>().future,
    );
    await tester.pump();

    expect(find.text('Loading version…'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a localized error fallback', (tester) async {
    await _pumpVersionText(
      tester,
      const Locale('en'),
      version: () => Future<AppVersion>.error(StateError('no package info')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Version unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
