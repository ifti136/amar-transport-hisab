import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/services/receipt_display_service.dart';
import '../cloud/receipt_providers.dart';

/// Displays an expense receipt from the device or from the private cloud.
///
/// The list avoids downloads; this widget is only used where the owner asked to
/// see the receipt. A missing local file falls back to the object path.
class ReceiptPhoto extends ConsumerStatefulWidget {
  final Expense expense;

  const ReceiptPhoto({super.key, required this.expense});

  @override
  ConsumerState<ReceiptPhoto> createState() => _ReceiptPhotoState();
}

class _ReceiptPhotoState extends ConsumerState<ReceiptPhoto> {
  late Future<File> _future;

  @override
  void initState() {
    super.initState();
    _future = _resolve();
  }

  @override
  void didUpdateWidget(covariant ReceiptPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expense.id != widget.expense.id ||
        oldWidget.expense.syncId != widget.expense.syncId ||
        oldWidget.expense.photoPath != widget.expense.photoPath ||
        oldWidget.expense.photoObjectPath != widget.expense.photoObjectPath) {
      _future = _resolve();
    }
  }

  Future<File> _resolve() =>
      ref.read(receiptDisplayServiceProvider).resolve(widget.expense);

  void _retry() {
    setState(() {
      _future = _resolve();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return FutureBuilder<File>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return SizedBox(
            height: 160,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(l10n.receiptLoading,
                      style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          );
        }

        if (snapshot.hasError || snapshot.data == null) {
          final error = snapshot.error;
          final message = error is ReceiptDisplayException &&
                  error.error == ReceiptDisplayError.notSignedIn
              ? l10n.receiptSignInToView
              : l10n.receiptUnavailable;
          return _ReceiptMessage(
            icon: Icons.receipt_long_outlined,
            message: message,
            actionLabel: l10n.receiptRetry,
            onAction: _retry,
          );
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.file(
            snapshot.data!,
            height: 200,
            width: double.infinity,
            fit: BoxFit.cover,
            semanticLabel: l10n.receiptPhotoLabel,
            errorBuilder: (context, error, stackTrace) => _ReceiptMessage(
              icon: Icons.broken_image_outlined,
              message: l10n.receiptUnavailable,
              actionLabel: l10n.receiptRetry,
              onAction: _retry,
            ),
          ),
        );
      },
    );
  }
}

class _ReceiptMessage extends StatelessWidget {
  final IconData icon;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  const _ReceiptMessage({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onAction,
            icon: const Icon(Icons.refresh),
            label: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}
