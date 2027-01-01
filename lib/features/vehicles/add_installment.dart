import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:transport_hisab/core/db/database.dart';
import 'package:transport_hisab/core/theme/colors.dart';
import 'package:transport_hisab/core/date_utils.dart';
import 'package:transport_hisab/core/formatters.dart';
import 'package:transport_hisab/core/widgets/app_toast.dart';
import 'package:transport_hisab/features/dashboard/dashboard_provider.dart';
import 'package:transport_hisab/features/vehicles/vehicle_loan_provider.dart';
import 'package:transport_hisab/domain/accounting/loan_interest.dart';

class AddInstallmentSheet extends ConsumerStatefulWidget {
  final VehicleLoan loan;
  final Vehicle vehicle;

  const AddInstallmentSheet(
      {super.key, required this.loan, required this.vehicle});

  @override
  ConsumerState<AddInstallmentSheet> createState() =>
      _AddInstallmentSheetState();
}

class _AddInstallmentSheetState extends ConsumerState<AddInstallmentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _totalPaidController = TextEditingController();
  final _principalController = TextEditingController();
  final _interestController = TextEditingController();
  final _noteController = TextEditingController();

  DateTime _installmentDate = startOfDay(DateTime.now());
  int _outstanding = 0;
  int _principalLimitPaisa = 0;
  int _suggestedInterestPaisa = 0;
  bool _loading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadOutstanding();
  }

  String _takaInput(int paisa) {
    final taka = paisa / 100;
    return taka == taka.roundToDouble()
        ? taka.toStringAsFixed(0)
        : taka.toStringAsFixed(2);
  }

  Future<void> _loadOutstanding() async {
    final dao = ref.read(vehicleLoanDaoProvider);
    final asOf = endOfDay(_installmentDate);
    final outstanding =
        await dao.getLoanOutstanding(widget.loan.id, asOf);
    // Installments dated after the chosen day still count against the loan.
    final principalLimit =
        await dao.getLoanOutstanding(widget.loan.id, DateTime(9999, 12, 31));
    final latest =
        await dao.getLatestInstallmentDate(widget.loan.id, asOf);

    // Interest accrues from the later of the loan start and the latest prior
    // installment on or before the selected date.
    final fromDate = latest != null &&
            latest.isAfter(widget.loan.startDate)
        ? latest
        : widget.loan.startDate;
    final suggested = suggestedLoanInterestPaisa(
      outstandingPrincipalPaisa: outstanding,
      annualInterestRateBps: widget.loan.annualInterestRateBps,
      fromDate: fromDate,
      toDate: _installmentDate,
    );

    if (mounted) {
      setState(() {
        _outstanding = outstanding;
        _principalLimitPaisa = principalLimit;
        _suggestedInterestPaisa = suggested;
        _loading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final last = lastPickerDate();
    var first = firstPickerDateOnOrAfter(widget.loan.startDate);
    if (first.isAfter(last)) first = last;
    final picked = await showDatePicker(
      context: context,
      initialDate: clampPickerDate(
        _installmentDate,
        first: first,
        last: last,
      ),
      firstDate: first,
      lastDate: last,
    );
    if (picked == null) return;
    setState(() => _installmentDate = startOfDay(picked));
    await _loadOutstanding();
  }

  @override
  void dispose() {
    _totalPaidController.dispose();
    _principalController.dispose();
    _interestController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int _paisaOf(TextEditingController controller) {
    final parsed = parseMoneyInput(controller.text);
    return parsed is Success ? parsed.value.paisa : 0;
  }

  void _updatePrincipal() {
    final total = _paisaOf(_totalPaidController);
    final interest = _paisaOf(_interestController);
    final principal = total - interest;
    if (principal >= 0) {
      _principalController.text = _takaInput(principal);
    }
  }

  void _updateInterest() {
    final total = _paisaOf(_totalPaidController);
    final principal = _paisaOf(_principalController);
    final interest = total - principal;
    if (interest >= 0) {
      _interestController.text = _takaInput(interest);
    }
  }

  void _applySuggestedInterest() {
    _interestController.text = _takaInput(_suggestedInterestPaisa);
    _updatePrincipal();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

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
            Text(l10n.addInstallmentTitle,
                style: theme.textTheme.headlineSmall),
            const SizedBox(height: 16),

            // Loan Info
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        '${l10n.loanDetailTitle(widget.loan.id)} - ${widget.vehicle.regNo}',
                        style: theme.textTheme.titleMedium), // i18n-ignore
                    const SizedBox(height: 8),
                    _SummaryRow(
                        label: 'Principal',
                        value: formatMoney(
                            Money.paisa(widget.loan.principalPaisa),
                            context: context)),
                    _SummaryRow(
                        label: 'Interest Rate',
                        value:
                            '${(widget.loan.annualInterestRateBps / 100).toStringAsFixed(2)}%'),
                    _SummaryRow(
                        label: 'Outstanding',
                        value: formatMoney(Money.paisa(_outstanding),
                            context: context),
                        color: Theme.of(context)
                            .extension<AppSemanticColors>()!
                            .danger),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            if (_loading)
              const Center(child: CircularProgressIndicator())
            else ...[
              // Date
              InkWell(
                key: const Key('installment_date_field'),
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l10n.installmentDateLabel,
                    suffixIcon: const Icon(Icons.calendar_today),
                  ),
                  child: Text(formatDate(_installmentDate, context: context)),
                ),
              ),
              const SizedBox(height: 16),

              // Total Paid
              TextFormField(
                controller: _totalPaidController,
                decoration: InputDecoration(
                  labelText: l10n.totalPaidLabel,
                  hintText: l10n.totalPaidHint,
                  prefixText: '৳ ',
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) {
                  _updatePrincipal();
                  setState(() {});
                },
                validator: (value) {
                  if (value == null || value.trim().isEmpty)
                    return l10n.errorRequired;
                  final parsed = parseMoneyInput(value);
                  if (parsed is Failure || parsed.value.paisa <= 0)
                    return l10n.errorInvalidNumber;
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Principal Portion
              TextFormField(
                controller: _principalController,
                decoration: InputDecoration(
                  labelText: l10n.principalPortionLabel,
                  hintText: l10n.principalPortionHint,
                  prefixText: '৳ ',
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) {
                  _updateInterest();
                  setState(() {});
                },
                validator: (value) {
                  if (value == null || value.trim().isEmpty)
                    return l10n.errorRequired;
                  final parsed = parseMoneyInput(value);
                  if (parsed is Failure || parsed.value.paisa < 0)
                    return l10n.errorInvalidNumber;
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Interest Portion
              TextFormField(
                controller: _interestController,
                decoration: InputDecoration(
                  labelText: l10n.interestPortionLabel,
                  hintText: l10n.interestPortionHint,
                  prefixText: '৳ ',
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) {
                  _updatePrincipal();
                  setState(() {});
                },
                validator: (value) {
                  if (value == null || value.trim().isEmpty)
                    return l10n.errorRequired;
                  final parsed = parseMoneyInput(value);
                  if (parsed is Failure || parsed.value.paisa < 0)
                    return l10n.errorInvalidNumber;
                  return null;
                },
              ),
              if (_suggestedInterestPaisa > 0)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const Key('suggested_interest_button'),
                    onPressed: _applySuggestedInterest,
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: Text(
                      l10n.suggestedInterestAction(formatMoney(
                        Money.paisa(_suggestedInterestPaisa),
                        context: context,
                      )),
                    ),
                  ),
                ),
              const SizedBox(height: 16),

              // Validation Warning
              _ValidationWarning(
                totalPaid: _paisaOf(_totalPaidController),
                principal: _paisaOf(_principalController),
                interest: _paisaOf(_interestController),
              ),
              const SizedBox(height: 16),

              // Note
              TextFormField(
                controller: _noteController,
                decoration: InputDecoration(
                  labelText: l10n.noteLabel,
                  hintText: l10n.noteLabel,
                ),
                maxLines: 2,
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
                          : Text(l10n.addInstallmentTitle),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    if (!_formKey.currentState!.validate()) return;
    if (_isSaving) return;

    final totRes = parseMoneyInput(_totalPaidController.text);
    final totalPaid = totRes is Success ? totRes.value.paisa : 0;
    final prinRes = parseMoneyInput(_principalController.text);
    final principal = prinRes is Success ? prinRes.value.paisa : 0;
    final intRes = parseMoneyInput(_interestController.text);
    final interest = intRes is Success ? intRes.value.paisa : 0;

    // Validate principal + interest = total
    if (principal + interest != totalPaid) {
      AppToast.showWarning(
        context,
        l10n.validationWarning(
          formatMoney(Money.paisa(principal + interest), context: context),
          formatMoney(Money.paisa(totalPaid), context: context),
        ),
      );
      return;
    }

    // Validate principal <= outstanding
    if (principal > _principalLimitPaisa) {
      AppToast.showWarning(context, l10n.principalExceedsOutstanding);
      return;
    }

    setState(() => _isSaving = true);

    try {
      final dao = ref.read(loanInstallmentDaoProvider);
      await dao.insertWithAudit(
          LoanInstallmentsCompanion.insert(
            loanId: widget.loan.id,
            installmentDate: _installmentDate,
            totalPaidPaisa: totalPaid,
            principalPortionPaisa: principal,
            interestPortionPaisa: interest,
            note: Value(_noteController.text.trim().isEmpty
                ? null
                : _noteController.text.trim()),
          ),
          userNote: 'Loan installment added');

      if (mounted) {
        AppToast.showSuccess(context, l10n.installmentAddedSuccess);
        Navigator.pop(context);
        ref.invalidate(loanInstallmentsProvider(widget.loan.id));
        ref.invalidate(vehicleLoansProvider(widget.vehicle.id));
        ref.invalidate(loanOutstandingProvider);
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

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _SummaryRow({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          Text(value,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(color: color, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

class _ValidationWarning extends StatelessWidget {
  final int totalPaid;
  final int principal;
  final int interest;

  const _ValidationWarning(
      {required this.totalPaid,
      required this.principal,
      required this.interest});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final sum = principal + interest;
    if (sum == totalPaid) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.warning, color: theme.colorScheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.validationWarning(
                formatMoney(Money.paisa(sum), context: context),
                formatMoney(Money.paisa(totalPaid), context: context),
              ),
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
