import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/date_utils.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/core/widgets/app_toast.dart';
import 'package:transport_hisab/features/dashboard/dashboard_provider.dart';
import 'package:transport_hisab/features/money/money_provider.dart';
import 'package:transport_hisab/features/vehicles/vehicle_provider.dart';

class FuelForm extends ConsumerStatefulWidget {
  final FuelRecord? fuel;

  /// Authoritative linked-expense amount when editing. Falls back to the
  /// stored rate only for a newly created row.
  final int? amountPaisa;

  const FuelForm({super.key, this.fuel, this.amountPaisa});

  @override
  ConsumerState<FuelForm> createState() => _FuelFormState();
}

class _FuelFormState extends ConsumerState<FuelForm> {
  final _formKey = GlobalKey<FormState>();
  final _litresController = TextEditingController();
  final _rateController = TextEditingController();
  final _totalController = TextEditingController();
  final _odometerController = TextEditingController();

  int? _vehicleId;
  DateTime _fuelDate = DateTime.now();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.fuel != null) {
      _vehicleId = widget.fuel!.vehicleId;
      _fuelDate = widget.fuel!.fuelDate;
      _litresController.text =
          (widget.fuel!.litresCenti / 100).toStringAsFixed(2);
      final totalPaisa = widget.amountPaisa ??
          (widget.fuel!.ratePerLitrePaisa * widget.fuel!.litresCenti / 100)
              .round();
      _totalController.text = (totalPaisa / 100).toStringAsFixed(2);
      if (widget.fuel!.odometer != null) {
        _odometerController.text = widget.fuel!.odometer.toString();
      }
      _syncRateFromTotal();
    }
  }

  @override
  void dispose() {
    _litresController.dispose();
    _rateController.dispose();
    _totalController.dispose();
    _odometerController.dispose();
    super.dispose();
  }

  /// Total is authoritative; the displayed rate is derived from total/litres.
  void _syncRateFromTotal() {
    final litresRes = parseMoneyInput(_litresController.text.trim());
    final litresCenti = litresRes is Success ? litresRes.value.paisa : 0;
    final total = parseMoneyInput(_totalController.text);
    if (litresCenti > 0 && total is Success) {
      final ratePaisa = (total.value.paisa * 100 / litresCenti).round();
      _rateController.text = (ratePaisa / 100).toStringAsFixed(2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEditing = widget.fuel != null;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isEditing ? l10n.edit : l10n.addFuelTitle,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),

              // Vehicle Picker
              _PickerField<int>(
                label: l10n.vehicleLabel,
                value: _vehicleId,
                asyncValue: ref.watch(activeVehiclesProvider),
                getLabel: (v) => '${v.regNo} (${v.type})',
                getId: (v) => v.id,
                onChanged: (id) => setState(() => _vehicleId = id),
                validator: (id) => id == null ? l10n.errorRequired : null,
              ),
              const SizedBox(height: 16),

              // Date Picker
              InkWell(
                onTap: () async {
                  final first = firstPickerDate(_fuelDate);
                  final last = lastPickerDate();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate:
                        clampPickerDate(_fuelDate, first: first, last: last),
                    firstDate: first,
                    lastDate: last,
                  );
                  if (picked != null) setState(() => _fuelDate = picked);
                },
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l10n.dateLabel,
                    suffixIcon: const Icon(Icons.calendar_today),
                  ),
                  child: Text(formatDate(_fuelDate, context: context)),
                ),
              ),
              const SizedBox(height: 16),

              // Litres
              TextFormField(
                controller: _litresController,
                decoration: InputDecoration(
                  labelText: l10n.litresLabel,
                  hintText: l10n.litresHint,
                  suffixText: 'L', // i18n-ignore
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => _syncRateFromTotal(),
                validator: (value) {
                  if (value == null || value.trim().isEmpty)
                    return l10n.errorRequired;
                  final parsed = parseMoneyInput(value.trim());
                  if (parsed is! Success || parsed.value.paisa <= 0)
                    return l10n.errorPositiveAmount;
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Rate per Litre
              TextFormField(
                controller: _rateController,
                decoration: InputDecoration(
                  labelText: l10n.rateLabel,
                  hintText: l10n.rateHint,
                  prefixText: '৳ ',
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                readOnly: true,
                validator: (value) {
                  if (value == null || value.trim().isEmpty)
                    return l10n.errorRequired;
                  final res = parseMoneyInput(value);
                  if (res is Failure) return res.error;
                  if (res is Success && res.value.paisa <= 0)
                    return l10n.errorPositiveAmount;
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Total (authoritative, editable)
              TextFormField(
                controller: _totalController,
                decoration: InputDecoration(
                  labelText: l10n.totalLabel,
                  hintText: l10n.totalHint,
                  prefixText: '৳ ',
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => _syncRateFromTotal(),
                validator: (value) {
                  if (value == null || value.trim().isEmpty)
                    return l10n.errorRequired;
                  final res = parseMoneyInput(value);
                  if (res is Failure) return res.error;
                  if (res is Success && res.value.paisa <= 0)
                    return l10n.errorPositiveAmount;
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Odometer (optional)
              TextFormField(
                controller: _odometerController,
                decoration: InputDecoration(
                  labelText: l10n.odometerLabel,
                  hintText: l10n.odometerHint,
                  suffixText: 'km', // i18n-ignore
                ),
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return null;
                  final parsed = int.tryParse(toEnDigits(value.trim()));
                  if (parsed == null || parsed < 0)
                    return l10n.errorInvalidNumber;
                  return null;
                },
              ),
              const SizedBox(height: 24),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _isSaving ? null : () => Navigator.pop(context),
                      child: Text(l10n.cancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _isSaving ? null : _save,
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : Text(isEditing ? l10n.save : l10n.add),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_formKey.currentState!.validate()) return;
    if (_vehicleId == null) return;

    setState(() => _isSaving = true);

    try {
      final litresRes = parseMoneyInput(_litresController.text.trim());
      final litresCenti = litresRes is Success ? litresRes.value.paisa : 0;
      final totalRes = parseMoneyInput(_totalController.text);
      final totalPaisa = totalRes is Success ? totalRes.value.paisa : 0;
      final ratePaisa =
          litresCenti > 0 ? (totalPaisa * 100 / litresCenti).round() : 0;
      final odometer = _odometerController.text.trim().isEmpty
          ? null
          : int.tryParse(toEnDigits(_odometerController.text.trim()));

      final dao = ref.read(fuelDaoProvider);
      final expenseDao = ref.read(expenseDaoProvider);
      final db = ref.read(databaseProvider);

      await db.transaction(() async {
        if (widget.fuel != null) {
          // Update the linked diesel expense without touching its note: this
          // form does not edit the note, so a partial update must leave it as-is.
          final expenseCompanion = ExpensesCompanion(
            vehicleId: Value(_vehicleId!),
            category: const Value('diesel'),
            amountPaisa: Value(totalPaisa),
            expenseDate: Value(_fuelDate),
            updatedAt: Value(DateTime.now()),
          );
          await expenseDao.updateWithAudit(expenseCompanion,
              id: widget.fuel!.expenseId, userNote: 'Fuel expense updated');

          // Update the fuel record, including its optional odometer.
          final fuelCompanion = FuelRecordsCompanion(
            vehicleId: Value(_vehicleId!),
            litresCenti: Value(litresCenti),
            ratePerLitrePaisa: Value(ratePaisa),
            odometer: Value(odometer),
            fuelDate: Value(_fuelDate),
            updatedAt: Value(DateTime.now()),
          );
          await dao.updateWithAudit(fuelCompanion,
              id: widget.fuel!.id, userNote: 'Fuel record updated');
        } else {
          // 1. Insert expense first to obtain expense_id
          final expenseCompanion = ExpensesCompanion(
            vehicleId: Value(_vehicleId!),
            category: const Value('diesel'),
            amountPaisa: Value(totalPaisa),
            expenseDate: Value(_fuelDate),
            note: const Value('Fuel purchase'),
            updatedAt: Value(DateTime.now()),
          );
          final expenseId = await expenseDao.insertWithAudit(expenseCompanion,
              userNote: 'Fuel expense added');

          // 2. Insert fuel record with valid expenseId
          final fuelCompanion = FuelRecordsCompanion(
            vehicleId: Value(_vehicleId!),
            expenseId: Value(expenseId),
            litresCenti: Value(litresCenti),
            ratePerLitrePaisa: Value(ratePaisa),
            odometer: Value(odometer),
            fuelDate: Value(_fuelDate),
            updatedAt: Value(DateTime.now()),
          );
          await dao.insertWithAudit(fuelCompanion, userNote: 'Fuel record added');
        }
      });

      if (mounted) {
        AppToast.showSuccess(context, l10n.fuelAddedSuccess);
        Navigator.pop(context);
        ref.invalidate(fuelRecordsWithAmountsProvider(const FuelFilter()));
        ref.invalidate(expensesProvider(const ExpenseFilter()));
        ref.invalidate(dashboardProvider);
      }
    } catch (e) {
      if (mounted) {
        AppToast.showError(context, l10n.operationFailed(e.toString()));
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }
}

class _PickerField<T> extends StatelessWidget {
  final String label;
  final int? value;
  final AsyncValue<List<dynamic>> asyncValue;
  final String Function(dynamic) getLabel;
  final int Function(dynamic) getId;
  final ValueChanged<int?> onChanged;
  final String? Function(int?)? validator;

  const _PickerField({
    required this.label,
    required this.value,
    required this.asyncValue,
    required this.getLabel,
    required this.getId,
    required this.onChanged,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return asyncValue.when(
      data: (items) {
        if (items.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 8),
              Text(l10n.noItemsAvailable(label),
                  style: Theme.of(context).textTheme.bodyMedium),
            ],
          );
        }

        return DropdownButtonFormField<int>(
          value: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: items
              .map((item) => DropdownMenuItem(
                    value: getId(item),
                    child: Text(getLabel(item)),
                  ))
              .toList(),
          onChanged: onChanged,
          validator: validator,
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => Text(l10n.errorLoadingItems(label)),
    );
  }
}
