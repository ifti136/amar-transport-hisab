import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/sync/sync_status.dart';
import 'sync_providers.dart';

/// Small app-bar action showing the current sync state. Tapping it retries a
/// manual push; the automatic debounce/resume loop stays untouched.
class SyncStatusAction extends ConsumerWidget {
  const SyncStatusAction({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final sync = ref.watch(syncStateProvider);
    if (!sync.available) return const SizedBox.shrink();

    final status = sync.push.status;
    final label = switch (status) {
      SyncPushStatus.syncing => l10n.syncStatusSyncing,
      SyncPushStatus.synced => l10n.syncStatusSynced,
      SyncPushStatus.offline => l10n.syncStatusOffline,
      SyncPushStatus.error => l10n.syncStatusError,
      SyncPushStatus.idle => sync.push.pendingCount > 0
          ? l10n.syncPendingChanges(sync.push.pendingCount)
          : l10n.syncActionTooltip,
    };
    final icon = status == SyncPushStatus.syncing
        ? null
        : Icon(
            switch (status) {
              SyncPushStatus.synced => Icons.cloud_done_outlined,
              SyncPushStatus.offline => Icons.cloud_off_outlined,
              SyncPushStatus.error => Icons.sync_problem_outlined,
              SyncPushStatus.idle => Icons.cloud_upload_outlined,
              SyncPushStatus.syncing => Icons.cloud_sync_outlined,
            },
          );

    return Semantics(
      button: true,
      label: label,
      child: IconButton(
        tooltip: label,
        onPressed: sync.isSyncing
            ? null
            : () => ref.read(syncCoordinatorProvider.notifier).syncNow(),
        icon: status == SyncPushStatus.syncing
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : icon!,
      ),
    );
  }
}
