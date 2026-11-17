// Expiry alerts are presentation results still shared by the dashboard.
// Accounting result types live in ledger.dart.
class ExpiryAlerts {
  final List<ExpiryAlert> alerts;

  ExpiryAlerts({required this.alerts});

  Map<String, dynamic> toJson() => {
        'alerts': alerts.map((e) => e.toJson()).toList(),
      };
}

class ExpiryAlert {
  final int vehicleId;
  final String vehicleRegNo;
  final String type; // 'insurance', 'fitness', 'tax'
  final DateTime expiryDate;
  final int daysLeft;

  ExpiryAlert({
    required this.vehicleId,
    required this.vehicleRegNo,
    required this.type,
    required this.expiryDate,
    required this.daysLeft,
  });

  String get status {
    if (daysLeft <= 0) return 'expired';
    if (daysLeft <= 7) return 'critical';
    if (daysLeft <= 30) return 'warning';
    return 'ok';
  }

  Map<String, dynamic> toJson() => {
        'vehicleId': vehicleId,
        'vehicleRegNo': vehicleRegNo,
        'type': type,
        'expiryDate': expiryDate.toIso8601String(),
        'daysLeft': daysLeft,
        'status': status,
      };
}
