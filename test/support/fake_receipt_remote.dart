import 'dart:typed_data';

import 'package:transport_hisab/core/sync/receipt_remote.dart';

class ReceiptUploadCall {
  final String objectPath;
  final Uint8List bytes;
  final String contentType;

  const ReceiptUploadCall({
    required this.objectPath,
    required this.bytes,
    required this.contentType,
  });
}

class FakeReceiptRemote implements ReceiptRemote {
  static const String defaultOwner =
      '11111111-1111-4111-8111-111111111111';
  static const String expenseId = '22222222-2222-4222-8222-222222222222';

  @override
  final String ownerId;

  final Map<String, Uint8List> objects = {};
  final List<ReceiptUploadCall> uploads = [];
  final List<String> downloads = [];
  Object? uploadError;
  Object? downloadError;
  Future<void> Function(String objectPath, Uint8List bytes)? onUpload;

  FakeReceiptRemote({this.ownerId = defaultOwner});

  @override
  Future<String> upload(
    String objectPath,
    Uint8List bytes, {
    required String contentType,
  }) async {
    if (uploadError != null) throw uploadError!;
    await onUpload?.call(objectPath, bytes);
    uploads.add(ReceiptUploadCall(
      objectPath: objectPath,
      bytes: bytes,
      contentType: contentType,
    ));
    objects[objectPath] = Uint8List.fromList(bytes);
    return objectPath;
  }

  @override
  Future<Uint8List> download(String objectPath) async {
    downloads.add(objectPath);
    if (downloadError != null) throw downloadError!;
    final object = objects[objectPath];
    if (object == null) {
      throw const ReceiptRemoteException('receipt not found');
    }
    return Uint8List.fromList(object);
  }
}
