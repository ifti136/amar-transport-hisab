import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/core/refresh/app_refresh.dart';
import 'package:transport_hisab/core/widgets/app_toast.dart';
import 'package:transport_hisab/features/dashboard/dashboard_provider.dart';
import 'package:transport_hisab/features/money/money_provider.dart';
import 'package:transport_hisab/features/money/fuel_form.dart';

class FuelDetail extends ConsumerWidget {
  final FuelRecord record;

  /// Authoritative linked-expense amount when available.
  final int? amountPaisa;

  const FuelDetail({super.key, required this.record, this.amountPaisa});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final current =
        ref.watch(fuelRecordByExpenseIdProvider(record.expenseId)).value ??
            record;
    final linkedExpense =
        ref.watch(expenseByIdProvider(record.expenseId)).value;
    final totalPaisa = linkedExpense?.amountPaisa ??
        amountPaisa ??
        (current.ratePerLitrePaisa * current.litresCenti / 100).round();
    final ratePaisa = current.litresCenti > 0
        ? (totalPaisa * 100 / current.litresCenti).round()
        : current.ratePerLitrePaisa;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.fuelDetailTitle(current.id)),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () => _showEditForm(context, current, totalPaisa),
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
            // Fuel Info Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Icon(Icons.local_gas_station,
                              color: theme.colorScheme.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l10n.fuelDetailTitle(current.id),
                                  style: theme.textTheme.headlineSmall),
                              Text(
                                formatDate(current.fuelDate, context: context),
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
                        label: l10n.vehicleLabel,
                        value: 'Vehicle #${current.vehicleId}'),
                    _DetailRow(
                        label: l10n.litresLabel,
                        value: formatLitresCenti(current.litresCenti,
                            context: context)),
                    _DetailRow(
                        label: l10n.rateLabel,
                        value: formatMoney(Money.paisa(ratePaisa),
                                context: context) +
                            '/L'),
                    _DetailRow(
                        label: l10n.totalLabel,
                        value: formatMoney(Money.paisa(totalPaisa),
                            context: context)),
                    _DetailRow(
                        label: l10n.odometerLabel,
                        value: current.odometer == null
                            ? '-'
                            : '${current.odometer} km'), // i18n-ignore
                    _DetailRow(
                        label: l10n.dateLabel,
                        value: formatDate(current.fuelDate, context: context)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Linked Expense
            _LinkedExpense(expenseId: current.expenseId),
          ],
        ),
      ),
    );
  }

  void _showEditForm(
      BuildContext context, FuelRecord latest, int latestTotalPaisa) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => FuelForm(
        fuel: latest,
        amountPaisa: latestTotalPaisa,
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.delete),
        content: Text(l10n.confirmDeleteFuel),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () async {
              try {
                final dao = ref.read(fuelDaoProvider);
                final expenseDao = ref.read(expenseDaoProvider);
                final db = ref.read(databaseProvider);
                await db.transaction(() async {
                  await dao.softDeleteWithAudit(record.id,
                      userNote: 'Fuel record deleted');
                  await expenseDao.softDeleteWithAudit(record.expenseId,
                      userNote: 'Linked fuel expense deleted');
                });
                if (context.mounted) {
                  Navigator.pop(context);
                  Navigator.pop(context);
                  ref.invalidate(
                      fuelRecordsWithAmountsProvider(const FuelFilter()));
                  ref.invalidate(expensesProvider(const ExpenseFilter()));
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

class _LinkedExpense extends ConsumerWidget {
  final int expenseId;

  const _LinkedExpense({required this.expenseId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return FutureBuilder<Expense?>(
      future: ref.watch(expenseByIdProvider(expenseId).future),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data == null)
          return const SizedBox.shrink();
        final expense = snapshot.data!;

        return Card(
          margin: const EdgeInsets.only(top: 16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.addExpenseTitle, style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                _DetailRow(
                    label: l10n.categoryLabel,
                    value: _getCategoryLabel(l10n, expense.category)),
                _DetailRow(
                    label: l10n.amountLabel,
                    value: formatMoney(Money.paisa(expense.amountPaisa),
                        context: context)),
                _DetailRow(
                    label: l10n.dateLabel,
                    value: formatDate(expense.expenseDate, context: context)),
                if (expense.note != null && expense.note!.isNotEmpty)
                  _DetailRow(label: l10n.noteLabel, value: expense.note!),
              ],
            ),
          ),
        );
      },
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
