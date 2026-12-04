import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../db/database.dart';
import '../sync/receipt_remote.dart';
import 'photo_service.dart';
import 'receipt_sync_service.dart';

enum ReceiptDisplayError {
  unavailable,
  notSignedIn,
  invalidObjectPath,
  downloadFailed,
  cacheFailed,
}

class ReceiptDisplayException implements Exception {
  final ReceiptDisplayError error;
  final Object? cause;

  const ReceiptDisplayException(this.error, [this.cause]);

  @override
  String toString() => 'ReceiptDisplayException: ${error.name}';
}

/// Resolves an expense receipt for display, preferring the local copy.
///
/// Remote receipts are downloaded on demand into a separate cache directory so
/// `PhotoService.cleanupOrphanedPhotos` never mistakes a cache file for an
/// orphan, and so caching does not make the expense row dirty.
class ReceiptDisplayService {
  final ReceiptRemote? Function() remoteFactory;
  final Future<String> Function() receiptsDirectory;
  final Future<String> Function() cacheDirectory;

  ReceiptDisplayService({
    required this.remoteFactory,
    Future<String> Function()? receiptsDirectory,
    Future<String> Function()? cacheDirectory,
  })  : receiptsDirectory =
            receiptsDirectory ?? PhotoService.getReceiptsDir,
        cacheDirectory = cacheDirectory ?? _defaultCacheDirectory;

  Future<File> resolve(Expense expense) async {
    final localPath = expense.photoPath;
    if (localPath != null && localPath.isNotEmpty) {
      String? receiptsDir;
      try {
        receiptsDir = await receiptsDirectory();
      } catch (_) {
        receiptsDir = null;
      }
      if (receiptsDir != null &&
          ReceiptLocalFile.isManaged(localPath, receiptsDir)) {
        final local = File(localPath);
        if (await _isUsableFile(local)) return local;
      }
    }

    final objectPath = expense.photoObjectPath;
    if (objectPath == null || objectPath.isEmpty) {
      throw const ReceiptDisplayException(ReceiptDisplayError.unavailable);
    }

    final remote = remoteFactory();
    if (remote == null) {
      throw const ReceiptDisplayException(ReceiptDisplayError.notSignedIn);
    }

    final String ownerId;
    try {
      ownerId = remote.ownerId;
    } catch (error) {
      throw ReceiptDisplayException(
        ReceiptDisplayError.notSignedIn,
        error,
      );
    }

    final ReceiptPathParts parts;
    try {
      parts = ReceiptObjectPath.validateForOwner(
        objectPath,
        ownerId: ownerId,
      );
    } catch (error) {
      throw ReceiptDisplayException(
        ReceiptDisplayError.invalidObjectPath,
        error,
      );
    }
    if (parts.expenseSyncId != expense.syncId) {
      throw const ReceiptDisplayException(
        ReceiptDisplayError.invalidObjectPath,
      );
    }

    String cacheRoot;
    try {
      cacheRoot = await cacheDirectory();
    } catch (error) {
      throw ReceiptDisplayException(ReceiptDisplayError.cacheFailed, error);
    }

    final target = File(
      p.join(cacheRoot, parts.expenseSyncId, parts.fileName),
    );
    if (await _isUsableFile(target)) return target;

    Uint8List bytes;
    try {
      bytes = await remote.download(objectPath);
    } catch (error) {
      throw ReceiptDisplayException(
        ReceiptDisplayError.downloadFailed,
        error,
      );
    }
    if (bytes.isEmpty) {
      throw const ReceiptDisplayException(ReceiptDisplayError.downloadFailed);
    }

    try {
      await _writeAtomically(target, bytes);
    } catch (error) {
      throw ReceiptDisplayException(ReceiptDisplayError.cacheFailed, error);
    }
    return target;
  }

  Future<void> clearCache() async {
    try {
      final root = Directory(await cacheDirectory());
      if (await root.exists()) await root.delete(recursive: true);
    } catch (_) {
      // Sign-out must not fail because a cache file is locked or already gone.
    }
  }

  static Future<String> _defaultCacheDirectory() async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, 'receipts_cache');
  }
}

Future<bool> _isUsableFile(File file) async {
  try {
    final stat = await file.stat();
    return stat.type == FileSystemEntityType.file && stat.size > 0;
  } catch (_) {
    return false;
  }
}

Future<void> _writeAtomically(File target, Uint8List bytes) async {
  await target.parent.create(recursive: true);
  final temp = File(
    '${target.path}.tmp-${DateTime.now().microsecondsSinceEpoch}',
  );
  try {
    await temp.writeAsBytes(bytes, flush: true);
    if (await target.exists()) await target.delete();
    await temp.rename(target.path);
  } finally {
    try {
      if (await temp.exists()) await temp.delete();
    } catch (_) {
      // Best-effort temp cleanup.
    }
  }
}
