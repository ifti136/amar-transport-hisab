import 'dart:async';

import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database.dart';
import 'app_refresh.dart';

/// Invalidates one-shot providers after a table change, including changes
/// applied by a cloud pull. Drift stream providers refresh themselves.
///
/// Sync bookkeeping writes (`sync_meta`) are ignored, otherwise persisting the
/// last-synced time would schedule another refresh indefinitely.
class DataRefreshGate extends ConsumerStatefulWidget {
  final Widget child;

  const DataRefreshGate({super.key, required this.child});

  @override
  ConsumerState<DataRefreshGate> createState() => _DataRefreshGateState();
}

class _DataRefreshGateState extends ConsumerState<DataRefreshGate> {
  StreamSubscription<Set<TableUpdate>>? _subscription;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final db = ref.read(databaseProvider);
    _subscription = db.tableUpdates().listen(_onUpdates);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  void _onUpdates(Set<TableUpdate> updates) {
    if (updates.isEmpty) return;
    final metaTable = ref.read(databaseProvider).syncMeta.actualTableName;
    if (updates.every((update) => update.table == metaTable)) return;

    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 250), () {
      if (mounted) invalidateFinancialProviders(ref);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
