import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/refresh/app_refresh.dart';
import 'package:transport_hisab/core/widgets/refreshable_state_view.dart';
import 'package:transport_hisab/features/vehicles/vehicle_provider.dart';
import 'package:transport_hisab/features/vehicles/vehicle_loans_screen.dart';

class AllLoansScreen extends ConsumerWidget {
  const AllLoansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    // Sold/retired vans can still carry loan history, so keep them selectable.
    final vehiclesAsync = ref.watch(allVehiclesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.loansNavLabel),
      ),
      body: vehiclesAsync.when(
        data: (vehicles) {
          if (vehicles.isEmpty) {
            return RefreshableStateView(
              onRefresh: () => refreshApp(ref),
              child: Text(l10n.allVehicles),
            );
          }
          return RefreshIndicator(
            onRefresh: () => refreshApp(ref),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: vehicles.length,
              itemBuilder: (context, index) {
                final vehicle = vehicles[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.local_shipping),
                    ),
                    title: Text(vehicle.regNo,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(vehicle.type),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => VehicleLoansScreen(vehicle: vehicle),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => RefreshableStateView(
          onRefresh: () => refreshApp(ref),
          child: Text(e.toString()),
        ),
      ),
    );
  }
}
