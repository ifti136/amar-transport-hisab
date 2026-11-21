import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/domain/accounting/ledger.dart';
import 'package:transport_hisab/features/vehicles/vehicle_provider.dart';

const String _kExpiryAlertsKey = 'expiry_alerts_enabled';

/// Stable identifiers for the vehicle documents tracked by the app.
///
/// These keys are what the service emits and stores going forward. Legacy rows
/// or callers may still hold the old English labels; [expiryDocumentKey]
/// normalises those without breaking them.
const String kExpiryDocumentInsurance = 'insurance';
const String kExpiryDocumentFitness = 'fitness';
const String kExpiryDocumentTaxToken = 'tax_token';

/// Maps a stored document value (new key or legacy English label) to its key.
String expiryDocumentKey(String value) {
  switch (value.trim().toLowerCase()) {
    case 'insurance':
      return kExpiryDocumentInsurance;
    case 'fitness':
      return kExpiryDocumentFitness;
    case 'tax':
    case 'tax token':
    case 'tax_token':
      return kExpiryDocumentTaxToken;
    default:
      return value;
  }
}

/// Localised display name for a document key or legacy English label.
String expiryDocumentLabel(AppLocalizations l10n, String value) {
  switch (expiryDocumentKey(value)) {
    case kExpiryDocumentInsurance:
      return l10n.documentInsurance;
    case kExpiryDocumentFitness:
      return l10n.documentFitness;
    case kExpiryDocumentTaxToken:
      return l10n.documentTaxToken;
    default:
      return value;
  }
}

class ExpiryAlertsEnabledNotifier extends StateNotifier<bool> {
  ExpiryAlertsEnabledNotifier() : super(true) {
    _loadState();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(_kExpiryAlertsKey) ?? true;
  }

  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kExpiryAlertsKey, enabled);
    state = enabled;
  }
}

final expiryAlertsEnabledProvider =
    StateNotifierProvider<ExpiryAlertsEnabledNotifier, bool>((ref) {
  return ExpiryAlertsEnabledNotifier();
});

class DocumentExpiryItem {
  final int vehicleId;
  final String regNo;
  final String documentType;
  final String expiryDate;
  final int daysRemaining;
  final bool isExpired;
  final bool isUrgent; // <= 7 days

  DocumentExpiryItem({
    required this.vehicleId,
    required this.regNo,
    required this.documentType,
    required this.expiryDate,
    required this.daysRemaining,
    required this.isExpired,
    required this.isUrgent,
  });
}

/// Provider calculating active document expiry alerts across all vehicles
final vehicleExpiryAlertsListProvider =
    Provider<List<DocumentExpiryItem>>((ref) {
  final isEnabled = ref.watch(expiryAlertsEnabledProvider);
  if (!isEnabled) return [];

  final vehiclesAsync = ref.watch(activeVehiclesProvider);
  return vehiclesAsync.maybeWhen(
    data: (vehicles) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final alerts = <DocumentExpiryItem>[];

      for (final v in vehicles) {
        _checkExpiry(v.id, v.regNo, kExpiryDocumentFitness, v.fitnessExpiry,
            today, alerts);
        _checkExpiry(v.id, v.regNo, kExpiryDocumentInsurance, v.insuranceExpiry,
            today, alerts);
        _checkExpiry(
            v.id, v.regNo, kExpiryDocumentTaxToken, v.taxExpiry, today, alerts);
      }

      alerts.sort((a, b) => a.daysRemaining.compareTo(b.daysRemaining));
      return alerts;
    },
    orElse: () => [],
  );
});

void _checkExpiry(
  int vehicleId,
  String regNo,
  String docType,
  DateTime? date,
  DateTime today,
  List<DocumentExpiryItem> list,
) {
  if (date == null) return;
  final days = daysUntil(date, today);

  if (days <= 30) {
    list.add(DocumentExpiryItem(
      vehicleId: vehicleId,
      regNo: regNo,
      documentType: docType,
      expiryDate:
          '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
      daysRemaining: days,
      isExpired: days < 0,
      isUrgent: days >= 0 && days <= 7,
    ));
  }
}
