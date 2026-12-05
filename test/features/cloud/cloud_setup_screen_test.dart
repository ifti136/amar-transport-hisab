import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/sync/sync_status.dart';
import 'package:transport_hisab/features/cloud/cloud_config.dart';
import 'package:transport_hisab/features/cloud/cloud_controller.dart';
import 'package:transport_hisab/features/cloud/cloud_setup_screen.dart';
import 'package:transport_hisab/features/cloud/cloud_store.dart';
import 'package:transport_hisab/features/cloud/sync_providers.dart';

class _SignedInCloudController extends CloudController {
  _SignedInCloudController() : super(store: MemoryCloudStore()) {
    state = const CloudState(
      ready: true,
      config: CloudConfig(
        projectUrl: 'https://demo.supabase.co',
        publishableKey: 'sb_publishable_abcdefghijklmnopqrstuv',
      ),
      email: 'owner@example.com',
      userId: 'user-1',
    );
  }
}

Future<void> pumpScreen(
  WidgetTester tester,
  Locale locale, {
  List<Override> overrides = const [],
}) async {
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
        ...overrides,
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
        home: const CloudSetupScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('cloud setup renders at 360x640 / 1.3x (en)', (tester) async {
    await pumpScreen(tester, const Locale('en'));
    expect(find.text('Supabase cloud'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Copy setup SQL'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cloud setup renders at 360x640 / 1.3x (bn)', (tester) async {
    await pumpScreen(tester, const Locale('bn'));
    expect(find.text('সুপাবেজ ক্লাউড'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('সেটআপ SQL কপি করুন'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid URL shows a localized error', (tester) async {
    await pumpScreen(tester, const Locale('en'));
    await tester.enterText(
        find.byType(TextFormField).first, 'http://demo.supabase.co');
    await tester.enterText(find.byType(TextFormField).at(1),
        'sb_publishable_abcdefghijklmnopqrstuv');
    await tester.tap(find.text('Save and connect'));
    await tester.pumpAndSettle();
    expect(find.text('URL must be https://<project>.supabase.co.'),
        findsOneWidget);
  });

  testWidgets('signed-in cloud setup shows Not synced yet at 360x640 / 1.3x',
      (tester) async {
    await pumpScreen(
      tester,
      const Locale('en'),
      overrides: [
        cloudControllerProvider.overrideWith(
          (ref) => _SignedInCloudController(),
        ),
        syncStateProvider.overrideWithValue(
          const SyncViewState(available: true),
        ),
      ],
    );

    await tester.scrollUntilVisible(
      find.text('Not synced yet'),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.text('Not synced yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('signed-in cloud setup shows the last sync time', (tester) async {
    await pumpScreen(
      tester,
      const Locale('en'),
      overrides: [
        cloudControllerProvider.overrideWith(
          (ref) => _SignedInCloudController(),
        ),
        syncStateProvider.overrideWithValue(
          SyncViewState(
            available: true,
            push: SyncPushState(
              status: SyncPushStatus.synced,
              lastSyncedAt: DateTime(2026, 4, 5, 9, 30),
            ),
          ),
        ),
      ],
    );

    await tester.scrollUntilVisible(
      find.textContaining('Last synced'),
      300,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.textContaining('Last synced'), findsOneWidget);
    expect(find.text('Not synced yet'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
