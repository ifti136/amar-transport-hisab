import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/services/receipt_display_service.dart';
import 'package:transport_hisab/features/cloud/receipt_providers.dart';
import 'package:transport_hisab/features/money/receipt_photo.dart';

import '../../support/fake_receipt_remote.dart';

class _RetryDisplay extends ReceiptDisplayService {
  final File file;
  bool fail = true;
  int resolves = 0;

  _RetryDisplay(this.file) : super(remoteFactory: () => null);

  @override
  Future<File> resolve(Expense expense) async {
    resolves++;
    if (fail) {
      throw const ReceiptDisplayException(ReceiptDisplayError.downloadFailed);
    }
    return file;
  }

  @override
  Future<void> clearCache() async {}
}

void main() {
  testWidgets('shows a retryable error and then the downloaded image',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final expense = Expense(
      id: 1,
      vehicleId: 1,
      category: 'maintenance',
      amountPaisa: 10000,
      expenseDate: DateTime(2026, 1, 1),
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
      photoObjectPath:
          '${FakeReceiptRemote.defaultOwner}/expenses/'
          '${FakeReceiptRemote.expenseId}/123.png',
      syncId: FakeReceiptRemote.expenseId,
      dirty: false,
    );

    final display = _RetryDisplay(File('/tmp/receipt.png'));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          receiptDisplayServiceProvider.overrideWithValue(display),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(child: ReceiptPhoto(expense: expense)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Receipt image is unavailable.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(display.resolves, 1);
    expect(tester.takeException(), isNull);

    display.fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Receipt image is unavailable.'), findsNothing);
    expect(display.resolves, 2);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
  });
}
