import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/core/refresh/app_refresh.dart';
import 'package:transport_hisab/core/theme/colors.dart';
import 'package:transport_hisab/core/widgets/app_toast.dart';
import 'package:transport_hisab/features/dashboard/dashboard_provider.dart';
import 'package:transport_hisab/features/money/money_provider.dart';
import 'package:transport_hisab/features/money/expense_form.dart';
import 'package:transport_hisab/features/money/receipt_photo.dart';

class ExpenseDetail extends ConsumerWidget {
  final Expense expense;

  const ExpenseDetail({super.key, required this.expense});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final current = ref.watch(expenseByIdProvider(expense.id)).value ?? expense;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.expenseDetailTitle(current.id)),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () => _showEditForm(context, ref),
            tooltip: l10n.edit,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmDelete(context, ref),
            tooltip: l10n.delete,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => refreshApp(ref),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Expense Info Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _CategoryChip(category: current.category),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                formatMoney(Money.paisa(current.amountPaisa),
                                    context: context),
                                style: theme.textTheme.headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              Text(
                                formatDate(current.expenseDate,
                                    context: context),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _DetailRow(
                        label: l10n.categoryLabel,
                        value: _getCategoryLabel(l10n, current.category)),
                    _DetailRow(
                        label: l10n.vehicleLabel,
                        value: 'Vehicle #${current.vehicleId}'),
                    if (current.tripId != null)
                      _DetailRow(
                          label: l10n.tripLabel,
                          value: 'Trip #${current.tripId}'),
                    _DetailRow(
                        label: l10n.dateLabel,
                        value:
                            formatDate(current.expenseDate, context: context)),
                    if (current.note != null && current.note!.isNotEmpty)
                      _DetailRow(label: l10n.noteLabel, value: current.note!),
                    if (current.photoPath != null ||
                        current.photoObjectPath != null) ...[
                      const SizedBox(height: 16),
                      Text(l10n.receiptPhotoLabel,
                          style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      ReceiptPhoto(expense: current),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Linked Fuel Record (if diesel)
            if (current.category == 'diesel')
              _LinkedFuelRecord(
                expenseId: current.id,
                amountPaisa: current.amountPaisa,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditForm(BuildContext context, WidgetRef ref) async {
    // A diesel expense must open with its linked fuel row already loaded.
    // Otherwise litres/rate are empty and saving would create a second fuel
    // record (A7).
    final fuel = expense.category == 'diesel'
        ? await ref.read(fuelDaoProvider).getFuelRecordByExpenseId(expense.id)
        : null;
    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => ExpenseForm(expense: expense, fuel: fuel),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.delete),
        content: Text(l10n.confirmDeleteExpense),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () async {
              try {
                final dao = ref.read(expenseDaoProvider);
                final fuelDao = ref.read(fuelDaoProvider);
                await ref.read(databaseProvider).transaction(() async {
                  if (expense.category == 'diesel') {
                    final fuelRecord =
                        await fuelDao.getFuelRecordByExpenseId(expense.id);
                    if (fuelRecord != null) {
                      await fuelDao.softDeleteWithAudit(fuelRecord.id,
                          userNote: 'Linked fuel record deleted');
                    }
                  }
                  await dao.softDeleteWithAudit(expense.id,
                      userNote: 'Expense deleted');
                });
                if (context.mounted) {
                  Navigator.pop(context);
                  Navigator.pop(context);
                  ref.invalidate(expensesProvider(const ExpenseFilter()));
                  ref.invalidate(
                      fuelRecordsWithAmountsProvider(const FuelFilter()));
                  ref.invalidate(dashboardProvider);
                  AppToast.showSuccess(context, l10n.deleteSuccess);
                }
              } catch (e) {
                if (context.mounted) {
                  AppToast.showError(
                      context, l10n.operationFailed(e.toString()));
                }
              }
            },
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
  }

  String _getCategoryLabel(AppLocalizations l10n, String category) {
    switch (category) {
      case 'diesel':
        return l10n.category_diesel;
      case 'toll':
        return l10n.category_toll;
      case 'repair':
        return l10n.category_repair;
      case 'maintenance':
        return l10n.category_maintenance;
      case 'insurance':
        return l10n.category_insurance;
      case 'fitness':
        return l10n.category_fitness;
      case 'tax_token':
        return l10n.category_tax_token;
      default:
        return l10n.category_other;
    }
  }
}

class _CategoryChip extends StatelessWidget {
  final String category;

  const _CategoryChip({required this.category});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Color color;
    IconData icon;
    String label;

    switch (category) {
      case 'diesel':
        color = theme.colorScheme.primary;
        icon = Icons.local_gas_station;
        label = 'Diesel';
        break;
      case 'toll':
        color = Colors.orange;
        icon = Icons.alt_route;
        label = 'Toll';
        break;
      case 'repair':
        color = Colors.red;
        icon = Icons.build;
        label = 'Repair';
        break;
      case 'maintenance':
        color = Colors.blue;
        icon = Icons.settings;
        label = 'Maintenance';
        break;
      case 'insurance':
        color = Colors.green;
        icon = Icons.security;
        label = 'Insurance';
        break;
      case 'fitness':
        color = Colors.purple;
        icon = Icons.directions_car;
        label = 'Fitness';
        break;
      case 'tax_token':
        color = Colors.teal;
        icon = Icons.receipt;
        label = 'Tax Token';
        break;
      default:
        color = theme.colorScheme.onSurfaceVariant;
        icon = Icons.category;
        label = 'Other';
    }

    return Chip(
      avatar: Icon(icon, size: 18, color: color),
      label: Text(label,
          style: TextStyle(color: color, fontWeight: FontWeight.w500)),
      backgroundColor: color.withValues(alpha: 0.1),
      side: BorderSide(color: color),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(label,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _LinkedFuelRecord extends ConsumerWidget {
  final int expenseId;
  final int amountPaisa;

  const _LinkedFuelRecord({
    required this.expenseId,
    required this.amountPaisa,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return FutureBuilder<FuelRecord?>(
      future: ref.watch(fuelRecordByExpenseIdProvider(expenseId).future),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data == null)
          return const SizedBox.shrink();
        final fuel = snapshot.data!;

        return Card(
          margin: const EdgeInsets.only(top: 16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.addFuelTitle, style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                _DetailRow(
                    label: l10n.litresLabel,
                    value:
                        formatLitresCenti(fuel.litresCenti, context: context)),
                _DetailRow(
                  label: l10n.rateLabel,
                  value: formatMoney(
                        Money.paisa(fuel.litresCenti > 0
                            ? (amountPaisa * 100 / fuel.litresCenti).round()
                            : 0),
                        context: context,
                      ) +
                      '/L',
                ),
                _DetailRow(
                  label: l10n.totalLabel,
                  value:
                      formatMoney(Money.paisa(amountPaisa), context: context),
                ),
                _DetailRow(
                    label: l10n.odometerLabel,
                    value: fuel.odometer == null
                        ? '-'
                        : '${fuel.odometer} km'), // i18n-ignore
                _DetailRow(
                    label: l10n.dateLabel,
                    value: formatDate(fuel.fuelDate, context: context)),
              ],
            ),
          ),
        );
      },
    );
  }
}
