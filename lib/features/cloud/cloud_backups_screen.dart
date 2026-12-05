import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase/supabase.dart';

import '../../core/db/database.dart';
import '../../core/formatters.dart';
import '../../core/widgets/app_toast.dart';
import '../backup/restore_service.dart';
import '../customers/customer_provider.dart';
import '../dashboard/dashboard_provider.dart';
import '../drivers/driver_provider.dart';
import '../settings/opening_balances_provider.dart';
import '../vehicles/vehicle_provider.dart';
import 'cloud_controller.dart';
import 'remote_backup_service.dart';
import 'sync_providers.dart';

class CloudBackupsScreen extends ConsumerStatefulWidget {
  const CloudBackupsScreen({super.key});

  @override
  ConsumerState<CloudBackupsScreen> createState() => _CloudBackupsScreenState();
}

class _CloudBackupsScreenState extends ConsumerState<CloudBackupsScreen> {
  List<RemoteBackup>? _backups;
  bool _loading = true;
  bool _busy = false;
  bool _bucketMissing = false;

  RemoteBackupService? get _service {
    final client = ref.read(cloudControllerProvider.notifier).client;
    if (client == null) return null;
    return RemoteBackupService(client, ref.read(databaseProvider));
  }

  String? get _userId => ref.read(cloudControllerProvider).userId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cloud = ref.watch(cloudControllerProvider);
    ref.listen(cloudControllerProvider, (previous, next) {
      if (next.isSignedIn && previous?.isSignedIn != true) _load();
    });

    return Scaffold(
      appBar: AppBar(title: Text(l10n.cloudBackupsTitle)),
      body: SafeArea(
        child: !cloud.isSignedIn
            ? _signInRequired(context, l10n)
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(l10n.cloudBackupsUploadHint,
                                style: Theme.of(context).textTheme.bodyMedium),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _busy ? null : _upload,
                              icon: _busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : const Icon(Icons.cloud_upload_outlined),
                              label: Text(_busy
                                  ? l10n.cloudBackupsUploading
                                  : l10n.cloudBackupsUpload),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(l10n.cloudBackupsTitle,
                              style: Theme.of(context).textTheme.titleMedium),
                        ),
                        IconButton(
                          tooltip: l10n.cloudBackupsRefresh,
                          onPressed: _busy ? null : _load,
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    if (_bucketMissing)
                      _messageCard(context, l10n.cloudBackupsBucketMissing)
                    else if (_loading)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_backups == null)
                      _messageCard(context, l10n.cloudBackupsLoadFailed)
                    else if (_backups!.isEmpty)
                      _messageCard(context, l10n.cloudBackupsEmpty)
                    else
                      ..._backups!.map((backup) => _backupTile(
                            context,
                            l10n,
                            backup,
                          )),
                    const SizedBox(height: 12),
                    Text(
                      l10n.cloudBackupsRestoreHint,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _signInRequired(BuildContext context, AppLocalizations l10n) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 48),
            const SizedBox(height: 12),
            Text(l10n.cloudBackupsSignInRequired, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.push('/settings/cloud'),
              child: Text(l10n.cloudBackupsOpenSetup),
            ),
          ],
        ),
      ),
    );
  }

  Widget _messageCard(BuildContext context, String message) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
      ),
    );
  }

  Widget _backupTile(
      BuildContext context, AppLocalizations l10n, RemoteBackup backup) {
    final date = backup.updatedAt;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: const Icon(Icons.backup_outlined),
        title: Text(
            date == null ? backup.name : formatDate(date, context: context)),
        subtitle: Text(backup.name),
        trailing: PopupMenuButton<String>(
          enabled: !_busy,
          onSelected: (value) {
            if (value == 'restore') _restore(backup);
            if (value == 'delete') _delete(backup);
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'restore',
              child: Text(l10n.cloudBackupsRestore),
            ),
            PopupMenuItem(
              value: 'delete',
              child: Text(l10n.cloudBackupsDelete),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _load() async {
    final service = _service;
    final userId = _userId;
    if (service == null || userId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    setState(() {
      _loading = true;
      _bucketMissing = false;
    });
    try {
      final backups = await service.list(userId);
      if (!mounted) return;
      setState(() {
        _backups = backups;
        _loading = false;
      });
    } on StorageException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _bucketMissing = error.statusCode == '404' ||
            error.message.toLowerCase().contains('bucket');
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    final l10n = AppLocalizations.of(context)!;
    final service = _service;
    final userId = _userId;
    if (service == null || userId == null) return;

    setState(() => _busy = true);
    try {
      await service.upload(userId);
      if (!mounted) return;
      AppToast.showSuccess(context, l10n.cloudBackupsUploadSuccess);
      await _load();
    } on StorageException catch (error) {
      if (!mounted) return;
      final missing = error.statusCode == '404' ||
          error.message.toLowerCase().contains('bucket');
      AppToast.showError(
        context,
        missing
            ? l10n.cloudBackupsBucketMissing
            : l10n.cloudBackupsUploadFailed,
      );
    } catch (_) {
      if (mounted) {
        AppToast.showError(context, l10n.cloudBackupsUploadFailed);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(RemoteBackup backup) async {
    final l10n = AppLocalizations.of(context)!;
    final service = _service;
    final userId = _userId;
    if (service == null || userId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.cloudBackupsDeleteTitle),
        content: Text(l10n.cloudBackupsDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.cloudBackupsDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await service.delete(userId, backup.name);
      if (!mounted) return;
      AppToast.showSuccess(context, l10n.cloudBackupsDeleted);
      await _load();
    } catch (_) {
      if (mounted) AppToast.showError(context, l10n.cloudBackupsDeleteFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(RemoteBackup backup) async {
    final l10n = AppLocalizations.of(context)!;
    final service = _service;
    final userId = _userId;
    final db = ref.read(databaseProvider);
    if (service == null || userId == null) return;

    setState(() => _busy = true);
    try {
      final File file;
      try {
        file = await service.download(userId, backup.name);
      } catch (_) {
        if (mounted) {
          AppToast.showError(context, l10n.cloudBackupsDownloadFailed);
        }
        return;
      }
      if (!mounted) return;

      final preview = await RestoreService.restoreFromFile(db, file);
      if (!preview.success) {
        AppToast.showError(context, l10n.cloudBackupsRestoreInvalid);
        return;
      }

      final count = preview.recordCounts!.values.fold(0, (a, b) => a + b);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.restoreTitle),
          content: Text(l10n.restorePreview(
            count,
            preview.backupTimestamp ?? 'Unknown', // i18n-ignore
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              child: Text(l10n.restoreButton),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      try {
        await RestoreService.performRestore(db, file);
        await ref.read(syncCoordinatorProvider.notifier).resetAfterRestore();
      } catch (_) {
        if (mounted) {
          AppToast.showError(context, l10n.cloudBackupsRestoreFailed);
        }
        return;
      }
      if (!mounted) return;
      ref.invalidate(dashboardProvider);
      ref.invalidate(allOpeningBalancesProvider);
      ref.invalidate(activeVehiclesProvider);
      ref.invalidate(activeDriversProvider);
      ref.invalidate(activeCustomersProvider);
      AppToast.showSuccess(context, l10n.cloudBackupsRestoreSuccess);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
