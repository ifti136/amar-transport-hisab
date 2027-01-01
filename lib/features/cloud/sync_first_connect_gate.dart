import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sync_coordinator.dart';
import 'sync_providers.dart';

/// Shows the one destructive confirmation required when both this device and
/// the cloud already contain books. The gate is mounted above the router so the
/// warning can appear from any screen, but only after the app is unlocked.
class SyncFirstConnectGate extends ConsumerStatefulWidget {
  final Widget child;

  const SyncFirstConnectGate({super.key, required this.child});

  @override
  ConsumerState<SyncFirstConnectGate> createState() =>
      _SyncFirstConnectGateState();
}

class _SyncFirstConnectGateState extends ConsumerState<SyncFirstConnectGate> {
  bool _showing = false;

  @override
  Widget build(BuildContext context) {
    ref.watch(syncCoordinatorProvider);
    ref.listen<SyncCoordinatorState>(syncCoordinatorProvider, (previous, next) {
      if (next.needsCloudReplace && !_showing) {
        unawaited(_prompt());
      }
      if (next.phase == SyncCoordinatorPhase.error &&
          previous?.phase != SyncCoordinatorPhase.error) {
        _showError();
      }
    });
    return widget.child;
  }

  Future<void> _prompt() async {
    if (_showing || !mounted) return;
    _showing = true;
    final afterRestore = ref.read(syncCoordinatorProvider).afterRestore;
    var keepLocal = false;
    var confirmed = false;
    if (afterRestore) {
      final choice = await _showAfterRestoreDialog(context);
      keepLocal = choice == _RestoreChoice.upload;
      confirmed = choice == _RestoreChoice.replace;
    } else {
      confirmed = await showSyncReplaceDialog(context);
    }
    _showing = false;
    if (!mounted) return;

    final coordinator = ref.read(syncCoordinatorProvider.notifier);
    if (keepLocal) {
      await coordinator.confirmKeepLocal();
    } else if (confirmed) {
      await coordinator.confirmCloudReplace();
    } else {
      coordinator.stop();
    }
  }

  void _showError() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(l10n.syncFailed)),
    );
  }
}

enum _RestoreChoice { upload, replace }

Future<_RestoreChoice?> _showAfterRestoreDialog(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return showDialog<_RestoreChoice>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded),
        title: Text(l10n.syncWarningTitle),
        content: Text(l10n.syncRestoredBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.syncNotNow),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_RestoreChoice.replace),
            child: Text(l10n.syncReplaceWithCloud),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_RestoreChoice.upload),
            child: Text(l10n.syncUploadRestored),
          ),
        ],
      );
    },
  );
}

Future<bool> showSyncReplaceDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded),
        title: Text(l10n.syncWarningTitle),
        content: Text(l10n.syncWarningBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.syncNotNow),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.syncReplaceWithCloud),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
