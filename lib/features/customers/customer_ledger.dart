import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/date_utils.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/core/refresh/app_refresh.dart';
import 'package:transport_hisab/core/theme/colors.dart';
import 'package:transport_hisab/core/widgets/add_action.dart';
import 'package:transport_hisab/core/widgets/empty_state_view.dart';
import 'package:transport_hisab/core/widgets/refreshable_state_view.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart';
import 'package:transport_hisab/features/customers/customer_provider.dart';
import 'package:transport_hisab/features/trips/receive_payment.dart';

class CustomerLedgerScreen extends ConsumerStatefulWidget {
  final Customer customer;

  const CustomerLedgerScreen({super.key, required this.customer});

  @override
  ConsumerState<CustomerLedgerScreen> createState() =>
      _CustomerLedgerScreenState();
}

class _CustomerLedgerScreenState extends ConsumerState<CustomerLedgerScreen> {
  late DateTime _from;
  late DateTime _to;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _from = DateTime(now.year, now.month, 1);
    _to = endOfDay(DateTime(now.year, now.month + 1, 0));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final ledgerAsync = ref.watch(customerLedgerProvider(
      CustomerLedgerFilter(
        customerId: widget.customer.id,
        from: _from,
        to: _to,
      ),
    ));

    final ledger = ledgerAsync.asData?.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.customer.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: () => _showDateRangePicker(context),
            tooltip: l10n.filter,
          ),
        ],
      ),
      body: ledgerAsync.when(
        data: (result) {
          final entries = result?.entries ?? const <CustomerLedgerEntry>[];
          if (entries.isEmpty) {
            return RefreshableStateView(
              onRefresh: () => refreshApp(ref),
              child: _emptyState(context, l10n),
            );
          }
          return Column(
            children: [
              _SummaryCard(customer: widget.customer, ledger: result!),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => refreshApp(ref),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return _LedgerEntryTile(entry: entry);
                    },
                  ),
                ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => RefreshableStateView(
          onRefresh: () => refreshApp(ref),
          child: Center(child: Text(l10n.errorLoadingLedger)),
        ),
      ),
      floatingActionButton: (ledger != null && ledger.entries.isNotEmpty)
          ? AddIconFab(
              onPressed: () => _showReceivePayment(context),
              tooltip: l10n.receivePaymentAction,
            )
          : null,
    );
  }

  Widget _emptyState(BuildContext context, AppLocalizations l10n) {
    return EmptyStateView(
      icon: Icons.receipt_long_outlined,
      title: l10n.noTransactionsYet,
      message: l10n.addTripOrPaymentToSeeLedger,
      action: AddActionButton(
        onPressed: () => _showReceivePayment(context),
        label: l10n.receivePaymentAction,
        icon: Icons.payments_outlined,
      ),
    );
  }

  Future<void> _showDateRangePicker(BuildContext context) async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: DateTimeRange(
        start: startOfDay(_from),
        end: startOfDay(_to),
      ),
    );
    if (picked != null) {
      final bounds = inclusiveDateBounds(picked.start, picked.end);
      setState(() {
        _from = bounds.from;
        _to = bounds.to;
      });
    }
  }

  void _showReceivePayment(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => ReceivePaymentSheet(customer: widget.customer),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final Customer customer;
  final CustomerLedgerResult ledger;

  const _SummaryCard({required this.customer, required this.ledger});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final semantic = theme.extension<AppSemanticColors>()!;

    final totalFares = ledger.entries
        .where((e) => e.type == 'trip_fare')
        .fold<int>(0, (sum, e) => sum + e.amountPaisa);
    final totalPayments = ledger.entries
        .where((e) => e.type == 'payment')
        .fold<int>(0, (sum, e) => sum + e.amountPaisa.abs());

    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.reportCustomerLedger, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SummaryItem(
                    label: l10n.customerOpeningLabel,
                    value: formatMoney(Money.paisa(ledger.openingPaisa),
                        context: context),
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Expanded(
                  child: _SummaryItem(
                    label: l10n.totalFares,
                    value:
                        formatMoney(Money.paisa(totalFares), context: context),
                    color: semantic.success,
                  ),
                ),
                Expanded(
                  child: _SummaryItem(
                    label: l10n.totalPayments,
                    value: formatMoney(Money.paisa(totalPayments),
                        context: context),
                    color: semantic.danger,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Divider(color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(l10n.closingBalanceLabel,
                    style: theme.textTheme.titleMedium),
                Text(
                  formatMoney(Money.paisa(ledger.closingPaisa),
                      context: context),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: ledger.closingPaisa >= 0
                        ? semantic.success
                        : semantic.danger,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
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

  const _SummaryItem(
      {required this.label, required this.value, required this.color});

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

class _LedgerEntryTile extends StatelessWidget {
  final CustomerLedgerEntry entry;

  const _LedgerEntryTile({required this.entry});

  String _label(AppLocalizations l10n) {
    switch (entry.type) {
      case 'opening_balance':
        return l10n.ledgerOpeningBalanceLabel;
      case 'trip_fare':
        return l10n.tripFareLabel;
      case 'trip_advance':
        return l10n.advanceLabel;
      case 'payment':
        return l10n.paymentLabel;
      case 'trip_refund':
        return l10n.refundedLabel;
      default:
        return entry.type;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final semantic = theme.extension<AppSemanticColors>()!;
    final isPositive = entry.amountPaisa > 0;
    final color = isPositive
        ? semantic.success
        : (entry.type == 'trip_advance' ? semantic.warning : semantic.danger);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.1),
          child: Icon(
            isPositive ? Icons.arrow_upward : Icons.arrow_downward,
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
                  '${isPositive ? '+' : ''}${formatMoney(Money.paisa(entry.amountPaisa), context: context)}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w500,
                  ),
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
