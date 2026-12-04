import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase/supabase.dart';
import 'package:transport_hisab/core/sync/receipt_remote.dart';
import 'package:transport_hisab/features/cloud/supabase_receipt_remote.dart';

import '../../support/fake_receipt_remote.dart';

void main() {
  const owner = FakeReceiptRemote.defaultOwner;
  const expense = FakeReceiptRemote.expenseId;

  group('ReceiptObjectPath', () {
    test('builds a versioned owner-prefixed path', () {
      final path = ReceiptObjectPath.build(
        ownerId: owner,
        expenseSyncId: expense,
        fileVersion: 123456789,
        localPath: '/tmp/receipt.JPG',
      );

      expect(path, '$owner/expenses/$expense/123456789.jpg');
      final parts = ReceiptObjectPath.parse(path);
      expect(parts.ownerId, owner);
      expect(parts.expenseSyncId, expense);
      expect(parts.fileName, '123456789.jpg');
      expect(parts.fileVersion, 123456789);
      expect(parts.extension, '.jpg');
    });

    test('derives safe content types', () {
      expect(ReceiptObjectPath.contentTypeForPath('/a/b.JPG'), 'image/jpeg');
      expect(ReceiptObjectPath.contentTypeForPath('/a/b.jpeg'), 'image/jpeg');
      expect(ReceiptObjectPath.contentTypeForPath('/a/b.png'), 'image/png');
      expect(ReceiptObjectPath.contentTypeForPath('/a/b.webp'), 'image/webp');
      expect(ReceiptObjectPath.contentTypeForPath('/a/b.heic'), 'image/heic');
      expect(ReceiptObjectPath.contentTypeForPath('/a/b.heif'), 'image/heif');
      expect(
        () => ReceiptObjectPath.contentTypeForPath('/a/b.gif'),
        throwsA(isA<ReceiptRemoteException>()),
      );
    });

    test('rejects malformed object paths', () {
      final bad = <String>[
        '',
        '/$owner/expenses/$expense/1.jpg',
        '$owner\\expenses\\$expense\\1.jpg',
        '$owner/expenses/$expense/1.jpg/',
        '$owner//expenses/$expense/1.jpg',
        '$owner/expenses/$expense/../../../1.jpg',
        '$owner/expenses/not-a-uuid/1.jpg',
        '$owner/expenses/$expense/1.gif',
        '$owner/expenses/$expense/0.jpg',
        '$owner/other/$expense/1.jpg',
        '$owner/expenses/$expense/1.jpg/extra',
      ];
      for (final path in bad) {
        expect(
          () => ReceiptObjectPath.parse(path),
          throwsA(isA<ReceiptRemoteException>()),
          reason: path,
        );
      }
    });

    test('rejects an object owned by someone else', () {
      final otherOwner = '33333333-3333-4333-8333-333333333333';
      expect(
        () => ReceiptObjectPath.validateForOwner(
          '$otherOwner/expenses/$expense/1.jpg',
          ownerId: owner,
        ),
        throwsA(isA<ReceiptRemoteException>()),
      );
    });
  });

  group('SupabaseReceiptRemote signed out', () {
    late SupabaseReceiptRemote remote;

    setUp(() {
      final client = SupabaseClient(
        'https://example.supabase.co',
        'publishable-key',
      );
      remote = SupabaseReceiptRemote(client);
    });

    test('owner id throws before any request', () {
      expect(
        () => remote.ownerId,
        throwsA(isA<ReceiptRemoteException>()),
      );
    });

    test('upload refuses while signed out', () async {
      await expectLater(
        remote.upload(
          '$owner/expenses/$expense/1.jpg',
          Uint8List.fromList([1, 2, 3]),
          contentType: 'image/jpeg',
        ),
        throwsA(isA<ReceiptRemoteException>()),
      );
    });

    test('download refuses while signed out', () async {
      await expectLater(
        remote.download('$owner/expenses/$expense/1.jpg'),
        throwsA(isA<ReceiptRemoteException>()),
      );
    });
  });
}
