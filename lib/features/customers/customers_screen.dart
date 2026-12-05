import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/theme/colors.dart';
import 'package:transport_hisab/core/widgets/add_action.dart';
import 'package:transport_hisab/core/refresh/app_refresh.dart';
import 'package:transport_hisab/core/widgets/empty_state_view.dart';
import 'package:transport_hisab/core/widgets/refreshable_state_view.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/features/customers/customer_provider.dart';
import 'package:transport_hisab/features/customers/customer_form.dart';
import 'package:transport_hisab/features/customers/customer_ledger.dart';

class CustomersScreen extends ConsumerWidget {
  const CustomersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final customersAsync = ref.watch(activeCustomersProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.customerLabel)),
      body: customersAsync.when(
        data: (customers) {
          if (customers.isEmpty) {
            return RefreshableStateView(
              onRefresh: () => refreshApp(ref),
              child: _emptyState(context, l10n),
            );
          }
          return RefreshIndicator(
            onRefresh: () => refreshApp(ref),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: customers.length,
              itemBuilder: (context, index) {
                final customer = customers[index];
                return _CustomerCard(customer: customer);
              },
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => RefreshableStateView(
          onRefresh: () => refreshApp(ref),
          child: _errorState(context, ref, l10n, error.toString()),
        ),
      ),
      floatingActionButton: (customersAsync.asData?.value.isNotEmpty ?? false)
          ? AddIconFab(
              onPressed: () => _showCustomerForm(context),
              tooltip: l10n.addCustomerTitle,
            )
          : null,
    );
  }

  Widget _emptyState(BuildContext context, AppLocalizations l10n) {
    return EmptyStateView(
      icon: Icons.person_outline,
      title: l10n.emptyCustomersTitle,
      message: l10n.emptyCustomersMessage,
      action: AddActionButton(
        onPressed: () => _showCustomerForm(context),
        label: l10n.addCustomerTitle,
      ),
    );
  }

  Widget _errorState(BuildContext context, WidgetRef ref, AppLocalizations l10n,
      String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline,
                size: 64, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 16),
            Text(l10n.errorTitle,
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(error,
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => ref.invalidate(activeCustomersProvider),
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
  }

  void _showCustomerForm(BuildContext context, {Customer? customer}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => CustomerForm(customer: customer),
    );
  }
}

class _CustomerCard extends ConsumerWidget {
  final Customer customer;

  const _CustomerCard({required this.customer});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => CustomerLedgerScreen(customer: customer)),
        ),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Icon(Icons.person, color: theme.colorScheme.primary),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer.name,
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    if (customer.phone != null && customer.phone!.isNotEmpty)
                      Text(
                        '${l10n.phoneLabel}: ${customer.phone!}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 4),
                    _OutstandingBadge(customerId: customer.id),
                  ],
                ),
              ),
              Icon(Icons.chevron_right,
                  color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _OutstandingBadge extends ConsumerWidget {
  final int customerId;

  const _OutstandingBadge({required this.customerId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final semantic = theme.extension<AppSemanticColors>()!;

    final accountAsync = ref.watch(customerAccountProvider(customerId));
    return accountAsync.maybeWhen(
      data: (account) {
        if (account == null) return const SizedBox.shrink();
        if (account.outstandingPaisa > 0) {
          return _badge(
            context,
            label: l10n.loss,
            amountPaisa: account.outstandingPaisa,
            color: semantic.danger,
            theme: theme,
          );
        }
        if (account.creditPaisa > 0) {
          return _badge(
            context,
            label: l10n.customerCreditLabel,
            amountPaisa: account.creditPaisa,
            color: semantic.success,
            theme: theme,
          );
        }
        return const SizedBox.shrink();
      },
      orElse: () => const SizedBox.shrink(),
    );
  }

  Widget _badge(
    BuildContext context, {
    required String label,
    required int amountPaisa,
    required Color color,
    required ThemeData theme,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color),
      ),
      child: Text(
        '$label: ${formatMoney(Money.paisa(amountPaisa), context: context)}',
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
