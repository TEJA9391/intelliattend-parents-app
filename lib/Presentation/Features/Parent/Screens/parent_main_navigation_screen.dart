import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:intelli_attend_faculty/Services/app_update_service.dart';
import 'package:intelli_attend_faculty/Services/permission_service.dart';
import '../../../../Services/chat_realtime_service.dart';
import '../../../../Services/sync_fcm_handler.dart';
import '../../../../Services/websocket_service.dart';
import '../../../../Theme/app_theme.dart';
import '../../../Widgets/app_snack_bar.dart';
import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import '../Widgets/fullscreen_bus_map_view.dart';
import '../Widgets/offline_banner.dart';
import 'parent_dashboard_tab.dart';
import 'parent_attendance_tab.dart';
import 'parent_chat_tab.dart';
import 'parent_notices_faculty_tab.dart';
import 'parent_profile_tab.dart';

class ParentMainNavigationScreen extends StatefulWidget {
  final String? initialParentName;
  const ParentMainNavigationScreen({super.key, this.initialParentName});

  @override
  State<ParentMainNavigationScreen> createState() =>
      _ParentMainNavigationScreenState();
}

class _ParentMainNavigationScreenState extends State<ParentMainNavigationScreen>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  final Set<int> _mountedTabs = {0};
  DateTime? _lastBackPressTime;
  late final ParentController _parentController;
  StreamSubscription<String>? _transitTapSub;
  bool _isFullscreenMapOpen = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _isConnected = true;

  Future<void> _openTransitForChild(String childId) async {
    if (!mounted) return;
    final cleanId = childId.trim();
    if (cleanId.isEmpty) return;
    _onTabChange(0);
    _parentController.switchChild(cleanId);

    final tappedPayload = SyncFcmHandler.consumeTransitPayload(cleanId);
    if (tappedPayload != null) {
      _parentController.applyTransitNotificationPayload(tappedPayload);
    }

    // Fetch latest server state, but if notification already carried active
    // transit coordinates, still open the live map immediately.
    await _parentController.fetchChildTransit(cleanId, notifyAlert: false);
    if (!mounted || _isFullscreenMapOpen) return;

    final transit =
        _parentController.childTransit(cleanId) ?? _parentController.activeChildTransit;
    if (transit == null || !transit.isOnBus) return;

    final ChildProfile targetChild = _parentController.children.firstWhere(
      (c) => c.id == cleanId,
      orElse: () => _parentController.activeChild,
    );

    _isFullscreenMapOpen = true;
    try {
      await Navigator.of(context).push(
        PageRouteBuilder(
          pageBuilder: (ctx, animation, secondaryAnimation) {
            return ChangeNotifierProvider.value(
              value: _parentController,
              child: FullscreenOnlyMapView(
                child: targetChild,
                initialTransit: transit,
                onDeboardTap: () {
                  final active = _parentController.childTransit(cleanId) ??
                      _parentController.activeChildTransit;
                  if (active != null && active.isServerStream && !active.isReached) {
                    unawaited(_parentController.fetchChildTransit(cleanId));
                    return;
                  }
                  _parentController.tapRfidDeboardBus(cleanId);
                },
              ),
            );
          },
          transitionsBuilder: (ctx, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );
    } finally {
      _isFullscreenMapOpen = false;
    }
  }

  Future<void> _checkConnectivity() async {
    final results = await Connectivity().checkConnectivity();
    if (!mounted) return;
    setState(() {
      _isConnected = results.any((r) => r != ConnectivityResult.none);
    });
  }

  DateTime? _lastTabRefresh;
  void _onTabChange(int index, [int subTab = 0]) {
    if (_currentIndex == index && _mountedTabs.contains(index)) return;
    setState(() {
      _mountedTabs.add(index);
      _currentIndex = index;
    });
    // Throttled auto-refresh on tab switch so server data reflects in the app
    // without manual pull-to-refresh. Only refresh Home (0) and Academics (1).
    if (index == 0 || index == 1) {
      final now = DateTime.now();
      if (_lastTabRefresh == null ||
          now.difference(_lastTabRefresh!) > const Duration(seconds: 60)) {
        _lastTabRefresh = now;
        try {
          _parentController.refreshData();
        } catch (_) {}
      }
    }
  }

  void _handleBackPress() {
    // 1. If not on Home tab, switch to Home tab first
    if (_currentIndex != 0) {
      HapticFeedback.selectionClick();
      setState(() => _currentIndex = 0);
      return;
    }

    // 2. On Home tab: Require double tap to exit
    final now = DateTime.now();
    if (_lastBackPressTime == null ||
        now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
      _lastBackPressTime = now;
      HapticFeedback.lightImpact();
      AppSnackBar.showExitNotice(context);
      return;
    }

    // 3. Double press confirmed within 2 seconds -> exit application
    HapticFeedback.mediumImpact();
    SystemNavigator.pop();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkConnectivity();
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      if (!mounted) return;
      setState(() {
        _isConnected = results.any((r) => r != ConnectivityResult.none);
      });
    });
    _parentController = ParentController();
    if (widget.initialParentName != null &&
        widget.initialParentName!.trim().isNotEmpty) {
      _parentController.setParentName(widget.initialParentName!);
    }
    _transitTapSub = SyncFcmHandler.transitTaps.listen(_openTransitForChild);
    final pendingTransitChildId = SyncFcmHandler.consumePendingTransitChildId();
    WebSocketService().disconnect();
    ChatRealtimeService.instance.connect();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _applySystemNavOverlay();
      if (pendingTransitChildId != null && pendingTransitChildId.isNotEmpty) {
        _openTransitForChild(pendingTransitChildId);
      }
      await Future.delayed(const Duration(milliseconds: 350));
      if (mounted) {
        await PermissionService().requestFirstLoginPermissions();
      }
      if (mounted) {
        AppUpdateService.checkAndPromptUpdate(context);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_parentController.refreshActiveTransit());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _transitTapSub?.cancel();
    _connectivitySub?.cancel();
    _parentController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _applySystemNavOverlay();
  }

  void _applySystemNavOverlay() {
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleBackPress();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle,
        child: ChangeNotifierProvider<ParentController>.value(
          value: _parentController,
          child: Scaffold(
            backgroundColor: AppTheme.bg(context),
            extendBody: true,
            body: Stack(
              children: [
                RepaintBoundary(
                  child: IndexedStack(
                    index: _currentIndex,
                    children: [
                      ParentDashboardTab(onTabChange: _onTabChange),
                      _mountedTabs.contains(1)
                          ? const ParentAttendanceTab()
                          : const SizedBox.shrink(),
                      _mountedTabs.contains(2)
                          ? const ParentChatTab()
                          : const SizedBox.shrink(),
                      _mountedTabs.contains(3)
                          ? const ParentNoticesFacultyTab()
                          : const SizedBox.shrink(),
                      _mountedTabs.contains(4)
                          ? const ParentProfileTab()
                          : const SizedBox.shrink(),
                    ],
                  ),
                ),
                if (!_isConnected && _currentIndex != 0)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      bottom: false,
                      child: OfflineBanner(isOffline: true),
                    ),
                  ),
              ],
            ),
            bottomNavigationBar: RepaintBoundary(
              child: _buildFloatingPillNav(context, isDark),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingPillNav(BuildContext context, bool isDark) {
    const navItems = [
      _NavItem(icon: Icons.dashboard_rounded, label: 'Home'),
      _NavItem(icon: Icons.school_rounded, label: 'Academics'),
      _NavItem(icon: Icons.chat_bubble_rounded, label: 'Chat'),
      _NavItem(icon: Icons.campaign_rounded, label: 'Notices'),
      _NavItem(icon: Icons.person_rounded, label: 'Profile'),
    ];

    final activeColor =
        isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);
    final activeBg =
        const Color(0xFF2DD4BF).withValues(alpha: isDark ? 0.20 : 0.15);
    final inactiveColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final pillColor = isDark
        ? const Color(0xFF16161B).withValues(alpha: 0.96)
        : Colors.white.withValues(alpha: 0.97);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : const Color(0xFFE2E8F0);
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        bottomInset > 0 ? bottomInset + 6 : 14,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: pillColor,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: borderColor, width: 1.1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.09),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(navItems.length, (index) {
            final isSelected = _currentIndex == index;
            final item = navItems[index];

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                _onTabChange(index, 0);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: EdgeInsets.symmetric(
                  horizontal: isSelected ? 13 : 11,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? activeBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.icon,
                      size: 21,
                      color: isSelected ? activeColor : inactiveColor,
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      child: isSelected
                          ? Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                item.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: activeColor,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;

  const _NavItem({required this.icon, required this.label});
}
