import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:sqlite3/open.dart';

/// Test bootstrap.
///
/// Flutter test runs every file through this hook. On Linux some environments
/// only ship the runtime SQLite library (`libsqlite3.so.0`) without the
/// unversioned development symlink (`libsqlite3.so`) that `sqlite3` looks for
/// by default. Point the loader at the runtime library when it is present.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  if (Platform.isLinux) {
    const candidates = [
      '/lib64/libsqlite3.so.0',
      '/usr/lib/x86_64-linux-gnu/libsqlite3.so.0',
      '/usr/lib/libsqlite3.so.0',
      '/lib/x86_64-linux-gnu/libsqlite3.so.0',
    ];
    for (final path in candidates) {
      if (File(path).existsSync()) {
        open.overrideFor(
          OperatingSystem.linux,
          () => DynamicLibrary.open(path),
        );
        break;
      }
    }
  }

  await testMain();
}
