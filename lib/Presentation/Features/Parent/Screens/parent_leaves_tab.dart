import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../../Theme/app_theme.dart';
import '../../../Widgets/app_snack_bar.dart';
import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import '../Widgets/apply_leave_dialog.dart';
import '../Widgets/child_switcher_bar.dart';

class ParentLeavesTab extends StatefulWidget {
  const ParentLeavesTab({super.key});

  @override
  State<ParentLeavesTab> createState() => _ParentLeavesTabState();
}

class _ParentLeavesTabState extends State<ParentLeavesTab> {
  String _selectedFilter = 'All';
  bool _isRefreshing = false;

  static const List<String> _filters = ['All', 'Pending', 'Approved', 'Rejected'];

  Future<void> _refreshLeaves() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      await context.read<ParentController>().refreshActiveChildLeaves();
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  Future<void> _confirmCancelLeave(
    BuildContext context,
    LeaveRequest leave,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.card(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Cancel Leave Application?',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppTheme.text(ctx),
          ),
        ),
        content: Text(
          'Are you sure you want to withdraw this ${leave.leaveType} request?',
          style: TextStyle(
            fontSize: 13,
            color: AppTheme.textSecondary(ctx),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Withdraw Request'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final ok = await context.read<ParentController>().cancelLeaveRequest(leave.id);
    if (!context.mounted) return;
    if (ok) {
      AppSnackBar.showSuccess(
        context,
        'Leave application cancelled.',
        icon: Icons.check_circle_outline_rounded,
      );
    } else {
      AppSnackBar.showError(
        context,
        'Could not cancel leave right now. Please try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ParentController>();
    final child = controller.activeChild;
    final allLeaves = controller.activeChildLeaveRequests;

    final pendingCount =
        allLeaves.where((l) => l.status == LeaveStatus.pending).length;
    final approvedCount =
        allLeaves.where((l) => l.status == LeaveStatus.approved).length;
    final rejectedCount =
        allLeaves.where((l) => l.status == LeaveStatus.rejected).length;

    final filteredLeaves = allLeaves.where((leave) {
      if (_selectedFilter == 'Pending') {
        return leave.status == LeaveStatus.pending;
      }
      if (_selectedFilter == 'Approved') {
        return leave.status == LeaveStatus.approved;
      }
      if (_selectedFilter == 'Rejected') {
        return leave.status == LeaveStatus.rejected;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Student Leave',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.text(context),
              ),
            ),
            Text(
              '${child.name} • Roll ${child.rollNumber}',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.textSecondary(context),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Leave History',
            onPressed: _isRefreshing ? null : _refreshLeaves,
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF2DD4BF),
                    ),
                  )
                : Icon(
                    Icons.refresh_rounded,
                    color: AppTheme.textSecondary(context),
                  ),
          ),
        ],
      ),
      body: Column(
        children: [
          const ChildSwitcherBar(),
          Expanded(
            child: RefreshIndicator(
              color: const Color(0xFF2DD4BF),
              onRefresh: _refreshLeaves,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                children: [
                  _buildApplyHeroCard(
                    context,
                    child: child,
                    totalLeaves: allLeaves.length,
                  ),
                  const SizedBox(height: 14),
                  _buildSummaryRow(
                    context,
                    pendingCount: pendingCount,
                    approvedCount: approvedCount,
                    rejectedCount: rejectedCount,
                  ),
                  const SizedBox(height: 18),
                  _buildHistoryHeader(
                    context,
                    totalCount: allLeaves.length,
                    pendingCount: pendingCount,
                    approvedCount: approvedCount,
                    rejectedCount: rejectedCount,
                  ),
                  const SizedBox(height: 12),
                  if (filteredLeaves.isEmpty)
                    _buildEmptyState(context, child)
                  else
                    for (final leave in filteredLeaves)
                      _buildLeaveCard(context, leave),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildApplyHeroCard(
    BuildContext context, {
    required ChildProfile child,
    required int totalLeaves,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final firstName = child.name.split(' ').first;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF2DD4BF).withValues(alpha: isDark ? 0.35 : 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF2DD4BF).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.edit_calendar_rounded,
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
                      'New Leave Application',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.text(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      totalLeaves == 0
                          ? 'Submit verified leave for $firstName'
                          : 'Apply for $firstName • $totalLeaves previous ${totalLeaves == 1 ? 'record' : 'records'} below',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: () async {
                HapticFeedback.lightImpact();
                final submitted = await ApplyLeaveBottomSheet.show(context);
                if (submitted == true && mounted) {
                  setState(() => _selectedFilter = 'All');
                }
              },
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text(
                'Apply New Leave',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2DD4BF),
                foregroundColor: Colors.black,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(
    BuildContext context, {
    required int pendingCount,
    required int approvedCount,
    required int rejectedCount,
  }) {
    Widget statTile(String filterKey, String label, int count, Color color) {
      final isActive = _selectedFilter == filterKey;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() {
              _selectedFilter = isActive ? 'All' : filterKey;
            });
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            decoration: BoxDecoration(
              color: isActive
                  ? color.withValues(alpha: 0.14)
                  : AppTheme.card(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isActive ? color : AppTheme.border(context),
              ),
            ),
            child: Column(
              children: [
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isActive
                        ? AppTheme.text(context)
                        : AppTheme.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        statTile('Pending', 'Pending', pendingCount, const Color(0xFFFBBF24)),
        const SizedBox(width: 10),
        statTile('Approved', 'Approved', approvedCount, const Color(0xFF2DD4BF)),
        const SizedBox(width: 10),
        statTile('Rejected', 'Rejected', rejectedCount, const Color(0xFFEF4444)),
      ],
    );
  }

  Widget _buildHistoryHeader(
    BuildContext context, {
    required int totalCount,
    required int pendingCount,
    required int approvedCount,
    required int rejectedCount,
  }) {
    int countFor(String filter) {
      switch (filter) {
        case 'Pending':
          return pendingCount;
        case 'Approved':
          return approvedCount;
        case 'Rejected':
          return rejectedCount;
        default:
          return totalCount;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Applied & Past Leaves',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppTheme.text(context),
              ),
            ),
            Text(
              '$totalCount total',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: _filters.map((filter) {
              final isSelected = _selectedFilter == filter;
              final count = countFor(filter);
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('$filter ($count)'),
                  selected: isSelected,
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedFilter = filter);
                  },
                  selectedColor: const Color(0xFF2DD4BF),
                  backgroundColor: AppTheme.surface(context),
                  side: BorderSide(
                    color: isSelected
                        ? const Color(0xFF2DD4BF)
                        : AppTheme.border(context),
                  ),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected
                        ? Colors.black
                        : AppTheme.textSecondary(context),
                  ),
                  showCheckmark: false,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context, ChildProfile child) {
    final firstName = child.name.split(' ').first;
    final isFiltered = _selectedFilter != 'All';

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border(context)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.assignment_outlined,
            size: 44,
            color: AppTheme.textSecondary(context),
          ),
          const SizedBox(height: 12),
          Text(
            isFiltered
                ? 'No $_selectedFilter leave applications'
                : 'No leave history for $firstName yet',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.text(context),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            isFiltered
                ? 'Switch filters to inspect past or pending applications.'
                : 'Any leaves applied for $firstName will appear here with approval status.',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary(context),
            ),
            textAlign: TextAlign.center,
          ),
          if (isFiltered) ...[
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => setState(() => _selectedFilter = 'All'),
              child: const Text(
                'Show All Leaves',
                style: TextStyle(
                  color: Color(0xFF2DD4BF),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  IconData _categoryIcon(String leaveType) {
    final lower = leaveType.toLowerCase();
    if (lower.contains('medical') || lower.contains('fever')) {
      return Icons.local_hospital_rounded;
    }
    if (lower.contains('academic') ||
        lower.contains('on-duty') ||
        lower.contains('workshop')) {
      return Icons.school_rounded;
    }
    if (lower.contains('family') || lower.contains('function')) {
      return Icons.family_restroom_rounded;
    }
    if (lower.contains('emergency')) {
      return Icons.warning_amber_rounded;
    }
    return Icons.event_note_rounded;
  }

  String _timeBucketLabel(LeaveRequest leave) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(
      leave.startDate.year,
      leave.startDate.month,
      leave.startDate.day,
    );
    final end = DateTime(
      leave.endDate.year,
      leave.endDate.month,
      leave.endDate.day,
    );
    if (end.isBefore(today)) return 'Past';
    if (!start.isAfter(today) && !end.isBefore(today)) return 'Ongoing';
    return 'Upcoming';
  }

  Widget _buildLeaveCard(BuildContext context, LeaveRequest leave) {
    final dateFormat = DateFormat('dd MMM yyyy');
    final appliedText = dateFormat.format(leave.appliedAt);
    final startOnly = DateTime(
      leave.startDate.year,
      leave.startDate.month,
      leave.startDate.day,
    );
    final endOnly = DateTime(
      leave.endDate.year,
      leave.endDate.month,
      leave.endDate.day,
    );
    final durationDays = endOnly.difference(startOnly).inDays + 1;
    final dateLabel = startOnly == endOnly
        ? dateFormat.format(leave.startDate)
        : '${dateFormat.format(leave.startDate)} → ${dateFormat.format(leave.endDate)}';
    final timelineLabel = _timeBucketLabel(leave);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: leave.statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  _categoryIcon(leave.leaveType),
                  size: 18,
                  color: leave.statusColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      leave.leaveType,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.text(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Applied $appliedText • $timelineLabel',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.textSecondary(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: leave.statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: leave.statusColor.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  leave.statusLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: leave.statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.date_range_rounded,
                size: 15,
                color: Color(0xFF2DD4BF),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  dateLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.text(context),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.surface(context),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.border(context)),
                ),
                child: Text(
                  '$durationDays ${durationDays == 1 ? 'Day' : 'Days'}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.surface(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              leave.reason,
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary(context),
                height: 1.35,
              ),
            ),
          ),
          if (leave.approvedBy != null ||
              (leave.reviewRemarks != null &&
                  leave.reviewRemarks!.trim().isNotEmpty)) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: leave.statusColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: leave.statusColor.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.comment_rounded,
                    size: 14,
                    color: leave.statusColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (leave.approvedBy != null &&
                            leave.approvedBy!.trim().isNotEmpty) ...[
                          Text(
                            'Reviewed by ${leave.approvedBy}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.text(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                        ],
                        if (leave.reviewRemarks != null &&
                            leave.reviewRemarks!.trim().isNotEmpty)
                          Text(
                            leave.reviewRemarks!,
                            style: TextStyle(
                              fontSize: 11,
                              color: AppTheme.textSecondary(context),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (leave.status == LeaveStatus.pending) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _confirmCancelLeave(context, leave),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: Color(0xFFEF4444),
                ),
                label: const Text(
                  'Cancel Request',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFEF4444),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
