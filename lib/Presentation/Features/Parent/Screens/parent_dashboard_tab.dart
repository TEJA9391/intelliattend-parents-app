import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../../../../Services/report_card_pdf_service.dart';
import '../../../../Theme/app_theme.dart';
import '../../../Widgets/app_snack_bar.dart';
import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import '../Widgets/child_switcher_bar.dart';
import '../Widgets/offline_banner.dart';
import '../Widgets/student_academic_card.dart';
import '../Widgets/zomato_bus_tracking_card.dart';
import '../Widgets/attendance_gauge_card.dart';
import '../Widgets/guardian_portal_sheet.dart';
import '../Widgets/school_report_card_sheet.dart';
import 'parent_leaves_tab.dart';
import 'parent_notifications_screen.dart';

class ParentDashboardTab extends StatefulWidget {
  final void Function(int index, [int subTab]) onTabChange;

  const ParentDashboardTab({
    super.key,
    required this.onTabChange,
  });

  @override
  State<ParentDashboardTab> createState() => _ParentDashboardTabState();
}

class _ParentDashboardTabState extends State<ParentDashboardTab> {
  static const double _kRefreshThreshold = 80.0;
  final ValueNotifier<double> _dragProgress = ValueNotifier<double>(0.0);
  final ValueNotifier<bool> _isRefreshing = ValueNotifier<bool>(false);
  bool _hideLiveMapCard = false;
  String? _lastActiveTripKey;
  String? _autoSwitchedTripKey;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _isConnected = true;

  @override
  void initState() {
    super.initState();
    _checkConnectivity();
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      if (!mounted) return;
      setState(() {
        _isConnected = results.any((r) => r != ConnectivityResult.none);
      });
    });
  }

  Future<void> _checkConnectivity() async {
    final results = await Connectivity().checkConnectivity();
    if (!mounted) return;
    setState(() {
      _isConnected = results.any((r) => r != ConnectivityResult.none);
    });
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    _dragProgress.dispose();
    _isRefreshing.dispose();
    super.dispose();
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (_isRefreshing.value || notification.depth != 0) return false;

    if (notification is ScrollUpdateNotification) {
      final pixels = notification.metrics.pixels;
      if (pixels < 0) {
        final p = (pixels.abs() / _kRefreshThreshold).clamp(0.0, 1.0);
        if ((p - _dragProgress.value).abs() > 0.005) {
          _dragProgress.value = p;
        }
      } else if (_dragProgress.value > 0) {
        _dragProgress.value = 0.0;
      }
    } else if (notification is ScrollEndNotification) {
      if (_dragProgress.value >= 1.0) {
        _triggerRefresh();
      } else if (_dragProgress.value > 0) {
        _dragProgress.value = 0.0;
      }
    }
    return false;
  }

  Future<void> _triggerRefresh() async {
    _isRefreshing.value = true;
    _dragProgress.value = 0.0;
    await context.read<ParentController>().refreshData();
    await Future.delayed(const Duration(milliseconds: 700));
    if (mounted) _isRefreshing.value = false;
  }

  String _getTimeGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning,';
    if (hour < 17) return 'Good Afternoon,';
    return 'Good Evening,';
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final controller = context.watch<ParentController>();
    final child = controller.activeChild;
    final subjects = controller.subjects;

    const paleGreenBar = Color(0xFFA3E635); // Pale green / Lime
    final topPadding = MediaQuery.paddingOf(context).top;
    final headerHeight = topPadding + 68.0;

    return Stack(
      children: [
        // Scrollable Body with Scroll Notification Listener
        NotificationListener<ScrollNotification>(
          onNotification: _handleScrollNotification,
          child: ListView(
            cacheExtent: 600,
            padding: EdgeInsets.only(top: headerHeight + 8, bottom: 100),
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            children: [
              OfflineBanner(isOffline: !_isConnected),

              // 1. Child Switcher (Multi-child toggle)
              const ChildSwitcherBar(),

              // 2. Enrolled Student Card (Normal Time) OR Zomato-style Live Map (When on Bus via RFID Tap)
              Builder(
                builder: (context) {
                  // Bus started for another child: switch to that child so
                  // the live map shows on open/resume (once per trip).
                  final busChildId = controller.onBusChildId;
                  if (busChildId != null &&
                      busChildId != controller.activeChildId) {
                    final key =
                        '${busChildId}_${controller.childTransit(busChildId)?.tripId ?? ''}';
                    if (_autoSwitchedTripKey != key) {
                      _autoSwitchedTripKey = key;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) controller.switchChild(busChildId);
                      });
                    }
                  }
                  final activeTransit = controller.activeChildTransit;
                  final isOnBus =
                      controller.isChildOnBus && activeTransit != null;
                  final tripKey = isOnBus
                      ? '${child.id}_${activeTransit.tripId ?? ''}'
                      : null;
                  if (!isOnBus) {
                    _hideLiveMapCard = false;
                    _lastActiveTripKey = null;
                  } else if (_lastActiveTripKey != tripKey) {
                    _lastActiveTripKey = tripKey;
                    _hideLiveMapCard = false;
                  }
                  // Never show the live map when the server is offline — only
                  // the enrolled-student card is shown in that case.
                  final showLiveMap = isOnBus && !_hideLiveMapCard && _isConnected;

                  return RepaintBoundary(
                    child: AnimatedCrossFade(
                      duration: const Duration(milliseconds: 320),
                      firstCurve: Curves.easeOutCubic,
                      secondCurve: Curves.easeInCubic,
                      crossFadeState: showLiveMap
                          ? CrossFadeState.showSecond
                          : CrossFadeState.showFirst,
                      firstChild: StudentAcademicCard(
                        child: child,
                        transit: activeTransit,
                        onSingleTapWhenOnBus: () {
                          HapticFeedback.selectionClick();
                          setState(() => _hideLiveMapCard = false);
                        },
                        onRfidBusTap: () {
                          unawaited(controller.fetchChildTransit(child.id));
                          if (controller.isChildIdOnBus(child.id)) {
                            setState(() => _hideLiveMapCard = false);
                          } else {
                            _showBusOfflineSheet(
                              context,
                              child,
                              controller,
                            );
                          }
                        },
                      ),
                      secondChild: activeTransit != null
                          ? ZomatoBusTrackingCard(
                              child: child,
                              transit: activeTransit,
                              onDoubleTapExitMap: () {
                                HapticFeedback.lightImpact();
                                setState(() => _hideLiveMapCard = true);
                              },
                              onDeboardTap: () {
                                final active = controller.activeChildTransit;
                                if (active != null &&
                                    active.isServerStream &&
                                    !active.isReached) {
                                  unawaited(
                                      controller.fetchChildTransit(child.id));
                                  return;
                                }
                                controller.tapRfidDeboardBus(child.id);
                              },
                            )
                          : const SizedBox.shrink(),
                    ),
                  );
                },
              ),

              // 3. Quick Action Buttons (Academic Essentials)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    _buildQuickAction(
                      context,
                      icon: Icons.note_add_rounded,
                      label: 'Apply Leave',
                      color: const Color(0xFF2DD4BF),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        final ctrl = context.read<ParentController>();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ChangeNotifierProvider.value(
                              value: ctrl,
                              child: const ParentLeavesTab(),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(width: 8),
                    _buildQuickAction(
                      context,
                      icon: Icons.calendar_today_rounded,
                      label: 'Timetable',
                      color: const Color(0xFF2DD4BF),
                      onTap: () =>
                          _showTimetableSheet(context, child, controller),
                    ),
                    const SizedBox(width: 8),
                    _buildQuickAction(
                      context,
                      icon: Icons.workspace_premium_rounded,
                      label: 'Report Card',
                      color: const Color(0xFF2DD4BF),
                      onTap: () => SchoolReportCardSheet.show(
                        context,
                        child,
                        controller,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildQuickAction(
                      context,
                      icon: Icons.menu_book_rounded,
                      label: 'Homeworks',
                      color: const Color(0xFF2DD4BF),
                      onTap: () =>
                          _showHomeworksSheet(context, child, controller),
                    ),
                  ],
                ),
              ),

              // 4. Cumulative Attendance Gauge
              RepaintBoundary(
                child: AttendanceGaugeCard(
                  child: child,
                  subjects: subjects,
                  onDetailsTap: () => widget.onTabChange(1),
                ),
              ),

              const SizedBox(height: 16),
            ],
          ),
        ),

        // Fixed Top Header (Old header layout: left logo ring, name on top, good morning below, right notifications)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: RepaintBoundary(
            child: Container(
              height: headerHeight,
              padding: EdgeInsets.only(
                top: topPadding + 6,
                left: 16,
                right: 16,
                bottom: 8,
              ),
              decoration: BoxDecoration(
                color: AppTheme.bg(context),
                border: Border(
                  bottom: BorderSide(
                    color: AppTheme.border(context),
                    width: 0.8,
                  ),
                ),
              ),
              child: Row(
                children: [
                  // Left IntelliAttend logo & parent name (tappable to open Guardian Portal Sheet)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => GuardianPortalSheet.show(
                        context,
                        onNavigateToProfile: () => widget.onTabChange(4),
                      ),
                      child: Row(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                height: 42,
                                width: 42,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.15)
                                        : const Color(0xFFE2E8F0),
                                    width: 2,
                                  ),
                                  image: const DecorationImage(
                                    image: AssetImage(
                                        'assets/images/logo_square.png'),
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Container(
                                  height: 12,
                                  width: 12,
                                  decoration: BoxDecoration(
                                    color: const Color(
                                        0xFFA3E635), // Pale green online dot
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AppTheme.bg(context),
                                      width: 2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFFA3E635)
                                            .withValues(alpha: 0.5),
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 12),

                          // Greeting on top, Name of parent below
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  _getTimeGreeting(),
                                  style: GoogleFonts.inter(
                                    color: isDark
                                        ? const Color(0xFF71717A)
                                        : const Color(0xFF64748B),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  controller.parentName.trim().isNotEmpty
                                      ? controller.parentName
                                      : 'Parent Portal',
                                  style: GoogleFonts.inter(
                                    color: AppTheme.text(context),
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.bold,
                                    height: 1.15,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Right notifications button - Opens dedicated Campus Notifications from Faculty & Authorities
                  GestureDetector(
                    onTap: () {
                      final parentCtrl =
                          Provider.of<ParentController>(context, listen: false);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ChangeNotifierProvider.value(
                            value: parentCtrl,
                            child: const ParentNotificationsScreen(),
                          ),
                        ),
                      );
                    },
                    child: Container(
                      height: 40,
                      width: 40,
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : const Color(0xFFF1F5F9),
                        shape: BoxShape.circle,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Icon(
                            Icons.notifications_none_rounded,
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF64748B),
                            size: 22,
                          ),
                          Consumer<ParentController>(
                            builder: (context, ctrl, _) {
                              final unread = ctrl.unreadNotificationsCount;
                              if (unread == 0) return const SizedBox.shrink();
                              return Positioned(
                                top: 6,
                                right: 6,
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  constraints: const BoxConstraints(
                                      minWidth: 14, minHeight: 14),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFEF4444),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: Text(
                                      unread > 9 ? '9+' : '$unread',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 8,
                                        fontWeight: FontWeight.bold,
                                        height: 1.0,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Pale green refresh progress sweep right under the header (isolated rebuilds)
        Positioned(
          top: headerHeight - 1,
          left: 0,
          right: 0,
          child: ValueListenableBuilder<bool>(
            valueListenable: _isRefreshing,
            builder: (context, refreshing, _) {
              return ValueListenableBuilder<double>(
                valueListenable: _dragProgress,
                builder: (context, progress, _) {
                  final showBar = progress > 0 || refreshing;
                  return AnimatedOpacity(
                    opacity: showBar ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 150),
                    child: SizedBox(
                      height: showBar ? 3.0 : 0.0,
                      child: LinearProgressIndicator(
                        value: refreshing ? null : progress,
                        backgroundColor: paleGreenBar.withValues(alpha: 0.2),
                        valueColor:
                            const AlwaysStoppedAnimation<Color>(paleGreenBar),
                        minHeight: 3,
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildQuickAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
          decoration: BoxDecoration(
            color: AppTheme.card(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.border(context)),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.text(context),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showBusOfflineSheet(
    BuildContext context,
    ChildProfile child,
    ParentController controller,
  ) {
    HapticFeedback.lightImpact();
    final transit = controller.childTransit(child.id);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasBusMeta = transit != null &&
        transit.isServerStream &&
        transit.busNumber.isNotEmpty;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.border(ctx),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (isDark ? Colors.white : const Color(0xFF0F172A))
                          .withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.directions_bus_rounded,
                      color: AppTheme.textSecondary(ctx),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bus Tracking Offline',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.text(ctx),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hasBusMeta
                              ? '${transit.busNumber} • Not on active trip'
                              : '${child.name} has not tapped on a bus yet',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary(ctx),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.border(ctx).withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'OFFLINE',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary(ctx),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surface(ctx),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.border(ctx)),
                ),
                child: Text(
                  'Live bus GPS & route map starts automatically once ${child.name}\'s RFID card is tapped on the Bus NFC device.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: AppTheme.textSecondary(ctx),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    unawaited(controller.fetchChildTransit(child.id));
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Check Live Bus Status'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTimetableSheet(
    BuildContext context,
    ChildProfile child,
    ParentController controller,
  ) {
    HapticFeedback.lightImpact();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final todayClasses = controller.todayClasses;

    // No fabricated timetable: only show server-provided schedule.
    final serverTimetable = controller.weeklyTimetableForChild(child.id);
    final weeklySchedule =
        serverTimetable ?? <String, List<PeriodAttendance>>{};
    final dayKeys = weeklySchedule.keys.toList();
    int selectedDayIdx = 0;

    Future<void> downloadTimetable(BuildContext sheetCtx) async {
      HapticFeedback.lightImpact();
      try {
        await ReportCardPdfService.downloadClassTimetablePdf(
          child: child,
          weeklySchedule: weeklySchedule,
          parentName: controller.parentName,
        );
        if (sheetCtx.mounted) {
          AppSnackBar.showSuccess(
            sheetCtx,
            'Timetable PDF saved',
            icon: Icons.table_chart_rounded,
          );
        }
      } catch (_) {
        if (sheetCtx.mounted) {
          AppSnackBar.showError(
            sheetCtx,
            'Failed to generate Timetable PDF',
          );
        }
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            // Guard against empty schedule (no server data) — show honest
            // empty state instead of crashing with a range error.
            if (dayKeys.isEmpty) {
              return Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.85,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surface(ctx),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: AppTheme.border(ctx),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Text('Timetable',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.text(ctx))),
                    const SizedBox(height: 12),
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Column(
                          children: [
                            Icon(Icons.calendar_today_outlined,
                                size: 40,
                                color: AppTheme.textSecondary(ctx)),
                            const SizedBox(height: 12),
                            Text('No timetable available',
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.text(ctx))),
                            const SizedBox(height: 6),
                            Text('Timetable will appear here once the school provides the schedule.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.textSecondary(ctx))),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
            final activeDayKey = dayKeys[selectedDayIdx];
            final currentClasses = weeklySchedule[activeDayKey] ?? [];

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.85,
              ),
              decoration: BoxDecoration(
                color: AppTheme.surface(ctx),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Drag Handle
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color:
                            isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Header Row with Title, Ward Info and Live/Routine Badge
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Class Timetable',
                              style: TextStyle(
                                color: AppTheme.text(ctx),
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "${child.name} • ${child.program} • ${child.semester}",
                              style: TextStyle(
                                color: AppTheme.textSecondary(ctx),
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Download Timetable (Table PDF)',
                        icon: const Icon(
                          Icons.download_rounded,
                          color: Color(0xFF2DD4BF),
                        ),
                        onPressed: () => downloadTimetable(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Horizontal Weekday Selector (Mon - Sat)
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: dayKeys.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (ctx, i) {
                        final isSel = selectedDayIdx == i;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setSheetState(() => selectedDayIdx = i);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? const Color(0xFF2DD4BF)
                                  : (isDark
                                      ? Colors.white.withValues(alpha: 0.06)
                                      : const Color(0xFFF1F5F9)),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSel
                                    ? const Color(0xFF2DD4BF)
                                    : (isDark
                                        ? Colors.white10
                                        : const Color(0xFFE2E8F0)),
                              ),
                            ),
                            child: Text(
                              dayKeys[i],
                              style: TextStyle(
                                color: isSel
                                    ? Colors.white
                                    : (isDark
                                        ? Colors.white70
                                        : const Color(0xFF475569)),
                                fontSize: 12,
                                fontWeight:
                                    isSel ? FontWeight.bold : FontWeight.w600,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 12),

                  // Timetable Periods List
                  Expanded(
                    child: currentClasses.isEmpty
                        ? Center(
                            child: Text(
                              'No scheduled classes for $activeDayKey',
                              style:
                                  TextStyle(color: AppTheme.textSecondary(ctx)),
                            ),
                          )
                        : ListView.separated(
                            physics: const BouncingScrollPhysics(),
                            itemCount: currentClasses.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (ctx, index) {
                              final cls = currentClasses[index];

                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppTheme.card(ctx),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white10
                                        : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // 1. Dedicated Period Box (Zero awkward text wrapping)
                                    Container(
                                      width: 58,
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 8, horizontal: 4),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? Colors.white
                                                .withValues(alpha: 0.05)
                                            : const Color(0xFFF0FDFA),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: isDark
                                              ? Colors.white10
                                              : const Color(0xFFCCFBF1),
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'PERIOD',
                                            style: TextStyle(
                                              fontSize: 8,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.8,
                                              color: isDark
                                                  ? const Color(0xFF5EEAD4)
                                                  : const Color(0xFF0D9488),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${index + 1}'.padLeft(2, '0'),
                                            style: TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.w900,
                                              color: isDark
                                                  ? const Color(0xFF2DD4BF)
                                                  : const Color(0xFF0F766E),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),

                                    // 2. Class Subject Details & Timing
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          // Top row: Subject Code Pill + Time
                                          Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF2DD4BF)
                                                      .withValues(alpha: 0.15),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  cls.subjectCode,
                                                  style: const TextStyle(
                                                    color: Color(0xFF2DD4BF),
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: 0.3,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Icon(Icons.schedule_rounded,
                                                  size: 12,
                                                  color: AppTheme.textSecondary(
                                                      ctx)),
                                              const SizedBox(width: 3),
                                              Expanded(
                                                child: Text(
                                                  '${cls.startTime} - ${cls.endTime}',
                                                  style: TextStyle(
                                                    color:
                                                        AppTheme.textSecondary(
                                                            ctx),
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),

                                          // Subject Title
                                          Text(
                                            cls.subjectName,
                                            style: TextStyle(
                                              color: AppTheme.text(ctx),
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13.5,
                                              height: 1.2,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 6),

                                          // Location & Faculty Info
                                          Row(
                                            children: [
                                              Icon(
                                                Icons.meeting_room_outlined,
                                                size: 12.5,
                                                color: isDark
                                                    ? Colors.white60
                                                    : const Color(0xFF64748B),
                                              ),
                                              const SizedBox(width: 3),
                                              Text(
                                                cls.room,
                                                style: TextStyle(
                                                  color: isDark
                                                      ? Colors.white70
                                                      : const Color(0xFF475569),
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Icon(
                                                Icons.person_outline_rounded,
                                                size: 12.5,
                                                color: isDark
                                                    ? Colors.white60
                                                    : const Color(0xFF64748B),
                                              ),
                                              const SizedBox(width: 3),
                                              Expanded(
                                                child: Text(
                                                  cls.facultyName,
                                                  style: TextStyle(
                                                    color: isDark
                                                        ? Colors.white70
                                                        : const Color(
                                                            0xFF475569),
                                                    fontSize: 11,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showHomeworksSheet(
    BuildContext context,
    ChildProfile child,
    ParentController controller,
  ) {
    HapticFeedback.lightImpact();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final serverHomeworks = controller.homeworksForChild(child.id);
    final List<Map<String, dynamic>> homeworks = (serverHomeworks != null &&
            serverHomeworks.isNotEmpty)
        ? serverHomeworks.map((raw) {
            final statusType =
                (raw['status_type'] ?? 'pending').toString().toLowerCase();
            final (Color statusColor, IconData statusIcon) =
                switch (statusType) {
              'checked' => (const Color(0xFF10B981), Icons.task_alt_rounded),
              'in_progress' => (
                  const Color(0xFF3B82F6),
                  Icons.pending_actions_rounded,
                ),
              _ => (
                  const Color(0xFFF59E0B),
                  Icons.assignment_late_rounded,
                ),
            };
            return <String, dynamic>{
              'title': (raw['title'] ?? 'Homework Task').toString(),
              'subject': (raw['subject'] ?? '').toString(),
              'due': (raw['due'] ?? raw['due_date'] ?? '').toString(),
              'assigned': (raw['assigned'] ?? '').toString(),
              'teacher': (raw['teacher'] ??
                      (child.mentorName.isNotEmpty
                          ? child.mentorName
                          : 'Class Teacher'))
                  .toString(),
              'submissionType':
                  (raw['submission_type'] ?? 'Notebook / Portal').toString(),
              'status': (raw['status'] ?? 'Pending Submission').toString(),
              'statusColor': statusColor,
              'icon': statusIcon,
              'instructions': (raw['instructions'] ?? '').toString(),
              'remarks': (raw['remarks'] ?? '').toString(),
              if (raw['attachment_url'] != null)
                'attachment_url': raw['attachment_url'],
            };
          }).toList()
        : const [];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          ),
          decoration: BoxDecoration(
            color: AppTheme.surface(ctx),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Daily Homework & Diary',
                          style: TextStyle(
                            color: AppTheme.text(ctx),
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${child.name} • 2 Pending, 3 Completed',
                          style: TextStyle(
                            color: AppTheme.textSecondary(ctx),
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2DD4BF).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'Term 1 Diary',
                      style: TextStyle(
                        color: Color(0xFF2DD4BF),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Expanded(
                child: homeworks.isEmpty
                    ? Center(
                        child: Text(
                          'No homework assigned',
                          style: TextStyle(
                            color: AppTheme.textSecondary(context),
                            fontSize: 13,
                          ),
                        ),
                      )
                    : ListView.separated(
                        physics: const BouncingScrollPhysics(),
                        itemCount: homeworks.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (ctx, idx) {
                    final h = homeworks[idx];
                    final color = h['statusColor'] as Color;

                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(ctx).push(
                            MaterialPageRoute(
                              builder: (_) => _HomeworkDetailScreen(
                                child: child,
                                homework: h,
                              ),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.card(ctx),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white10
                                  : const Color(0xFFE2E8F0),
                            ),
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
                                      color: color.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(h['icon'] as IconData,
                                        size: 18, color: color),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          h['title'] as String,
                                          style: TextStyle(
                                            color: AppTheme.text(ctx),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          h['subject'] as String,
                                          style: TextStyle(
                                            color: AppTheme.textSecondary(ctx),
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 18,
                                    color: AppTheme.textSecondary(ctx),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              const Divider(height: 1),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    h['due'] as String,
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.white60
                                          : const Color(0xFF64748B),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      h['status'] as String,
                                      style: TextStyle(
                                        color: color,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HomeworkDetailScreen extends StatelessWidget {
  final ChildProfile child;
  final Map<String, dynamic> homework;

  const _HomeworkDetailScreen({
    required this.child,
    required this.homework,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color statusColor = homework['statusColor'] as Color;
    final IconData icon = homework['icon'] as IconData;

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: AppTheme.surface(context),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back',
          icon: Semantics(
            label: 'Back',
            button: true,
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: AppTheme.text(context),
              size: 20,
            ),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Homework Details',
              style: TextStyle(
                color: AppTheme.text(context),
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              '${child.name} • ${child.program} (${child.semester})',
              style: TextStyle(
                color: AppTheme.textSecondary(context),
                fontSize: 11.5,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        physics: const BouncingScrollPhysics(),
        children: [
          // 1. Hero Task Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.card(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: statusColor.withValues(alpha: isDark ? 0.35 : 0.25),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, size: 22, color: statusColor),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        homework['subject'] as String,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textSecondary(context),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        homework['status'] as String,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  homework['title'] as String,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.text(context),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 2. Schedule & Submission Info
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.card(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.border(context)),
            ),
            child: Column(
              children: [
                _buildInfoRow(
                  context,
                  Icons.event_available_rounded,
                  'Schedule',
                  homework['assigned'] as String,
                ),
                const Divider(height: 18),
                _buildInfoRow(
                  context,
                  Icons.schedule_rounded,
                  'Deadline / Status',
                  homework['due'] as String,
                ),
                const Divider(height: 18),
                _buildInfoRow(
                  context,
                  Icons.person_rounded,
                  'Subject Teacher',
                  homework['teacher'] as String,
                ),
                const Divider(height: 18),
                _buildInfoRow(
                  context,
                  Icons.inventory_2_outlined,
                  'Submission Mode',
                  homework['submissionType'] as String,
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 3. Detailed Instructions
          Container(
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
                  children: [
                    const Icon(
                      Icons.description_rounded,
                      size: 18,
                      color: Color(0xFF2DD4BF),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Task Instructions',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.text(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  homework['instructions'] as String,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.5,
                    color: AppTheme.textSecondary(context),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 4. Teacher Note
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF2DD4BF)
                  .withValues(alpha: isDark ? 0.10 : 0.08),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: const Color(0xFF2DD4BF).withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.tips_and_updates_rounded,
                      size: 18,
                      color: Color(0xFF2DD4BF),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Teacher Remarks',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.text(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  homework['remarks'] as String,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: AppTheme.text(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    return Row(
      children: [
        Icon(icon, size: 17, color: const Color(0xFF2DD4BF)),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            color: AppTheme.textSecondary(context),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.text(context),
            ),
          ),
        ),
      ],
    );
  }
}
