import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/date_utils.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/core/widgets/app_toast.dart';
import 'package:transport_hisab/features/dashboard/dashboard_provider.dart';
import 'package:transport_hisab/features/vehicles/vehicle_provider.dart';

class VehicleForm extends ConsumerStatefulWidget {
  final Vehicle? vehicle;

  const VehicleForm({super.key, this.vehicle});

  @override
  ConsumerState<VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends ConsumerState<VehicleForm> {
  final _formKey = GlobalKey<FormState>();
  final _regNoController = TextEditingController();
  final _typeController = TextEditingController();
  DateTime? _insuranceExpiry;
  DateTime? _fitnessExpiry;
  DateTime? _taxExpiry;
  String _status = 'active';
  bool _isSaving = false;
  int? _createdVehicleId;
  final _insuranceExpiryFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    if (widget.vehicle != null) {
      _regNoController.text = widget.vehicle!.regNo;
      _typeController.text = widget.vehicle!.type;
      _insuranceExpiry = widget.vehicle!.insuranceExpiry;
      _fitnessExpiry = widget.vehicle!.fitnessExpiry;
      _taxExpiry = widget.vehicle!.taxExpiry;
      _status = widget.vehicle!.status;
    }
  }

  @override
  void dispose() {
    _regNoController.dispose();
    _typeController.dispose();
    _insuranceExpiryFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEditing = widget.vehicle != null || _createdVehicleId != null;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isEditing ? l10n.edit : l10n.addVehicleTitle,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _regNoController,
              decoration: InputDecoration(
                labelText: l10n.vehicleLabel,
                hintText: l10n.vehicleRegNoHint,
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return l10n.errorRequired;
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _typeController,
              decoration: InputDecoration(
                labelText: l10n.vehicleTypeLabel,
                hintText: l10n.vehicleTypeHint,
              ),
              initialValue:
                  _typeController.text.isEmpty ? l10n.vehicleTypeHint : null,
            ),
            const SizedBox(height: 16),
            _DatePickerField(
              label: l10n.category_insurance,
              value: _insuranceExpiry,
              focusNode: _insuranceExpiryFocus,
              onChanged: (date) => setState(() => _insuranceExpiry = date),
            ),
            const SizedBox(height: 16),
            _DatePickerField(
              label: l10n.category_fitness,
              value: _fitnessExpiry,
              onChanged: (date) => setState(() => _fitnessExpiry = date),
            ),
            const SizedBox(height: 16),
            _DatePickerField(
              label: l10n.category_tax_token,
              value: _taxExpiry,
              onChanged: (date) => setState(() => _taxExpiry = date),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _status,
              decoration: InputDecoration(labelText: l10n.statusLabel),
              items: [
                DropdownMenuItem(
                    value: 'active', child: Text(l10n.statusActive)),
                DropdownMenuItem(value: 'sold', child: Text(l10n.statusSold)),
                DropdownMenuItem(
                    value: 'retired', child: Text(l10n.statusRetired)),
              ],
              onChanged: (value) => setState(() => _status = value!),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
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
    );
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_formKey.currentState!.validate()) return;
    if (_isSaving) return;

    setState(() => _isSaving = true);

    try {
      final dao = ref.read(vehicleDaoProvider);
      final regNo = _regNoController.text.trim();
      final existingId = widget.vehicle?.id ?? _createdVehicleId;
      if (await dao.isRegNoTaken(regNo, excludeId: existingId)) {
        if (mounted) {
          AppToast.showError(context, l10n.errorDuplicateRegNo);
          setState(() => _isSaving = false);
        }
        return;
      }
      final companion = VehiclesCompanion(
        regNo: Value(regNo),
        type: Value(_typeController.text.trim().isEmpty
            ? l10n.vehicleTypeHint
            : _typeController.text.trim()),
        insuranceExpiry: Value(_insuranceExpiry),
        fitnessExpiry: Value(_fitnessExpiry),
        taxExpiry: Value(_taxExpiry),
        status: Value(_status),
        updatedAt: Value(DateTime.now()),
      );

      final wasCreate = widget.vehicle == null && _createdVehicleId == null;
      if (existingId != null) {
        await dao.updateWithAudit(companion,
            id: existingId, userNote: 'Vehicle updated');
      } else {
        _createdVehicleId =
            await dao.insertWithAudit(companion, userNote: 'Vehicle added');
      }

      var keepEditing = false;
      if (wasCreate &&
          _insuranceExpiry == null &&
          _fitnessExpiry == null &&
          _taxExpiry == null) {
        final addNow = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(l10n.newVehicleExpiryPromptTitle),
            content: Text(l10n.newVehicleExpiryPromptMessage),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(l10n.later),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(l10n.addNow),
              ),
            ],
          ),
        );
        keepEditing = addNow == true;
      }

      ref.invalidate(activeVehiclesProvider);
      ref.invalidate(allVehiclesProvider);
      ref.invalidate(dashboardProvider);

      if (mounted) {
        AppToast.showSuccess(context, l10n.vehicleAddedSuccess);
        if (keepEditing) {
          _insuranceExpiryFocus.requestFocus();
        } else {
          Navigator.pop(context);
        }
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

class _DatePickerField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final FocusNode? focusNode;

  const _DatePickerField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.focusNode,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final first = firstExpiryPickerDate(value);
    final last = lastExpiryPickerDate(value);
    return Focus(
      focusNode: focusNode,
      child: InkWell(
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: value == null
                ? DateTime.now()
                : clampPickerDate(value!, first: first, last: last),
            firstDate: first,
            lastDate: last,
          );
          if (picked != null) onChanged(picked);
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: const Icon(Icons.calendar_today),
          ),
          child: Text(
            value != null ? formatDate(value!, context: context) : l10n.today,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
      ),
    );
  }
}
