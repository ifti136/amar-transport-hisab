import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../db/database.dart';
import '../sync/receipt_remote.dart';
import 'photo_service.dart';

/// Validates that a stored local receipt path is inside the managed receipts
/// folder. A restored database can contain paths from another device or a
/// different app install, so paths are never trusted just because they exist.
class ReceiptLocalFile {
  static bool isManaged(String path, String receiptsDir) {
    try {
      if (!p.isAbsolute(path) || !p.isAbsolute(receiptsDir)) return false;
      final normalizedDir = p.normalize(receiptsDir);
      final normalizedPath = p.normalize(path);
      if (normalizedPath == normalizedDir) return false;
      return p.isWithin(normalizedDir, normalizedPath);
    } catch (_) {
      return false;
    }
  }
}

/// Uploads local receipt photos and records their object path.
///
/// This service is deliberately separate from the table push loop: a slow,
/// offline, or oversized photo must never block expense or ledger sync.
class ReceiptSyncService {
  static const int defaultMaxUploadsPerRun = 10;

  final AppDatabase db;
  final ReceiptRemote remote;
  final Future<String> Function() receiptsDirectory;
  final int maxUploadsPerRun;
  final int maxFileBytes;

  ReceiptSyncService({
    required this.db,
    required this.remote,
    Future<String> Function()? receiptsDirectory,
    this.maxUploadsPerRun = defaultMaxUploadsPerRun,
    this.maxFileBytes = ReceiptObjectPath.maxFileBytes,
  })  : receiptsDirectory =
            receiptsDirectory ?? PhotoService.getReceiptsDir,
        assert(maxUploadsPerRun > 0),
        assert(maxFileBytes > 0);

  /// Uploads pending local photos, at most [maxUploadsPerRun] per call.
  ///
  /// Returns the number of rows that were both uploaded and written back. A
  /// successful upload whose conditional write loses a race is not counted; the
  /// object is retained and the next run can safely retry with `upsert: true`.
  Future<int> uploadPending() async {
    final String ownerId;
    try {
      ownerId = remote.ownerId;
    } catch (_) {
      return 0;
    }
    if (!ReceiptObjectPath.isUuid(ownerId)) return 0;

    final String receiptsDir;
    try {
      receiptsDir = await receiptsDirectory();
    } catch (_) {
      return 0;
    }

    final List<Expense> pending;
    try {
      pending = await (db.select(db.expenses)
            ..where((t) =>
                t.deletedAt.isNull() &
                t.photoPath.isNotNull() &
                t.photoObjectPath.isNull())
            ..orderBy([(t) => OrderingTerm.asc(t.id)]))
          .get();
    } catch (_) {
      return 0;
    }

    var uploaded = 0;
    for (final expense in pending) {
      if (uploaded >= maxUploadsPerRun) break;

      final localPath = expense.photoPath;
      if (localPath == null || localPath.isEmpty) continue;
      if (!ReceiptLocalFile.isManaged(localPath, receiptsDir)) continue;

      final file = File(localPath);
      FileStat stat;
      try {
        stat = await file.stat();
      } catch (_) {
        continue;
      }
      if (stat.type != FileSystemEntityType.file) continue;
      if (stat.size <= 0 || stat.size >= maxFileBytes) continue;

      final int fileVersion = stat.modified.millisecondsSinceEpoch;
      if (fileVersion <= 0) continue;

      String objectPath;
      String contentType;
      try {
        objectPath = ReceiptObjectPath.build(
          ownerId: ownerId,
          expenseSyncId: expense.syncId,
          fileVersion: fileVersion,
          localPath: localPath,
        );
        contentType = ReceiptObjectPath.contentTypeForPath(localPath);
      } catch (_) {
        continue;
      }

      try {
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty || bytes.length >= maxFileBytes) continue;
        await remote.upload(objectPath, bytes, contentType: contentType);
      } catch (_) {
        continue;
      }

      final nextUpdatedAt = _nextUpdatedAt(expense.updatedAt);
      final changed = await db.customUpdate(
        'UPDATE expenses SET photo_object_path = ?, updated_at = ?, '
        'dirty = 1 WHERE id = ? AND updated_at = ? AND photo_path = ? '
        'AND photo_object_path IS NULL AND deleted_at IS NULL',
        variables: [
          Variable<String>(objectPath),
          Variable<DateTime>(nextUpdatedAt),
          Variable<int>(expense.id),
          Variable<DateTime>(expense.updatedAt),
          Variable<String>(localPath),
        ],
        updateKind: UpdateKind.update,
      );
      if (changed > 0) uploaded++;
    }

    return uploaded;
  }

  static DateTime _nextUpdatedAt(DateTime current) {
    final currentSeconds = current.toUtc().millisecondsSinceEpoch ~/ 1000;
    final nowSeconds =
        DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final nextSeconds =
        nowSeconds > currentSeconds ? nowSeconds : currentSeconds + 1;
    return DateTime.fromMillisecondsSinceEpoch(
      nextSeconds * 1000,
      isUtc: true,
    ).toLocal();
  }
}
