import 'dart:typed_data';

import 'package:supabase/supabase.dart';

import '../../core/sync/receipt_remote.dart';

/// [ReceiptRemote] backed by the private `receipts` Storage bucket.
///
/// The Storage policies in `supabase/schema.sql` restrict every object to an
/// owner-prefixed folder. This adapter also validates the path before making a
/// request and refuses to operate while signed out.
class SupabaseReceiptRemote implements ReceiptRemote {
  final SupabaseClient _client;

  SupabaseReceiptRemote(this._client);

  @override
  String get ownerId {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const ReceiptRemoteException('Sign in before using receipts');
    }
    if (!ReceiptObjectPath.isUuid(userId)) {
      throw const ReceiptRemoteException('Invalid signed-in owner id');
    }
    return userId;
  }

  @override
  Future<String> upload(
    String objectPath,
    Uint8List bytes, {
    required String contentType,
  }) async {
    final owner = ownerId;
    ReceiptObjectPath.validateForOwner(objectPath, ownerId: owner);
    if (bytes.isEmpty) {
      throw const ReceiptRemoteException('Receipt image is empty');
    }
    if (bytes.length >= ReceiptObjectPath.maxFileBytes) {
      throw const ReceiptRemoteException('Receipt image is too large');
    }

    try {
      await _client.storage.from(ReceiptObjectPath.bucket).uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(upsert: true, contentType: contentType),
          );
      return objectPath;
    } catch (error) {
      throw ReceiptRemoteException('Could not upload receipt', error);
    }
  }

  @override
  Future<Uint8List> download(String objectPath) async {
    final owner = ownerId;
    ReceiptObjectPath.validateForOwner(objectPath, ownerId: owner);

    try {
      return await _client.storage
          .from(ReceiptObjectPath.bucket)
          .download(objectPath);
    } catch (error) {
      throw ReceiptRemoteException('Could not download receipt', error);
    }
  }
}
