import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../Models/parent_models.dart';
import '../../../../Services/road_route_service.dart';
import 'google_bus_map_markers.dart';

/// Dark (Mapbox) variant of the live bus map used by the Apple-Fitness-style
/// trip screen. Reuses road-following + puck logic; only tiles/styling differ.
class DarkBusMap extends StatefulWidget {
  final StudentBusTransit transit;
  final bool isDark;
  final VoidCallback? onFullscreenTap;

  /// Optional external controller (trip screen zoom/recenter buttons).
  final MapController? mapController;

  /// When true the map accepts pan/zoom gestures and does not auto-follow.
  final bool interactive;

  /// Google tile style: 0 roadmap, 1 satellite, 2 hybrid (ignored with Mapbox).
  final int tileStyle;

  const DarkBusMap({
    super.key,
    required this.transit,
    required this.isDark,
    this.onFullscreenTap,
    this.mapController,
    this.interactive = false,
    this.tileStyle = 0,
  });

  @override
  State<DarkBusMap> createState() => _DarkBusMapState();
}

class _DarkBusMapState extends State<DarkBusMap> with TickerProviderStateMixin {
  late final MapController _mapController;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  late final AnimationController _moveController;
  LatLng? _animFromLoc;
  LatLng? _animToLoc;
  double _lastMovementBearing = 0;

  // Stable planned route (origin -> destination). Fetched once per trip so
  // the polyline never re-fetches or flickers on every bus update/frame.
  String? _routeTripId;
  LatLng? _routeStart;
  LatLng? _routeEnd;
  List<LatLng> _plannedRoute = const <LatLng>[];
  bool _routeFetching = false;
  DateTime? _lastCameraMoveAt;

  String get _token => (dotenv.env['MAPBOX_PUBLIC_TOKEN'] ?? '').trim();

  // Same Google tiles as the previous UberStyleBusMap (keyless, already
  // proven in this app). Mapbox dark is used only if a token is configured.
  // Road-line logic below is unchanged either way.
  String get _tileUrl {
    if (_token.isNotEmpty) {
      return 'https://api.mapbox.com/styles/v1/mapbox/dark-v11/tiles/512/{z}/{x}/{y}@2x?access_token=$_token';
    }
    final lyrs = switch (widget.tileStyle) {
      1 => 's', // satellite
      2 => 'y', // hybrid
      _ => 'm', // roadmap
    };
    return 'https://mt1.google.com/vt/lyrs=$lyrs&x={x}&y={y}&z={z}';
  }

  bool get _useMapbox512 => _token.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _mapController = widget.mapController ?? MapController();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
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
  }

  @override
  void didUpdateWidget(covariant DarkBusMap oldWidget) {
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
      // Throttle camera follow to <= once per 2s so the map does not jitter.
      final now = DateTime.now();
      final canMove = _lastCameraMoveAt == null ||
          now.difference(_lastCameraMoveAt!) >= const Duration(seconds: 2);
      if (canMove) {
        _lastCameraMoveAt = now;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          // Interactive (full-map) mode: user controls the camera; don't fight.
          if (mounted && !widget.interactive) {
            try {
              _mapController.move(newLoc, _mapController.camera.zoom);
            } catch (_) {}
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _moveController.dispose();
    // External controller is owned (and disposed) by the parent screen.
    if (widget.mapController == null) _mapController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  /// Fetches the full origin -> destination road route once per trip.
  /// The polyline is then static; only the bus puck animates along it.
  void _ensurePlannedRoute(StudentBusTransit transit) {
    final start = resolvePickupSpot(transit);
    final end = resolveDestinationSpot(transit);
    if (start == null || end == null) return;

    final tripId = (transit.tripId ?? '').trim();
    final startChanged = _routeStart == null ||
        approxDegreeDistance(_routeStart!, start) > 0.0005;
    final endChanged =
        _routeEnd == null || approxDegreeDistance(_routeEnd!, end) > 0.0005;
    final tripChanged = tripId.isNotEmpty && tripId != _routeTripId;
    if (!startChanged && !endChanged && !tripChanged) return;

    _routeStart = start;
    _routeEnd = end;
    _routeTripId = tripId.isNotEmpty ? tripId : null;
    _plannedRoute = <LatLng>[start, end]; // immediate clean fallback
    if (_routeFetching) return;
    _routeFetching = true;
    RoadRouteService.instance.fetchRouteBetween(start, end).then((pts) {
      if (!mounted) return;
      if (pts.length >= 2) {
        setState(() => _plannedRoute = pts);
      }
    }).whenComplete(() {
      _routeFetching = false;
    });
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

  LatLng _getBusLocation() {
    final pos = widget.transit.liveBusPosition;
    return LatLng(pos.$1, pos.$2);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.transit.hasValidGps) {
      return Container(
        color: const Color(0xFF0B0F14),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.gps_not_fixed_rounded,
                  size: 28, color: Color(0xFF2DD4BF)),
              SizedBox(height: 6),
              Text('Waiting for bus GPS lock...',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white70)),
            ],
          ),
        ),
      );
    }
    final busLoc = _getBusLocation();
    final LatLng? pickupPoint = resolvePickupSpot(widget.transit);

    return ClipRRect(
      child: Stack(
        children: [
          AnimatedBuilder(
            animation: Listenable.merge([_pulseAnimation, _moveController]),
            builder: (context, _) {
              final animatedBusLoc = _currentAnimatedBusLoc() ?? busLoc;
              // Stable route: fetched once per trip, never per frame.
              final roadPoints = _plannedRoute.length >= 2
                  ? _plannedRoute
                  : (pickupPoint != null
                      ? <LatLng>[pickupPoint, busLoc]
                      : const <LatLng>[]);
              return FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: busLoc,
                  initialZoom: 15.0,
                  minZoom: 4.0,
                  maxZoom: 19.0,
                  interactionOptions: InteractionOptions(
                    flags: widget.interactive
                        ? InteractiveFlag.all
                        : InteractiveFlag.none,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate: _tileUrl,
                    // Only used by the {s} fallback template; ignored otherwise.
                    subdomains: const ['a', 'b', 'c', 'd'],
                    userAgentPackageName: 'com.intelliattend.parent',
                    maxZoom: 19,
                    tileDimension: _useMapbox512 ? 512 : 256,
                    zoomOffset: _useMapbox512 ? -1 : 0,
                  ),
                  if (roadPoints.length >= 2)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: roadPoints,
                          strokeWidth: 6,
                          color: const Color(0xFFFBBF24),
                          strokeCap: StrokeCap.round,
                          strokeJoin: StrokeJoin.round,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (pickupPoint != null)
                        Marker(
                          point: pickupPoint,
                          width: 18,
                          height: 18,
                          child: Container(
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                              border: Border.fromBorderSide(
                                  BorderSide(color: Colors.white, width: 2)),
                            ),
                          ),
                        ),
                      Marker(
                        point: animatedBusLoc,
                        width: 62,
                        height: 62,
                        child: GoogleLiveBusPuck(
                          pulseValue: _pulseAnimation.value,
                          bearingDegrees: _lastMovementBearing,
                          isMoving: widget.transit.isVehicleMoving,
                          puckSize: 34,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
