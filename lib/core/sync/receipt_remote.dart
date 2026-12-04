import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// Error raised by the receipt transport before a request can be made.
class ReceiptRemoteException implements Exception {
  final String message;
  final Object? cause;

  const ReceiptRemoteException(this.message, [this.cause]);

  @override
  String toString() => 'ReceiptRemoteException: $message';
}

/// Transport boundary for private receipt photos in Supabase Storage.
///
/// Object paths are owner-prefixed so the Storage policies can restrict every
/// object to the signed-in owner. The adapter never receives the owner id from
/// the UI; [ownerId] is read from the current session.
abstract class ReceiptRemote {
  /// Current signed-in owner. Implementations must throw
  /// [ReceiptRemoteException] when signed out instead of making a request.
  String get ownerId;

  /// Uploads [bytes] to the private `receipts` bucket. Returns [objectPath].
  Future<String> upload(
    String objectPath,
    Uint8List bytes, {
    required String contentType,
  });

  /// Downloads an object from the private `receipts` bucket.
  Future<Uint8List> download(String objectPath);
}

/// Parsed receipt object path:
/// `<owner>/expenses/<expense-sync-id>/<file-version>.<ext>`.
class ReceiptObjectPath {
  static const String bucket = 'receipts';
  static const int maxFileBytes = 10 * 1024 * 1024;

  static const Set<String> _extensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'heif',
  };

  static final RegExp _fileName = RegExp(
    r'^([1-9][0-9]*)\.([a-z0-9]+)$',
  );

  static bool isUuid(String value) =>
      Uuid.isValidUUIDFormat(fromString: value);

  static String normalizeExtension(String extension) {
    final normalized = extension.toLowerCase();
    final withoutDot = normalized.startsWith('.')
        ? normalized.substring(1)
        : normalized;
    if (!_extensions.contains(withoutDot)) {
      throw ReceiptRemoteException('Unsupported receipt image type: $extension');
    }
    return '.$withoutDot';
  }

  static String extensionForPath(String localPath) =>
      normalizeExtension(p.extension(localPath));

  static String contentTypeForPath(String localPath) {
    switch (normalizeExtension(p.extension(localPath))) {
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.png':
        return 'image/png';
      case '.webp':
        return 'image/webp';
      case '.heic':
        return 'image/heic';
      case '.heif':
        return 'image/heif';
    }
    throw ReceiptRemoteException('Unsupported receipt image type: $localPath');
  }

  /// Builds a deterministic, versioned path. The version normally comes from
  /// the local file's modification time so retries reuse the same object while
  /// a replacement gets a new name.
  static String build({
    required String ownerId,
    required String expenseSyncId,
    required int fileVersion,
    required String localPath,
  }) {
    if (!isUuid(ownerId)) {
      throw const ReceiptRemoteException('Invalid receipt owner id');
    }
    if (!isUuid(expenseSyncId)) {
      throw const ReceiptRemoteException('Invalid expense sync id');
    }
    if (fileVersion <= 0) {
      throw const ReceiptRemoteException('Invalid receipt file version');
    }
    final extension = extensionForPath(localPath);
    return '$ownerId/expenses/$expenseSyncId/$fileVersion$extension';
  }

  /// Validates structure and that the first segment belongs to [ownerId].
  static ReceiptPathParts validateForOwner(
    String objectPath, {
    required String ownerId,
  }) {
    final parts = parse(objectPath);
    if (parts.ownerId != ownerId) {
      throw const ReceiptRemoteException('Receipt owner does not match');
    }
    return parts;
  }

  /// Structural validation without an owner comparison.
  static ReceiptPathParts parse(String objectPath) {
    if (objectPath.isEmpty ||
        objectPath.contains('\\') ||
        objectPath.contains('%') ||
        objectPath.startsWith('/') ||
        objectPath.endsWith('/') ||
        objectPath.contains('//')) {
      throw const ReceiptRemoteException('Invalid receipt object path');
    }

    final segments = objectPath.split('/');
    if (segments.length != 4 ||
        segments[0].isEmpty ||
        segments[1] != 'expenses' ||
        segments[2].isEmpty ||
        segments[3].isEmpty) {
      throw const ReceiptRemoteException('Invalid receipt object path');
    }
    if (!isUuid(segments[0]) || !isUuid(segments[2])) {
      throw const ReceiptRemoteException('Invalid receipt object path');
    }

    final match = _fileName.firstMatch(segments[3]);
    if (match == null) {
      throw const ReceiptRemoteException('Invalid receipt object path');
    }
    final version = int.tryParse(match.group(1)!);
    final extension = '.${match.group(2)!}';
    normalizeExtension(extension);
    if (version == null || version <= 0) {
      throw const ReceiptRemoteException('Invalid receipt file version');
    }

    return ReceiptPathParts(
      ownerId: segments[0],
      expenseSyncId: segments[2],
      fileName: segments[3],
      fileVersion: version,
      extension: extension,
    );
  }
}

class ReceiptPathParts {
  final String ownerId;
  final String expenseSyncId;
  final String fileName;
  final int fileVersion;
  final String extension;

  const ReceiptPathParts({
    required this.ownerId,
    required this.expenseSyncId,
    required this.fileName,
    required this.fileVersion,
    required this.extension,
  });
}
