import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../../Services/leave_pin_guard.dart';
import '../../../../Services/parent_secure_storage.dart';
import '../../../../Theme/app_theme.dart';
import '../../../Widgets/app_snack_bar.dart';
import '../Controllers/parent_controller.dart';

class ApplyLeaveBottomSheet extends StatefulWidget {
  const ApplyLeaveBottomSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    final controller = Provider.of<ParentController>(context, listen: false);
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ChangeNotifierProvider.value(
        value: controller,
        child: const ApplyLeaveBottomSheet(),
      ),
    );
  }

  @override
  State<ApplyLeaveBottomSheet> createState() => _ApplyLeaveBottomSheetState();
}

class _ApplyLeaveBottomSheetState extends State<ApplyLeaveBottomSheet> {
  static const MethodChannel _securityChannel =
      MethodChannel('com.intelliattend.parent/security');

  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  bool _isAuthenticating = false;

  String _selectedLeaveType = 'Medical Leave';
  final List<String> _leaveTypes = [
    'Medical Leave',
    'Academic On-Duty (OD)',
    'Family Event / Function',
    'Special Leave',
    'Emergency Leave',
  ];

  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 1));

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final normalizedStart = DateTime(
      _startDate.year,
      _startDate.month,
      _startDate.day,
    );
    final normalizedEnd = DateTime(
      _endDate.year,
      _endDate.month,
      _endDate.day,
    );
    final earliestAllowed = DateTime.now().subtract(const Duration(days: 7));
    final firstDate = isStart ? earliestAllowed : normalizedStart;
    final initialDate = isStart
        ? (normalizedStart.isBefore(firstDate) ? firstDate : normalizedStart)
        : (normalizedEnd.isBefore(normalizedStart)
            ? normalizedStart
            : normalizedEnd);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: DateTime.now().add(const Duration(days: 60)),
    );

    if (picked != null) {
      setState(() {
        if (isStart) {
          _startDate = picked;
          if (_endDate.isBefore(_startDate)) {
            _endDate = _startDate;
          }
        } else {
          _endDate = picked.isBefore(_startDate) ? _startDate : picked;
        }
      });
    }
  }

  Future<bool> _verifyIdentityBeforeSubmit(String childName) async {
    try {
      final result = await _securityChannel.invokeMethod<String>(
        'authenticateUser',
        {
          'title': 'Confirm Leave Application',
          'subtitle':
              'Verify with Fingerprint or PIN to apply leave for $childName',
        },
      );
      if (result == 'SUCCESS') return true;
      if (result == 'CANCELLED' || result == 'FAILED') {
        if (mounted) {
          AppSnackBar.showError(
            context,
            'Verification cancelled. Leave application was not submitted.',
          );
        }
        return false;
      }
    } on MissingPluginException {
      // Fall back to in-app PIN verification on non-Android platforms.
    } on PlatformException {
      // Fall back to in-app PIN verification when hardware auth is unavailable.
    }
    if (!mounted) return false;
    return _showFallbackPinDialog();
  }

  Future<bool> _showFallbackPinDialog() async {
    final storedRecord = await LeavePinGuard.loadOrMigrateRecord();
    final isCreatingPin = storedRecord == null;
    final lockout = await LeavePinGuard.getRemainingLockout();
    if (!mounted) return false;

    final pinController = TextEditingController();
    String? errorText = lockout != null
        ? 'Too many attempts. Try again in ${LeavePinGuard.formatRemaining(lockout)}.'
        : null;

    final verified = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.card(ctx),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              const Icon(Icons.lock_rounded, color: Color(0xFF2DD4BF)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isCreatingPin
                      ? 'Set 4-Digit Confirmation PIN'
                      : 'Enter Confirmation PIN',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.text(ctx),
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isCreatingPin
                    ? 'Device lock screen is not configured. Create a 4-digit Parent PIN to confirm leave submissions.'
                    : 'Enter your 4-digit Parent Confirmation PIN to submit this leave application.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary(ctx),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pinController,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  hintText: '4-digit PIN',
                  errorText: errorText,
                  counterText: '',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2DD4BF),
                foregroundColor: Colors.black,
              ),
              onPressed: () async {
                final activeLockout = await LeavePinGuard.getRemainingLockout();
                if (activeLockout != null) {
                  setDialogState(
                    () => errorText =
                        'Too many attempts. Try again in ${LeavePinGuard.formatRemaining(activeLockout)}.',
                  );
                  return;
                }
                final entered = pinController.text.trim();
                if (entered.length != 4) {
                  setDialogState(
                    () => errorText = 'Please enter a 4-digit PIN.',
                  );
                  return;
                }
                if (isCreatingPin) {
                  await ParentSecureStorage.writeLeaveConfirmPinRecord(
                    LeavePinGuard.createRecord(entered),
                  );
                  await LeavePinGuard.resetFailures();
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } else if (LeavePinGuard.verifyPin(entered, storedRecord)) {
                  await LeavePinGuard.resetFailures();
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } else {
                  final locked = await LeavePinGuard.registerFailedAttempt();
                  if (!ctx.mounted) return;
                  setDialogState(
                    () => errorText = locked
                        ? 'Too many attempts. Try again in ${LeavePinGuard.formatRemaining(LeavePinGuard.lockoutDuration)}.'
                        : 'Incorrect PIN. Try again.',
                  );
                }
              },
              child: const Text(
                'Confirm',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
    pinController.dispose();
    return verified == true;
  }

  Future<void> _submit() async {
    if (_isAuthenticating) return;
    HapticFeedback.mediumImpact();

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final reasonText = _reasonController.text.trim();
    if (reasonText.isEmpty) return;

    final controller = context.read<ParentController>();
    setState(() => _isAuthenticating = true);
    final verified = await _verifyIdentityBeforeSubmit(
      controller.activeChild.name,
    );
    if (!mounted) return;
    setState(() => _isAuthenticating = false);
    if (!verified) return;

    controller.submitLeaveRequest(
      leaveType: _selectedLeaveType,
      startDate: _startDate,
      endDate: _endDate,
      reason: reasonText,
    );

    Navigator.pop(context, true);

    AppSnackBar.showSuccess(
      context,
      'Leave application submitted to Class Advisor.',
      icon: Icons.check_circle_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('EEE, dd MMM yyyy');
    final activeChild = context.watch<ParentController>().activeChild;
    final startDay = DateTime(_startDate.year, _startDate.month, _startDate.day);
    final endDay = DateTime(_endDate.year, _endDate.month, _endDate.day);
    final dayCount = (endDay.difference(startDay).inDays + 1).clamp(1, 365);

    return Container(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.border(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Title
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2DD4BF).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.edit_calendar_rounded, color: Color(0xFF2DD4BF), size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Apply for Student Leave',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.text(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'For ${activeChild.name.split(' ').first} • Roll ${activeChild.rollNumber}',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              // Leave Category Chips
              Text(
                'Leave Category',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary(context),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _leaveTypes.map((type) {
                  final selected = _selectedLeaveType == type;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedLeaveType = type);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFF2DD4BF).withValues(alpha: 0.16)
                            : AppTheme.surface(context),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? const Color(0xFF2DD4BF)
                              : AppTheme.border(context),
                        ),
                      ),
                      child: Text(
                        type,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.bold : FontWeight.w500,
                          color: selected
                              ? const Color(0xFF2DD4BF)
                              : AppTheme.text(context),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              // Duration Indicator
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Leave Duration',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2DD4BF).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: const Color(0xFF2DD4BF).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      '$dayCount ${dayCount == 1 ? 'Day' : 'Days'}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2DD4BF),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Dates Row
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Start Date',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary(context),
                          ),
                        ),
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: () => _pickDate(isStart: true),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            decoration: BoxDecoration(
                              color: AppTheme.surface(context),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.border(context)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.calendar_today_rounded, size: 16, color: Color(0xFF2DD4BF)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    dateFormat.format(_startDate),
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.text(context)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'End Date',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary(context),
                          ),
                        ),
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: () => _pickDate(isStart: false),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            decoration: BoxDecoration(
                              color: AppTheme.surface(context),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.border(context)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.event_available_rounded, size: 16, color: Color(0xFF2DD4BF)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    dateFormat.format(_endDate),
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.text(context)),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Reason
              Row(
                children: [
                  Text(
                    'Reason / Explanation',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary(context),
                    ),
                  ),
                  const Text(
                    ' *',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.redAccent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _reasonController,
                maxLines: 3,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                style: TextStyle(fontSize: 13, color: AppTheme.text(context)),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Please enter a reason for the leave application.';
                  }
                  return null;
                },
                decoration: InputDecoration(
                  hintText: 'Required: provide details (e.g., medical reasons, family travel, doctor consultation)...',
                  hintStyle: TextStyle(fontSize: 12, color: AppTheme.textSecondary(context)),
                  filled: true,
                  fillColor: AppTheme.surface(context),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: AppTheme.border(context)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: AppTheme.border(context)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFF2DD4BF)),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              // Submit button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _isAuthenticating ? null : _submit,
                  icon: _isAuthenticating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : const Icon(Icons.fingerprint_rounded, size: 20),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2DD4BF),
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  label: Text(
                    _isAuthenticating
                        ? 'Verifying...'
                        : 'Verify & Submit Application',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
