import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/date_utils.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/core/widgets/app_toast.dart';
import 'package:transport_hisab/features/dashboard/dashboard_provider.dart';
import 'package:transport_hisab/features/vehicles/vehicle_loan_provider.dart';

class AddLoanSheet extends ConsumerStatefulWidget {
  final Vehicle vehicle;
  final VehicleLoan? loan;

  const AddLoanSheet({super.key, required this.vehicle, this.loan});

  @override
  ConsumerState<AddLoanSheet> createState() => _AddLoanSheetState();
}

class _AddLoanSheetState extends ConsumerState<AddLoanSheet> {
  final _formKey = GlobalKey<FormState>();
  final _principalController = TextEditingController();
  final _interestRateController = TextEditingController();
  final _noteController = TextEditingController();

  late DateTime _startDate;
  bool _isSaving = false;

  bool get isEditing => widget.loan != null;

  @override
  void initState() {
    super.initState();
    if (widget.loan != null) {
      final loan = widget.loan!;
      _principalController.text =
          (loan.principalPaisa / 100).toStringAsFixed(0);
      _interestRateController.text =
          (loan.annualInterestRateBps / 100).toStringAsFixed(1);
      _startDate = loan.startDate;
    } else {
      _startDate = DateTime.now();
    }
  }

  @override
  void dispose() {
    _principalController.dispose();
    _interestRateController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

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
            Text(isEditing ? l10n.edit : l10n.addLoanTitle,
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),

            // Vehicle Info (read-only)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.directions_bus,
                        color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.vehicle.regNo,
                              style: Theme.of(context).textTheme.titleMedium),
                          Text(widget.vehicle.type,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Principal
            TextFormField(
              controller: _principalController,
              decoration: InputDecoration(
                labelText: l10n.principalLabel,
                hintText: l10n.principalHint,
                prefixText: '৳ ',
              ),
              keyboardType: TextInputType.number,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return l10n.errorRequired;
                }
                final parsed = parseMoneyInput(value);
                if (parsed is Failure || parsed.value.paisa <= 0) {
                  return l10n.errorPositiveAmount;
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // Interest Rate
            TextFormField(
              controller: _interestRateController,
              decoration: InputDecoration(
                labelText: l10n.interestRateLabel,
                hintText: l10n.interestRateHint,
              ),
              keyboardType: TextInputType.numberWithOptions(decimal: true),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return l10n.errorRequired;
                }
                final parsed = double.tryParse(
                  toEnDigits(value.trim()).replaceAll(',', ''),
                );
                if (parsed == null || parsed < 0) {
                  return l10n.errorPositiveAmount;
                }
                return null;
              },
            ),
            const SizedBox(height: 16),

            // Start Date
            InkWell(
              onTap: () async {
                final first = firstPickerDate(_startDate);
                final last = lastPickerDate();
                final picked = await showDatePicker(
                  context: context,
                  initialDate:
                      clampPickerDate(_startDate, first: first, last: last),
                  firstDate: first,
                  lastDate: last,
                );
                if (picked != null) setState(() => _startDate = picked);
              },
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: l10n.startDateLabel,
                  suffixIcon: const Icon(Icons.calendar_today),
                ),
                child: Text(formatDate(_startDate, context: context)),
              ),
            ),
            const SizedBox(height: 16),

            // Note
            TextFormField(
              controller: _noteController,
              decoration: InputDecoration(
                labelText: l10n.noteLabel,
                hintText: l10n.noteHint,
              ),
              maxLines: 2,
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
      final pRes = parseMoneyInput(_principalController.text);
      final principalPaisa = pRes is Success ? pRes.value.paisa : 0;
      final rateEn =
          toEnDigits(_interestRateController.text.trim()).replaceAll(',', '');
      final rateDouble = double.tryParse(rateEn) ?? 0.0;
      final interestRateBps =
          (rateDouble * 100).round(); // Convert % to basis points

      final dao = ref.read(vehicleLoanDaoProvider);
      if (isEditing) {
        final instDao = ref.read(loanInstallmentDaoProvider);
        final repaidPrincipal = await instDao.getTotalPrincipalPaid(
          widget.loan!.id,
          DateTime(9999, 12, 31),
        );
        if (principalPaisa < repaidPrincipal) {
          if (mounted) {
            AppToast.showError(
              context,
              'Principal cannot be less than already repaid amount (${formatMoney(Money.paisa(repaidPrincipal), context: context)}).', // i18n-ignore
            );
          }
          return;
        }
        await dao.updateWithAudit(
          VehicleLoansCompanion(
            vehicleId: Value(widget.vehicle.id),
            principalPaisa: Value(principalPaisa),
            annualInterestRateBps: Value(interestRateBps),
            startDate: Value(_startDate),
          ),
          id: widget.loan!.id,
          userNote: 'Vehicle loan updated',
        );
      } else {
        await dao.insertWithAudit(
          VehicleLoansCompanion.insert(
            vehicleId: widget.vehicle.id,
            principalPaisa: principalPaisa,
            annualInterestRateBps: interestRateBps,
            startDate: _startDate,
          ),
          userNote: 'Vehicle loan added',
        );
      }

      if (mounted) {
        AppToast.showSuccess(context, l10n.loanAddedSuccess);
        Navigator.pop(context);
        ref.invalidate(vehicleLoansProvider(widget.vehicle.id));
        ref.invalidate(allLoansProvider);
        ref.invalidate(dashboardProvider);
        if (isEditing) {
          ref.invalidate(loanOutstandingProvider);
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
