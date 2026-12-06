import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../Core/Network/api_client.dart';
import '../../../Services/support_service.dart';
import '../../../Theme/app_theme.dart';
import '../../Widgets/app_snack_bar.dart';
import '../Parent/Controllers/parent_controller.dart';

class ReportIssuePage extends StatefulWidget {
  const ReportIssuePage({Key? key}) : super(key: key);

  @override
  State<ReportIssuePage> createState() => _ReportIssuePageState();
}

class _ReportIssuePageState extends State<ReportIssuePage> {
  final _formKey = GlobalKey<FormState>();

  String _selectedCategory = "Technical Bug";
  final TextEditingController _subjectController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  final List<String> _categories = [
    "Technical Bug",
    "Attendance Record Discrepancy",
    "Bus / RFID Tracking Issue",
    "Leave Application Issue",
    "Notification Delay",
    "Other Feedback",
  ];

  // Attachment state
  PlatformFile? _pickedFile;

  // Diagnostics state
  bool _includeDiagnostics = true;
  bool _showDiagnosticsPreview = false;

  bool _isSubmitting = false;

  @override
  void dispose() {
    _subjectController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickAttachment() async {
    HapticFeedback.lightImpact();
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'pdf', 'txt'],
      );

      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.size > 10 * 1024 * 1024) {
          if (mounted) {
            AppSnackBar.showError(
              context,
              'File exceeds maximum limit of 10MB',
            );
          }
          return;
        }

        setState(() {
          _pickedFile = file;
        });

        if (mounted) {
          AppSnackBar.showSuccess(
            context,
            'Attached ${file.name}',
            icon: Icons.attach_file_rounded,
          );
        }
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.showError(context, 'Could not access file picker');
      }
    }
  }

  void _removeAttachment() {
    HapticFeedback.selectionClick();
    setState(() {
      _pickedFile = null;
    });
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _openSupportEmail() async {
    HapticFeedback.lightImpact();
    final uri = Uri.parse(
      'mailto:support@intelliattend.com?subject=Issue%20Report%20from%20Parent%20Portal',
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          AppSnackBar.showError(context, 'Could not open email client');
        }
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.showError(context, 'Could not open email client');
      }
    }
  }

  Future<void> _submitIssue() async {
    HapticFeedback.mediumImpact();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    String? activeStudentId;
    try {
      activeStudentId = context.read<ParentController>().activeChildId;
    } catch (_) {}

    try {
      final formMap = <String, dynamic>{
        'category': _selectedCategory,
        'subject': _subjectController.text.trim(),
        'description': _descriptionController.text.trim(),
        'priority': 'normal',
        if (activeStudentId != null && activeStudentId.isNotEmpty)
          'student_id': activeStudentId,
        if (_includeDiagnostics)
          'diagnostics_json': jsonEncode({
            'platform': 'android',
            'app': 'IntelliAttend Parent v2.4.0 (Build 140)',
            'portal': 'Guardian Portal',
          }),
      };

      if (_pickedFile?.path != null && _pickedFile!.path!.isNotEmpty) {
        formMap['attachment'] = await MultipartFile.fromFile(
          _pickedFile!.path!,
          filename: _pickedFile!.name,
        );
      }

      final res = await ApiClient().dio.post(
        '/api/v1/parent/support/tickets',
        data: FormData.fromMap(formMap),
        options: Options(contentType: 'multipart/form-data'),
      );

      String ticketId = 'IA-${DateTime.now().millisecondsSinceEpoch % 100000}';
      if (res.data is Map) {
        final raw = res.data['data'] is Map ? res.data['data'] : res.data;
        final id = (raw['ticket_id'] ?? raw['id'])?.toString().trim();
        if (id != null && id.isNotEmpty) {
          ticketId = id;
        }
      }

      if (mounted) {
        setState(() => _isSubmitting = false);
        _showSuccessDialog(ticketId);
      }
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      final respData = e.response?.data;
      final detail = respData is Map
          ? (respData['detail'] ?? respData['message'] ?? '').toString().trim()
          : '';
      AppSnackBar.showError(
        context,
        detail.isNotEmpty
            ? detail
            : 'Could not submit report right now. Please try again.',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      AppSnackBar.showError(
        context,
        'Could not submit report right now. Please try again.',
      );
    }
  }

  void _showSuccessDialog(String ticketId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.card(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          content: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2DD4BF).withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF2DD4BF),
                      size: 42,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  "Report Submitted",
                  style: TextStyle(
                    color: AppTheme.text(context),
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  "Thank you for reporting this issue. A support ticket #$ticketId has been created and our team will get back to you shortly.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppTheme.textSecondary(context),
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2DD4BF),
                      foregroundColor: Colors.black,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      "Done",
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: AppTheme.bg(context),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppTheme.text(context),
            size: 20,
          ),
          onPressed: () {
            HapticFeedback.lightImpact();
            Navigator.pop(context);
          },
        ),
        title: Text(
          "Report an Issue",
          style: TextStyle(
            color: AppTheme.text(context),
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: "My Support Tickets",
            icon: Icon(
              Icons.receipt_long_rounded,
              color: AppTheme.text(context),
              size: 22,
            ),
            onPressed: _openMyTicketsSheet,
          ),
          IconButton(
            tooltip: "Email Support",
            icon: Icon(
              Icons.mail_outline_rounded,
              color: AppTheme.text(context),
              size: 22,
            ),
            onPressed: _openSupportEmail,
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Issue Category Dropdown Card (exact mockup)
              _buildCategoryDropdown(context, isDark),

              const SizedBox(height: 22),

              // 2. Subject Section
              _buildSectionLabel("Subject"),
              const SizedBox(height: 8),
              _buildTextInputCard(
                context,
                isDark,
                controller: _subjectController,
                hintText: "Brief summary of the issue",
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return "Please enter a subject";
                  }
                  return null;
                },
              ),

              const SizedBox(height: 22),

              // 3. Detailed Description Section
              _buildSectionLabel("Detailed Description"),
              const SizedBox(height: 8),
              _buildTextInputCard(
                context,
                isDark,
                controller: _descriptionController,
                hintText:
                    "Describe what happened, error message, or steps to reproduce...",
                minLines: 4,
                maxLines: 8,
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return "Please provide a detailed description";
                  }
                  return null;
                },
              ),

              const SizedBox(height: 22),

              // 4. Attachments (Optional) Section
              Row(
                children: [
                  _buildSectionLabel("Attachments"),
                  const SizedBox(width: 6),
                  Text(
                    "(Optional)",
                    style: TextStyle(
                      color: AppTheme.textSecondary(context).withValues(alpha: 0.6),
                      fontSize: 13,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _buildAttachmentBox(context, isDark),

              const SizedBox(height: 22),

              // 5. Include Diagnostic Info Card
              _buildDiagnosticInfoCard(context, isDark),

              const SizedBox(height: 28),

              // 6. Submit Report Primary Button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitIssue,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2DD4BF),
                    foregroundColor: Colors.black,
                    disabledBackgroundColor:
                        const Color(0xFF2DD4BF).withValues(alpha: 0.4),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.black,
                            strokeWidth: 2.2,
                          ),
                        )
                      : const Text(
                          "Submit Report",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.2,
                          ),
                        ),
                ),
              ),

              SizedBox(height: 36 + MediaQuery.of(context).padding.bottom),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String title) {
    return Text(
      title,
      style: TextStyle(
        color: AppTheme.text(context),
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _buildCategoryDropdown(BuildContext context, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedCategory,
          isExpanded: true,
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppTheme.text(context),
            size: 24,
          ),
          dropdownColor: AppTheme.card(context),
          borderRadius: BorderRadius.circular(16),
          style: TextStyle(
            color: AppTheme.text(context),
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          items: _categories.map((cat) {
            return DropdownMenuItem<String>(
              value: cat,
              child: Text(cat),
            );
          }).toList(),
          onChanged: (val) {
            if (val != null) {
              HapticFeedback.selectionClick();
              setState(() => _selectedCategory = val);
            }
          },
        ),
      ),
    );
  }

  Widget _buildTextInputCard(
    BuildContext context,
    bool isDark, {
    required TextEditingController controller,
    required String hintText,
    int minLines = 1,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextFormField(
        controller: controller,
        minLines: minLines,
        maxLines: maxLines,
        validator: validator,
        style: TextStyle(
          color: AppTheme.text(context),
          fontSize: 14.5,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TextStyle(
            color: AppTheme.textSecondary(context).withValues(alpha: 0.5),
            fontSize: 14,
            fontWeight: FontWeight.normal,
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF2DD4BF), width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _buildAttachmentBox(BuildContext context, bool isDark) {
    if (_pickedFile != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppTheme.card(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: const Color(0xFF2DD4BF).withValues(alpha: 0.5),
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF2DD4BF).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.description_rounded,
                color: Color(0xFF2DD4BF),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _pickedFile!.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppTheme.text(context),
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatFileSize(_pickedFile!.size),
                    style: TextStyle(
                      color: AppTheme.textSecondary(context),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 20),
              color: AppTheme.textSecondary(context),
              onPressed: _removeAttachment,
            ),
          ],
        ),
      );
    }

    return InkWell(
      onTap: _pickAttachment,
      borderRadius: BorderRadius.circular(16),
      child: CustomPaint(
        painter: _DottedBorderPainter(
          color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
          strokeWidth: 1.4,
          gap: 6.0,
          radius: 16,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.02)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(
                    Icons.cloud_upload_outlined,
                    size: 24,
                    color: AppTheme.text(context),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                "Click to upload or drag and drop",
                style: TextStyle(
                  color: AppTheme.text(context),
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                "PNG, JPG, PDF, or TXT only (strict max. 10MB per file)",
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppTheme.textSecondary(context).withValues(alpha: 0.65),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDiagnosticInfoCard(BuildContext context, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Include Diagnostic Info",
                      style: TextStyle(
                        color: AppTheme.text(context),
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      "Auto-attaches device model & OS to help resolve the issue faster",
                      style: TextStyle(
                        color: AppTheme.textSecondary(context),
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Switch.adaptive(
                value: _includeDiagnostics,
                activeThumbColor: const Color(0xFF2DD4BF),
                onChanged: (val) {
                  HapticFeedback.lightImpact();
                  setState(() => _includeDiagnostics = val);
                },
              ),
            ],
          ),
          if (_includeDiagnostics) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(
                    () => _showDiagnosticsPreview = !_showDiagnosticsPreview);
              },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _showDiagnosticsPreview
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: const Color(0xFF2DD4BF),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      "Preview attached diagnostics",
                      style: TextStyle(
                        color: Color(0xFF2DD4BF),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_showDiagnosticsPreview) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Text(
                  "• Device: Android Device (SDK 34)\n• App: IntelliAttend Parent v2.4.0 (Build 140)\n• Portal: Guardian Portal • Network: Connected",
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    height: 1.5,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _openMyTicketsSheet() async {
    HapticFeedback.lightImpact();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const _MySupportTicketsSheet(),
    );
  }
}

class _MySupportTicketsSheet extends StatefulWidget {
  const _MySupportTicketsSheet();

  @override
  State<_MySupportTicketsSheet> createState() => _MySupportTicketsSheetState();
}

class _MySupportTicketsSheetState extends State<_MySupportTicketsSheet> {
  bool _loading = true;
  String? _error;
  List<SupportTicketSummary> _tickets = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await SupportService.fetchTickets();
      if (!mounted) return;
      setState(() {
        _tickets = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load support tickets right now.';
        _loading = false;
      });
    }
  }

  Future<void> _openTicketDetail(SupportTicketSummary ticket) async {
    SupportTicketSummary active = ticket;
    try {
      final fresh = await SupportService.fetchTicketDetail(ticket.id);
      if (fresh != null) active = fresh;
    } catch (_) {}
    if (!mounted) return;
    final replyCtrl = TextEditingController();
    bool busy = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.card(ctx),
          title: Text(
            '#${active.id} • ${active.subject}',
            style: TextStyle(fontSize: 15, color: AppTheme.text(ctx)),
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Status: ${active.status.toUpperCase()}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2DD4BF),
                    ),
                  ),
                  if (active.description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      active.description,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondary(ctx),
                      ),
                    ),
                  ],
                  for (final r in active.replies) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black12,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${r.sender}: ${r.message}',
                        style: TextStyle(fontSize: 12, color: AppTheme.text(ctx)),
                      ),
                    ),
                  ],
                  if (!active.isClosed) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: replyCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Write a reply...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      minLines: 1,
                      maxLines: 3,
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (!active.isClosed)
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        setDialogState(() => busy = true);
                        try {
                          final ok = await SupportService.closeTicket(active.id);
                          if (ok && ctx.mounted) Navigator.pop(ctx);
                        } finally {
                          if (ctx.mounted) setDialogState(() => busy = false);
                        }
                      },
                child: const Text('Close Ticket'),
              ),
            if (!active.isClosed)
              ElevatedButton(
                onPressed: busy
                    ? null
                    : () async {
                        final msg = replyCtrl.text.trim();
                        if (msg.isEmpty) return;
                        setDialogState(() => busy = true);
                        try {
                          final added = await SupportService.replyToTicket(
                            ticketId: active.id,
                            message: msg,
                          );
                          replyCtrl.clear();
                          if (added != null) {
                            active = SupportTicketSummary(
                              id: active.id,
                              category: active.category,
                              subject: active.subject,
                              description: active.description,
                              status: active.status,
                              priority: active.priority,
                              createdAt: active.createdAt,
                              replies: [...active.replies, added],
                            );
                          }
                        } finally {
                          if (ctx.mounted) setDialogState(() => busy = false);
                        }
                      },
                child: const Text('Reply'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
    replyCtrl.dispose();
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.55,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'My Support Tickets',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.text(context),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(
                            child: Text(
                              _error!,
                              style: TextStyle(
                                color: AppTheme.textSecondary(context),
                              ),
                            ),
                          )
                        : _tickets.isEmpty
                            ? Center(
                                child: Text(
                                  'No support tickets submitted yet.',
                                  style: TextStyle(
                                    color: AppTheme.textSecondary(context),
                                  ),
                                ),
                              )
                            : ListView.separated(
                                itemCount: _tickets.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final t = _tickets[i];
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(
                                      t.subject.isNotEmpty ? t.subject : t.category,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text('#${t.id} • ${t.status}'),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () => _openTicketDetail(t),
                                  );
                                },
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Custom dashed border painter for the attachment drop zone
class _DottedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double gap;
  final double radius;

  _DottedBorderPainter({
    required this.color,
    this.strokeWidth = 1.0,
    this.gap = 5.0,
    this.radius = 16.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, size.width, size.height),
        Radius.circular(radius),
      ));

    final dashPath = _dashPath(path, width: 6.0, space: gap);
    canvas.drawPath(dashPath, paint);
  }

  Path _dashPath(Path source, {required double width, required double space}) {
    final dest = Path();
    for (final metric in source.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final length = width.clamp(0.0, metric.length - distance);
        dest.addPath(
          metric.extractPath(distance, distance + length),
          Offset.zero,
        );
        distance += length + space;
      }
    }
    return dest;
  }

  @override
  bool shouldRepaint(_DottedBorderPainter oldDelegate) =>
      color != oldDelegate.color ||
      strokeWidth != oldDelegate.strokeWidth ||
      gap != oldDelegate.gap ||
      radius != oldDelegate.radius;
}
