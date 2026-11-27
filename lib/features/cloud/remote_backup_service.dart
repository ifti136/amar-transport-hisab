import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:supabase/supabase.dart';

import '../../core/db/database.dart';
import '../backup/backup_service.dart';

class RemoteBackup {
  final String name;
  final DateTime? updatedAt;
  final int? size;

  const RemoteBackup({
    required this.name,
    this.updatedAt,
    this.size,
  });
}

/// Uploads/downloads the same validated JSON backup used by local restore.
///
/// Objects live at `backups/<auth.uid()>/backup-<timestamp>.json`; the Storage
/// policies in `supabase/schema.sql` make that folder private to the user.
class RemoteBackupService {
  static const bucket = 'backups';

  final SupabaseClient _client;
  final AppDatabase _db;

  RemoteBackupService(this._client, this._db);

  static String objectName(DateTime now) {
    final stamp =
        now.toUtc().toIso8601String().replaceAll(':', '-').replaceAll('.', '-');
    return 'backup-$stamp.json';
  }

  static bool isSafeObjectName(String name) {
    return name.startsWith('backup-') &&
        name.endsWith('.json') &&
        !name.contains('/') &&
        !name.contains('\\') &&
        !name.contains('..');
  }

  Future<String> upload(String userId) async {
    final file = await BackupService.createBackup(_db);
    final name = objectName(DateTime.now());
    final path = '$userId/$name';
    await _client.storage.from(bucket).upload(
          path,
          file,
          fileOptions: const FileOptions(
            contentType: 'application/json',
            cacheControl: '0',
          ),
        );
    return path;
  }

  Future<List<RemoteBackup>> list(String userId) async {
    final objects = await _client.storage.from(bucket).list(
          path: userId,
          searchOptions: const SearchOptions(
            limit: 100,
            sortBy: SortBy(column: 'name', order: 'desc'),
            search: 'backup-',
          ),
        );

    return objects
        .where((object) => isSafeObjectName(object.name))
        .map((object) {
      final size = object.metadata?['size'];
      return RemoteBackup(
        name: object.name,
        updatedAt: DateTime.tryParse(object.updatedAt ?? ''),
        size: size is int ? size : null,
      );
    }).toList();
  }

  Future<File> download(String userId, String name) async {
    if (!isSafeObjectName(name)) {
      throw const FormatException('Invalid backup name');
    }
    final Uint8List bytes =
        await _client.storage.from(bucket).download('$userId/$name');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<void> delete(String userId, String name) async {
    if (!isSafeObjectName(name)) {
      throw const FormatException('Invalid backup name');
    }
    await _client.storage.from(bucket).remove(['$userId/$name']);
  }
}
