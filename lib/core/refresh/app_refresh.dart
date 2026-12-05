import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/cloud/cloud_controller.dart';
import '../../features/cloud/sync_providers.dart';
import '../../features/customers/customer_provider.dart';
import '../../features/dashboard/dashboard_provider.dart';
import '../../features/drivers/driver_account_provider.dart' as driver_account;
import '../../features/money/money_provider.dart';
import '../../features/settings/opening_balances_provider.dart';
import '../../features/vehicles/vehicle_loan_provider.dart' as vehicle_loan;
import '../../features/vehicles/vehicle_provider.dart';

/// One-shot providers that are not backed by a live Drift stream.
///
/// Drift `StreamProvider`s already refresh themselves after a table update, so
/// invalidating them here would only rebuild active screens twice.
void invalidateFinancialProviders(WidgetRef ref) {
  ref.invalidate(dashboardProvider);
  ref.invalidate(expiringVehiclesProvider);
  ref.invalidate(vehicleExpiryProvider);
  ref.invalidate(lastOdometerProvider);
  ref.invalidate(vehicle_loan.loanOutstandingProvider);
  ref.invalidate(driver_account.driverAccountProvider);
  ref.invalidate(driver_account.driverLedgerProvider);
  ref.invalidate(driver_account.driverBalanceProvider);
  ref.invalidate(driver_account.outstandingAdvanceProvider);
  ref.invalidate(driver_account.driverLoanBalanceProvider);
  ref.invalidate(driver_account.loanScheduleProvider);
  ref.invalidate(driver_account.loanOutstandingProvider);
  ref.invalidate(tripWithOutstandingProvider);
  ref.invalidate(tripsWithOutstandingForCustomerProvider);
  ref.invalidate(customerAccountProvider);
  ref.invalidate(customerLedgerProvider);
  ref.invalidate(fuelConsumptionProvider);
  ref.invalidate(expenseByIdProvider);
  ref.invalidate(fuelRecordByExpenseIdProvider);
  ref.invalidate(openingCashProvider);
  ref.invalidate(customerOpeningBalancesProvider);
  ref.invalidate(driverOpeningBalancesProvider);
  ref.invalidate(allOpeningBalancesProvider);
}

/// Refreshes all derived views after a manual pull or a table change.
///
/// The wait is bounded so a slow disk cannot leave a refresh indicator
/// spinning forever; the underlying providers finish on their own.
Future<void> refreshApp(WidgetRef ref) async {
  final cloud = ref.read(cloudControllerProvider);
  if (cloud.isConfigured && cloud.isSignedIn) {
    try {
      // Manual sync never waits for receipt uploads; keep the indicator bounded
      // even when the network is slow or offline.
      await ref
          .read(syncCoordinatorProvider.notifier)
          .syncNow()
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      // Keep the local refresh path going; the status action shows the result.
    }
  }

  invalidateFinancialProviders(ref);
  try {
    await ref
        .read(dashboardProvider.future)
        .timeout(const Duration(seconds: 15));
  } catch (_) {
    // Screens show their own error/empty state; refresh itself must not throw.
  }
}
