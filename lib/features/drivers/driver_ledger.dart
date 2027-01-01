import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/core/refresh/app_refresh.dart';
import 'package:transport_hisab/core/widgets/refreshable_state_view.dart';
import 'package:transport_hisab/core/theme/colors.dart';
import 'package:transport_hisab/core/widgets/app_toast.dart';
import 'package:transport_hisab/core/widgets/confirm_delete.dart';
import 'package:transport_hisab/domain/accounting/entry_deletion.dart';
import 'package:transport_hisab/features/dashboard/dashboard_provider.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart' as ledger;
import 'package:transport_hisab/features/drivers/driver_account_provider.dart';
import 'package:transport_hisab/features/drivers/pay_salary.dart';
import 'package:transport_hisab/features/drivers/give_advance.dart';
import 'package:transport_hisab/features/drivers/driver_loan.dart';

class DriverLedgerScreen extends ConsumerWidget {
  final Driver driver;

  const DriverLedgerScreen({super.key, required this.driver});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    final firstDayOfMonth = DateTime(now.year, now.month, 1);
    final lastDayOfMonth = DateTime(now.year, now.month + 1, 0, 23, 59, 59);

    final ledgerAsync = ref.watch(driverLedgerProvider(
      DriverLedgerFilter(
        driverId: driver.id,
        from: firstDayOfMonth,
        to: lastDayOfMonth,
      ),
    ));
    final accountAsync = ref.watch(driverAccountProvider(driver.id));

    return Scaffold(
      appBar: AppBar(
        title: Text(driver.name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'pay_salary':
                  _showPaySalary(context, ref);
                  break;
                case 'give_advance':
                  _showGiveAdvance(context, ref);
                  break;
                case 'driver_loan':
                  _showDriverLoan(context, ref);
                  break;
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                  value: 'pay_salary', child: Text(l10n.paySalaryTitle)),
              PopupMenuItem(
                  value: 'give_advance', child: Text(l10n.giveAdvanceTitle)),
              PopupMenuItem(
                  value: 'driver_loan', child: Text(l10n.driverLoanTitle)),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          _SummaryCards(driver: driver, accountAsync: accountAsync),
          Expanded(
            child: ledgerAsync.when(
              data: (result) {
                final entries = result.entries;
                if (entries.isEmpty) {
                  return RefreshableStateView(
                    onRefresh: () => refreshApp(ref),
                    child: _emptyState(context, l10n),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () => refreshApp(ref),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return _LedgerEntryTile(entry: entry);
                    },
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => RefreshableStateView(
                onRefresh: () => refreshApp(ref),
                child: Center(child: Text(l10n.errorLoadingLedger)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context, AppLocalizations l10n) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.assignment_outlined,
                size: 64, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text(
              l10n.noTransactionsYet,
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.driverLedgerEmptyMessage,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  void _showPaySalary(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => PaySalarySheet(driver: driver),
    );
  }

  void _showGiveAdvance(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => GiveAdvanceSheet(driver: driver),
    );
  }

  void _showDriverLoan(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => DriverLoanSheet(driver: driver),
    );
  }
}

class _SummaryCards extends StatelessWidget {
  final AsyncValue<ledger.DriverAccount> accountAsync;
  final Driver driver;

  const _SummaryCards({
    required this.accountAsync,
    required this.driver,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final semantic = theme.extension<AppSemanticColors>()!;

    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.reportDriverLedger, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            accountAsync.when(
              data: (account) => Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _SummaryItem(
                          label: l10n.driverSalaryPendingLabel,
                          value: formatMoney(
                              Money.paisa(account.salaryPendingPaisa),
                              context: context),
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      Expanded(
                        child: _SummaryItem(
                          label: l10n.driverAdvanceOutstandingLabel,
                          value: formatMoney(
                              Money.paisa(account.advanceOutstandingPaisa),
                              context: context),
                          color: semantic.warning,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _SummaryItem(
                          label: l10n.driverLoanOutstandingLabel,
                          value: formatMoney(
                              Money.paisa(account.loanOutstandingPaisa),
                              context: context),
                          color: semantic.danger,
                        ),
                      ),
                      Expanded(
                        child: _SummaryItem(
                          label: l10n.driverBalanceLabel,
                          value: formatMoney(Money.paisa(account.balancePaisa),
                              context: context),
                          color: account.balancePaisa >= 0
                              ? semantic.success
                              : semantic.danger,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => Text(l10n.errorTitle),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _SummaryItem({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: theme.textTheme.titleMedium
                ?.copyWith(color: color, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }
}

class _LedgerEntryTile extends ConsumerWidget {
  final ledger.DriverLedgerEntry entry;

  const _LedgerEntryTile({required this.entry});

  String _label(AppLocalizations l10n) {
    switch (entry.type) {
      case 'opening_balance':
        return l10n.ledgerOpeningBalanceLabel;
      case 'salary_earned':
        return l10n.salaryEarnedLabel;
      case 'salary_paid':
        return l10n.salaryPaidLabel;
      case 'advance_given':
        return l10n.advanceGivenLabel;
      case 'advance_deducted':
        return l10n.advanceDeductedLabel;
      case 'loan_given':
        return l10n.loanGivenLabel;
      case 'loan_repaid':
        return l10n.loanRepaidLabel;
      default:
        return entry.type;
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final message = entry.type == 'salary_paid' ||
            entry.type == 'advance_deducted'
        ? l10n.confirmDeleteSalaryPayment
        : l10n.confirmDeleteEntry;
    if (!await confirmDelete(context, message)) return;
    if (!context.mounted) return;
    try {
      final block = await ref
          .read(driverTransactionDaoProvider)
          .deleteEntry(entry.referenceId!);
      if (block == DeleteBlock.none) {
        ref.invalidate(driverTransactionsProvider);
        ref.invalidate(driverAccountProvider);
        ref.invalidate(driverLedgerProvider);
        ref.invalidate(driverBalanceProvider);
        ref.invalidate(outstandingAdvanceProvider);
        ref.invalidate(dashboardProvider);
      }
      if (!context.mounted) return;
      switch (block) {
        case DeleteBlock.none:
          AppToast.showSuccess(context, l10n.deleteSuccess);
          break;
        case DeleteBlock.advanceAlreadyDeducted:
          AppToast.showError(context, l10n.deleteBlockedAdvance);
          break;
        case DeleteBlock.loanAlreadyRepaid:
          AppToast.showError(context, l10n.deleteBlockedLoan);
          break;
        default:
          break;
      }
    } catch (e) {
      if (context.mounted) {
        AppToast.showError(context, l10n.operationFailed(e.toString()));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final semantic = theme.extension<AppSemanticColors>()!;
    final isMemo = entry.type == 'advance_deducted';
    final amount = isMemo ? entry.memoAmountPaisa : entry.amountPaisa;
    final isPositive = amount > 0;
    final color = isMemo
        ? semantic.warning
        : (isPositive ? semantic.success : semantic.danger);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: entry.referenceId == null || entry.type == 'salary_earned'
            ? null
            : () => _delete(context, ref),
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.1),
          child: Icon(
            isMemo
                ? Icons.swap_horiz
                : (isPositive ? Icons.arrow_upward : Icons.arrow_downward),
            color: color,
            size: 20,
          ),
        ),
        title: Text(_label(l10n), style: theme.textTheme.titleMedium),
        subtitle: Text(
          formatDate(entry.date, context: context),
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        trailing: SizedBox(
          width: 118,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  isMemo
                      ? formatMoney(Money.paisa(amount), context: context)
                      : '${isPositive ? '+' : ''}${formatMoney(Money.paisa(amount), context: context)}',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(color: color, fontWeight: FontWeight.w500),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  '${l10n.closingBalanceLabel}: ${formatMoney(Money.paisa(entry.balancePaisa), context: context)}',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
