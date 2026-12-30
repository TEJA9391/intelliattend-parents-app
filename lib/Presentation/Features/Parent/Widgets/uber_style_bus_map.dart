import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../../Theme/app_theme.dart';
import '../Models/parent_models.dart';
import '../../../../Services/road_route_service.dart';
import 'google_bus_map_markers.dart';
import 'pulse_lifecycle_helper.dart';

/// Uber-style animated ride-tracking map used inside the student-on-bus card.
/// Shows a real Google map background with a crisp route line, an animated
/// moving bus marker (rotated to face travel direction) and sonar pulse waves.
/// Everything else on the card (header, ETA, driver tile, deboard button) is
/// left untouched.
class UberStyleBusMap extends StatefulWidget {
  final StudentBusTransit transit;
  final bool isDark;
  final VoidCallback? onFullscreenTap;

  const UberStyleBusMap({
    super.key,
    required this.transit,
    required this.isDark,
    this.onFullscreenTap,
  });

  @override
  State<UberStyleBusMap> createState() => _UberStyleBusMapState();
}

class _UberStyleBusMapState extends State<UberStyleBusMap>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final MapController _mapController;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  late final AnimationController _moveController;
  LatLng? _animFromLoc;
  LatLng? _animToLoc;
  double _lastMovementBearing = 0;

  // Stable planned route (origin -> destination), fetched once per trip.
  String? _routeKey;
  List<LatLng> _plannedRoute = const <LatLng>[];
  bool _routeFetching = false;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    _pulseAnimation =
        CurvedAnimation(parent: _pulseController, curve: Curves.easeOutQuad);
    _moveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.transit.hasValidGps) {
      final loc = _getBusLocation();
      _animFromLoc = loc;
      _animToLoc = loc;
    }
    _ensurePlannedRoute(widget.transit);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.transit.hasValidGps) {
        try {
          _mapController.move(_getBusLocation(), 15.5);
        } catch (_) {}
      }
    });
    WidgetsBinding.instance.addObserver(this);
    syncBusPulse(_pulseController, isOnBus: widget.transit.isOnBus);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      syncBusPulse(_pulseController, isOnBus: widget.transit.isOnBus);

  /// Fetches the full origin -> destination road route once per trip so the
  /// mini-map polyline is static (no per-frame OSRM refetch / flicker).
  void _ensurePlannedRoute(StudentBusTransit transit) {
    final start = resolvePickupSpot(transit);
    final end = resolveDestinationSpot(transit);
    if (start == null || end == null) return;
    // Ignore degenerate/placeholder destination (same as pickup) to avoid
    // drawing a tiny meaningless line and refetch loops when payload flips.
    if (approxDegreeDistance(start, end) < 0.0015) return;
    final key = '${transit.tripId ?? ''}|${transit.destinationType.name}|'
        '${start.latitude.toStringAsFixed(3)},${start.longitude.toStringAsFixed(3)}|'
        '${end.latitude.toStringAsFixed(3)},${end.longitude.toStringAsFixed(3)}';
    if (_routeKey == key) return;
    _routeKey = key;
    _plannedRoute = const <LatLng>[];
    if (_routeFetching) return;
    _routeFetching = true;
    RoadRouteService.instance.fetchRouteBetween(start, end).then((pts) {
      if (!mounted) return;
      if (pts.length >= 2) setState(() => _plannedRoute = pts);
    }).whenComplete(() => _routeFetching = false);
  }

  @override
  void didUpdateWidget(covariant UberStyleBusMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensurePlannedRoute(widget.transit);
    if (!widget.transit.hasValidGps) return;
    if (widget.transit.heading != null) {
      _lastMovementBearing = ((widget.transit.heading! % 360) + 360) % 360;
    }
    final oldLoc = _currentAnimatedBusLoc() ?? _getBusLocation();
    final newLoc = _getBusLocation();
    final moved = approxDegreeDistance(oldLoc, newLoc) > 0.00001 ||
        (!oldWidget.transit.hasValidGps && widget.transit.hasValidGps);
    if (moved) {
      if (widget.transit.heading == null &&
          oldWidget.transit.hasValidGps &&
          widget.transit.isVehicleMoving &&
          approxDegreeDistance(oldLoc, newLoc) > 0.00001) {
        _lastMovementBearing = computeBearingDegrees(oldLoc, newLoc);
      }
      _animFromLoc = oldLoc;
      _animToLoc = newLoc;
      _moveController.duration = Duration(
        milliseconds: widget.transit.updateIntervalMs.clamp(900, 3000),
      );
      _moveController.forward(from: 0);
      // No camera auto-follow on updates; fit is done once per trip.
      // User owns the camera for smooth pinch/pan/zoom.
    }
    syncBusPulse(_pulseController, isOnBus: widget.transit.isOnBus);
  }

  LatLng? _currentAnimatedBusLoc() {
    if (_animFromLoc == null || _animToLoc == null) return null;
    final t = Curves.easeOutCubic.transform(_moveController.value);
    return LatLng(
      _animFromLoc!.latitude +
          (_animToLoc!.latitude - _animFromLoc!.latitude) * t,
      _animFromLoc!.longitude +
          (_animToLoc!.longitude - _animFromLoc!.longitude) * t,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _moveController.dispose();
    _mapController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  LatLng _getBusLocation() {
    final pos = widget.transit.liveBusPosition;
    return LatLng(pos.$1, pos.$2);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.transit.hasValidGps) {
      return Container(
        decoration: BoxDecoration(
          color:
              widget.isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(14.8),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.gps_not_fixed_rounded,
                  size: 28, color: Color(0xFF2DD4BF)),
              const SizedBox(height: 6),
              Text(
                'Waiting for bus GPS lock...',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color:
                      widget.isDark ? Colors.white70 : const Color(0xFF334155),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final busLoc = _getBusLocation();
    final LatLng? pickupPoint = resolvePickupSpot(widget.transit);
    final LatLng? destPoint = resolveDestinationSpot(widget.transit);

    return ClipRRect(
      borderRadius: BorderRadius.circular(14.8),
      clipBehavior: Clip.antiAliasWithSaveLayer,
      child: Stack(
        children: [
          AnimatedBuilder(
            animation: _moveController,
            builder: (context, _) {
              final animatedBusLoc = _currentAnimatedBusLoc() ?? busLoc;
              // Single stable route (origin -> destination), fetched once
              // per trip (see _ensurePlannedRoute). No other lines.
              final roadPoints = _plannedRoute;
              return FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: busLoc,
                  initialZoom: 15.0,
                  minZoom: 4.0,
                  maxZoom: 19.0,
                  interactionOptions:
                      const InteractionOptions(flags: InteractiveFlag.none),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                    userAgentPackageName: 'com.intelliattend.parent',
                    maxZoom: 19,
                    tileProvider: NetworkTileProvider(),
                  ),
                  if (roadPoints.length >= 2)
                    PolylineLayer(
                      polylines: buildGoogleRoadPolylines(
                        remainingRouteFromBus(roadPoints, animatedBusLoc),
                      ),
                    ),
                  MarkerLayer(
                    markers: [
                      if (pickupPoint != null)
                        Marker(
                          point: pickupPoint,
                          width: 22,
                          height: 22,
                          child: const GooglePickupSpotMarker(size: 22),
                        ),
                      if (destPoint != null)
                        Marker(
                          point: destPoint,
                          width: 60,
                          height: 60,
                          alignment: Alignment.topCenter,
                          child: GoogleDestinationMarker(
                            label: widget.transit.destinationType ==
                                    TransitDestinationType.school
                                ? 'Campus'
                                : 'Home',
                          ),
                        ),
                      Marker(
                        point: animatedBusLoc,
                        width: 62,
                        height: 62,
                        child: AnimatedBuilder(
                          animation: _pulseAnimation,
                          builder: (context, _) => GoogleLiveBusPuck(
                            pulseValue: _pulseAnimation.value,
                            bearingDegrees: _lastMovementBearing,
                            isMoving: widget.transit.isVehicleMoving,
                            puckSize: 34,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),

          // Live velocity pill on mini-map
          if (widget.transit.isServerStream)
            Positioned(
              left: 8,
              bottom: 8,
              child: GoogleSpeedometerBadge(
                speedKph: widget.transit.currentSpeed,
                isMoving: widget.transit.isVehicleMoving,
                isDark: widget.isDark,
                compact: true,
              ),
            ),

          // Fullscreen button overlay
          if (widget.onFullscreenTap != null)
            Positioned(
              top: 10,
              right: 10,
              child: GestureDetector(
                onTap: widget.onFullscreenTap,
                child: Container(
                  height: 32,
                  width: 32,
                  decoration: BoxDecoration(
                    color:
                        (widget.isDark ? const Color(0xFF18181B) : Colors.white)
                            .withValues(alpha: 0.92),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.open_in_full_rounded,
                    size: 15,
                    color: AppTheme.text(context),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
