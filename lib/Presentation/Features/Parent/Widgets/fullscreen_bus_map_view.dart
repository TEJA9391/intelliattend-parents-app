import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../Theme/app_theme.dart';
import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import 'google_bus_map_markers.dart';
import 'google_bus_map_widget.dart';
import 'bus_trip_history_sheet.dart';

/// Fullscreen Only Map View: When the parent clicks fullscreen,
/// displays edge-to-edge interactive live Google Map with zoom controls,
/// layer switcher, call driver, and smooth camera animation.
class FullscreenOnlyMapView extends StatefulWidget {
  final ChildProfile child;
  final StudentBusTransit initialTransit;
  final VoidCallback onDeboardTap;

  const FullscreenOnlyMapView({
    super.key,
    required this.child,
    required this.initialTransit,
    required this.onDeboardTap,
  });

  @override
  State<FullscreenOnlyMapView> createState() => _FullscreenOnlyMapViewState();
}

class _FullscreenOnlyMapViewState extends State<FullscreenOnlyMapView>
    with TickerProviderStateMixin {
  late final MapController _mapController;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  AnimationController? _flyAnimationController;

  MapTileProvider _tileProvider = MapTileProvider.googleRoadmap;
  bool _followBus = true;
  Timer? _autoExitTimer;
  bool _scheduledAutoExit = false;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();

    _pulseAnimation = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeOutQuad,
    );
  }

  @override
  void dispose() {
    _autoExitTimer?.cancel();
    _flyAnimationController?.dispose();
    _pulseController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _maybeScheduleAutoExit(StudentBusTransit transit) {
    final hasConfirmedArrival = transit.isServerStream
        ? transit.isConfirmedArrival
        : (transit.isReached ||
            (!transit.isOnBus && widget.initialTransit.isOnBus));
    if (!hasConfirmedArrival || _scheduledAutoExit) return;
    _scheduledAutoExit = true;
    _autoExitTimer?.cancel();
    _autoExitTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    });
  }

  /// Smooth Google Maps-style camera flight and zoom in to the live bus location.
  void _flyToBusLocation(StudentBusTransit transit) {
    HapticFeedback.mediumImpact();
    if (!_followBus && mounted) {
      setState(() => _followBus = true);
    }
    if (!transit.hasValidGps) return;

    final pos = transit.liveBusPosition;
    final target = LatLng(pos.$1, pos.$2);

    final currentCenter = _mapController.camera.center;
    final currentZoom = _mapController.camera.zoom;

    // Cycle between zoom 17.0 (street view) and 18.2 (ultra close building view)
    final double targetZoom = (currentZoom >= 16.8 && currentZoom < 18.0) ? 18.2 : 17.0;

    _flyAnimationController?.dispose();
    _flyAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );

    final animation = CurvedAnimation(
      parent: _flyAnimationController!,
      curve: Curves.easeOutCubic,
    );

    final latTween = Tween<double>(begin: currentCenter.latitude, end: target.latitude);
    final lngTween = Tween<double>(begin: currentCenter.longitude, end: target.longitude);
    final zoomTween = Tween<double>(begin: currentZoom, end: targetZoom);

    _flyAnimationController!.addListener(() {
      _mapController.move(
        LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
        zoomTween.evaluate(animation),
      );
    });

    _flyAnimationController!.forward();
  }

  void _zoomIn() {
    HapticFeedback.selectionClick();
    final z = _mapController.camera.zoom;
    _mapController.move(_mapController.camera.center, (z + 1).clamp(4.0, 19.0));
  }

  void _zoomOut() {
    HapticFeedback.selectionClick();
    final z = _mapController.camera.zoom;
    _mapController.move(_mapController.camera.center, (z - 1).clamp(4.0, 19.0));
  }

  void _toggleTileLayer() {
    HapticFeedback.selectionClick();
    setState(() {
      if (_tileProvider == MapTileProvider.googleRoadmap) {
        _tileProvider = MapTileProvider.googleSatellite;
      } else if (_tileProvider == MapTileProvider.googleSatellite) {
        _tileProvider = MapTileProvider.openStreetMap;
      } else {
        _tileProvider = MapTileProvider.googleRoadmap;
      }
    });
  }

  Future<void> _callDriver(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controller = context.watch<ParentController>();
    final transit = controller.childTransit(widget.child.id) ?? widget.initialTransit;
    _maybeScheduleAutoExit(transit);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF050505) : const Color(0xFFF1F5F9),
      body: Stack(
        children: [
          // 1. FULLSCREEN ONLY LIVE MAP (Real Interactive Google Map - Free API)
          Positioned.fill(
            child: GoogleBusMapWidget(
              transit: transit,
              isInteractive: true,
              showControls: false, // Handled cleanly by HUD overlay without collisions
              initialZoom: 15.0,
              mapController: _mapController,
              tileProvider: _tileProvider,
              autoFollow: _followBus,
              onUserPan: () {
                if (_followBus && mounted) {
                  setState(() => _followBus = false);
                }
              },
            ),
          ),

          // 2. TOP FLOATING HUD BAR (Back & Live Bus Status)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    // Back button
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        height: 38,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: (isDark ? const Color(0xFF18181B) : Colors.white).withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.16),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.arrow_back_rounded, size: 18, color: AppTheme.text(context)),
                            const SizedBox(width: 4),
                            Text(
                              'Back',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.text(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Center Live Status Pill
                    Expanded(
                      child: Container(
                        height: 38,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: (isDark ? const Color(0xFF18181B) : Colors.white).withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.16),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AnimatedBuilder(
                              animation: _pulseAnimation,
                              builder: (context, _) => Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF10B981)
                                      .withValues(alpha: 0.4 + (_pulseAnimation.value * 0.6)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                transit.isReached
                                    ? (transit.destinationType == TransitDestinationType.school
                                        ? 'REACHED SCHOOL'
                                        : 'REACHED HOME')
                                    : 'LIVE • ${transit.busNumber}${transit.isServerStream ? ' • ${transit.isVehicleMoving ? 'Moving' : 'Halted'} ${transit.currentSpeed.toStringAsFixed(0)} km/h' : ''}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (transit.isServerStream && !transit.isReached) ...[
                              const SizedBox(width: 6),
                              BusFreshnessBadge(
                                lastFixAt: transit.lastFixReceivedAt,
                                lastSeenAt: transit.busLastSeenAt,
                                busOnline: transit.busOnline,
                                isDark: isDark,
                                compact: true,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 3. REACHED CELEBRATION PILL OVERLAY
          if (transit.isReached)
            Positioned(
              top: 68,
              left: 20,
              right: 20,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2DD4BF).withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF34D399), width: 1.4),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF10B981).withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Text(
                    transit.reachedCelebrationTitle,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 0.3,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),

          // 3b. GOOGLE MAPS-STYLE LIVE VELOCITY / SPEEDOMETER BADGE
          if (transit.isServerStream && transit.hasValidGps)
            Positioned(
              left: 14,
              bottom: 140,
              child: GoogleSpeedometerBadge(
                speedKph: transit.currentSpeed,
                isMoving: transit.isVehicleMoving,
                isDark: isDark,
              ),
            ),

          // 4. FLOATING GOOGLE MAPS CONTROLS (Layer Switcher, Zoom, Target Recenter, Call Driver)
          Positioned(
            right: 14,
            bottom: 24,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Layer switcher (Roadmap / Satellite / OSM)
                _buildFloatingButton(
                  icon: Icons.layers_outlined,
                  onTap: _toggleTileLayer,
                  tooltip: 'Switch Map Layer',
                  isDark: isDark,
                ),
                const SizedBox(height: 8),

                // Zoom controls group (+ / -)
                Container(
                  decoration: BoxDecoration(
                    color: (isDark ? const Color(0xFF18181B) : Colors.white).withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      InkWell(
                        onTap: _zoomIn,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                        child: SizedBox(
                          width: 38,
                          height: 36,
                          child: Icon(Icons.add_rounded, size: 20, color: AppTheme.text(context)),
                        ),
                      ),
                      Divider(height: 1, thickness: 0.8, color: AppTheme.border(context)),
                      InkWell(
                        onTap: _zoomOut,
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
                        child: SizedBox(
                          width: 38,
                          height: 36,
                          child: Icon(Icons.remove_rounded, size: 20, color: AppTheme.text(context)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Target / My Location Symbol (Smooth animated camera fly & street zoom to bus!)
                _buildFloatingButton(
                  icon: Icons.my_location_rounded,
                  onTap: () => _flyToBusLocation(transit),
                  tooltip: 'Zoom into Live Bus Location',
                  isDark: isDark,
                  iconColor: _followBus
                      ? const Color(0xFF2DD4BF)
                      : AppTheme.textSecondary(context),
                ),
                if (transit.driverPhone.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  // Call Driver button
                  _buildFloatingButton(
                    icon: Icons.phone_rounded,
                    onTap: () => _callDriver(transit.driverPhone),
                    tooltip: 'Call Driver',
                    backgroundColor: const Color(0xFF10B981),
                    iconColor: Colors.white,
                  ),
                ],
              ],
            ),
          ),

          // 5. GOOGLE MAPS-STYLE TRIP HISTORY / REPORTS PILL
          Positioned(
            left: 14,
            bottom: 24,
            child: SafeArea(
              top: false,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    BusTripHistorySheet.show(
                      context,
                      child: widget.child,
                      transit: transit,
                      notifications: controller.notifications,
                    );
                  },
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: (isDark ? const Color(0xFF18181B) : Colors.white)
                          .withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.16),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.timeline_rounded,
                          size: 18,
                          color: Color(0xFF1A73E8),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Trip History',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.text(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingButton({
    required IconData icon,
    required VoidCallback onTap,
    required String tooltip,
    Color? backgroundColor,
    Color? iconColor,
    bool isDark = false,
  }) {
    final bg = backgroundColor ?? ((isDark ? const Color(0xFF18181B) : Colors.white).withValues(alpha: 0.95));
    final fg = iconColor ?? const Color(0xFF2DD4BF);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 38,
        width: 38,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, size: 19, color: fg),
      ),
    );
  }
}
