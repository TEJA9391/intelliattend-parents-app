import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:google_fonts/google_fonts.dart';
import '../Models/parent_models.dart';
import '../../../../Services/road_route_service.dart';
import 'google_bus_map_markers.dart';
import 'pulse_lifecycle_helper.dart';

enum MapTileProvider {
  googleRoadmap,
  googleSatellite,
  openStreetMap,
}

/// A real, interactive Google Map widget powered by flutter_map.
/// Uses free Google Map tile servers (mt1.google.com) and OpenStreetMap tiles.
/// Requires NO API key, NO billing, and NO paid account.
class GoogleBusMapWidget extends StatefulWidget {
  final StudentBusTransit transit;
  final bool isInteractive;
  final bool showControls;
  final double initialZoom;
  final VoidCallback? onFullscreenTap;
  final MapController? mapController;
  final MapTileProvider tileProvider;
  final ValueChanged<MapTileProvider>? onTileProviderChanged;
  final bool autoFollow;
  final VoidCallback? onUserPan;

  const GoogleBusMapWidget({
    super.key,
    required this.transit,
    this.isInteractive = true,
    this.showControls = true,
    this.initialZoom = 14.5,
    this.onFullscreenTap,
    this.mapController,
    this.tileProvider = MapTileProvider.googleRoadmap,
    this.onTileProviderChanged,
    this.autoFollow = true,
    this.onUserPan,
  });

  @override
  State<GoogleBusMapWidget> createState() => _GoogleBusMapWidgetState();
}

class _GoogleBusMapWidgetState extends State<GoogleBusMapWidget>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final MapController _internalMapController;
  MapController get _mapController =>
      widget.mapController ?? _internalMapController;

  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  late final AnimationController _moveController;
  late MapTileProvider _currentTileProvider;
  LatLng? _animFromLoc;
  LatLng? _animToLoc;
  double _bearingDegrees = 0;
  String? _lastFittedTripKey;
  List<LatLng> _plannedRoute = const <LatLng>[];
  String? _plannedRouteKey;
  bool _plannedRouteFetching = false;
  bool _userInteracted = false;

  @override
  void initState() {
    super.initState();
    _internalMapController = MapController();
    _currentTileProvider = widget.tileProvider;
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    _pulseAnimation = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeOutQuad,
    );
    _moveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.transit.hasValidGps) {
      final loc = _getBusLocation();
      _animFromLoc = loc;
      _animToLoc = loc;
    }
    WidgetsBinding.instance.addObserver(this);
    syncBusPulse(_pulseController, isOnBus: widget.transit.isOnBus);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      syncBusPulse(_pulseController, isOnBus: widget.transit.isOnBus);

  @override
  void didUpdateWidget(covariant GoogleBusMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tileProvider != oldWidget.tileProvider) {
      _currentTileProvider = widget.tileProvider;
    }
    if (widget.transit.hasValidGps) {
      if (widget.transit.heading != null) {
        _bearingDegrees = ((widget.transit.heading! % 360) + 360) % 360;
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
          _bearingDegrees = computeBearingDegrees(oldLoc, newLoc);
        }
        _animFromLoc = oldLoc;
        _animToLoc = newLoc;
        _moveController.duration = Duration(
          milliseconds: widget.transit.updateIntervalMs.clamp(900, 3000),
        );
        _moveController.forward(from: 0);
        // Camera is intentionally NOT moved on bus updates. The route is
        // fitted once per trip (_maybeFitRoute); afterwards the user owns
        // the camera (smooth native pinch/pan, no tile churn, no jumps).
      }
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
    if (widget.mapController == null) {
      _internalMapController.dispose();
    }
    _moveController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  LatLng _getBusLocation() {
    final pos = widget.transit.liveBusPosition;
    return LatLng(pos.$1, pos.$2);
  }

  String _getTileUrl() {
    switch (_currentTileProvider) {
      case MapTileProvider.googleRoadmap:
        return 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}';
      case MapTileProvider.googleSatellite:
        return 'https://mt1.google.com/vt/lyrs=y&x={x}&y={y}&z={z}';
      case MapTileProvider.openStreetMap:
        return 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
    }
  }

  void _recenterOnBus() {
    final busLoc = _getBusLocation();
    _mapController.move(busLoc, 17.0);
  }

  void _zoomIn() {
    final currentZoom = _mapController.camera.zoom;
    _mapController.move(
        _mapController.camera.center, (currentZoom + 1).clamp(3.0, 19.0));
  }

  void _zoomOut() {
    final currentZoom = _mapController.camera.zoom;
    _mapController.move(
        _mapController.camera.center, (currentZoom - 1).clamp(3.0, 19.0));
  }

  void _toggleTileProvider() {
    setState(() {
      if (_currentTileProvider == MapTileProvider.googleRoadmap) {
        _currentTileProvider = MapTileProvider.googleSatellite;
      } else if (_currentTileProvider == MapTileProvider.googleSatellite) {
        _currentTileProvider = MapTileProvider.openStreetMap;
      } else {
        _currentTileProvider = MapTileProvider.googleRoadmap;
      }
      widget.onTileProviderChanged?.call(_currentTileProvider);
    });
  }

  String _tileProviderLabel() {
    switch (_currentTileProvider) {
      case MapTileProvider.googleRoadmap:
        return 'Google Map';
      case MapTileProvider.googleSatellite:
        return 'Satellite';
      case MapTileProvider.openStreetMap:
        return 'OpenStreetMap';
    }
  }

  /// Fit the camera once per trip so origin + destination are both visible
  /// (otherwise the map stays zoomed on the stationary bus at pickup).
  void _maybeFitRoute(LatLng? origin, LatLng? destination) {
    if (origin == null || destination == null) return;
    if (!widget.autoFollow || _userInteracted) return;
    // Fit once per trip only. Destination coordinates in the key caused
    // repeated refits (visible zoom-out jumps) whenever they jittered.
    final tripId = (widget.transit.tripId ?? '').trim();
    final key = tripId.isNotEmpty
        ? 'trip:$tripId'
        : '${widget.transit.destinationType.name}|${widget.transit.boardedAt.millisecondsSinceEpoch}';
    if (_lastFittedTripKey == key) return;
    _lastFittedTripKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _mapController.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints([origin, destination]),
            padding: const EdgeInsets.all(60),
            maxZoom: 13.0,
          ),
        );
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!widget.transit.hasValidGps) {
      return Container(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.gps_not_fixed_rounded,
                  size: 36, color: Color(0xFF2DD4BF)),
              const SizedBox(height: 8),
              Text(
                'Waiting for live bus GPS signal...',
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : const Color(0xFF334155),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final busLoc = _getBusLocation();
    final LatLng? startLoc = resolvePickupSpot(widget.transit);
    final LatLng? destLoc = resolveDestinationSpot(widget.transit);
    _maybeFitRoute(startLoc ?? busLoc, destLoc);

    return ClipRRect(
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // 1. The Interactive Flutter Map Layer (Google Maps Tiles)
          AnimatedBuilder(
            animation: _moveController,
            builder: (context, _) {
              final animatedBusLoc = _currentAnimatedBusLoc() ?? busLoc;
              // Stable planned route (origin -> destination), fetched once per
              // trip. The polyline never changes between frames; only the bus
              // puck animates. (Previously getRouteOrFallback(start->moving bus)
              // ran every frame, refetching OSRM and flickering the line.)
              if (startLoc != null && destLoc != null) {
                // Ignore degenerate destination (same as pickup) to avoid
                // route flicker when backend payload flips destination coords.
                if (approxDegreeDistance(startLoc, destLoc) >= 0.0015) {
                  final routeKey =
                      '${widget.transit.tripId ?? ''}|${widget.transit.destinationType.name}|'
                      '${startLoc.latitude.toStringAsFixed(3)},${startLoc.longitude.toStringAsFixed(3)}|'
                      '${destLoc.latitude.toStringAsFixed(3)},${destLoc.longitude.toStringAsFixed(3)}';
                  if (_plannedRouteKey != routeKey) {
                    _plannedRoute = const <LatLng>[];
                    _plannedRouteKey = routeKey;
                    _plannedRouteFetching = false;
                  }
                  if (_plannedRoute.length < 2 && !_plannedRouteFetching) {
                    _plannedRouteFetching = true;
                    RoadRouteService.instance
                        .fetchRouteBetween(startLoc, destLoc)
                        .then((pts) {
                      if (mounted && pts.length >= 2) {
                        setState(() => _plannedRoute = pts);
                      }
                      _plannedRouteFetching = false;
                    });
                  }
                }
              }
              // The puck always shows the real (animated) GPS position.
              final busDisplayLoc = animatedBusLoc;
              final hasEstablishedRoute = _plannedRoute.length >= 2;
              return FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: busLoc,
                  initialZoom: widget.initialZoom,
                  minZoom: 4.0,
                  maxZoom: 19.0,
                  onPositionChanged: (camera, hasGesture) {
                    if (hasGesture) {
                      _userInteracted = true;
                      widget.onUserPan?.call();
                    }
                  },
                  interactionOptions: InteractionOptions(
                    flags: widget.isInteractive
                        ? InteractiveFlag.all
                        : InteractiveFlag.none,
                  ),
                ),
                children: [
                  // Dynamic Tile Layer (Google Roadmap / Satellite / OSM)
                  TileLayer(
                    urlTemplate: _getTileUrl(),
                    userAgentPackageName: 'com.intelliattend.parent',
                    maxZoom: 19,
                    tileProvider: NetworkTileProvider(),
                  ),

                  // Stable road route origin -> destination (fetched once per
                  // trip). Blue line shrinks as the bus approaches destination.
                  if (_plannedRoute.length >= 2)
                    PolylineLayer(
                      polylines: buildGoogleRoadPolylines(
                        remainingRouteFromBus(_plannedRoute, busDisplayLoc),
                      ),
                    ),

                  // Google Maps-style spots: Origin Pickup, Destination, Live Bus
                  MarkerLayer(
                    markers: [
                      if (startLoc != null)
                        Marker(
                          point: startLoc,
                          width: 24,
                          height: 24,
                          child: const GooglePickupSpotMarker(size: 24),
                        ),
                      if (destLoc != null)
                        Marker(
                          point: destLoc,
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
                        point: busDisplayLoc,
                        width: 68,
                        height: 68,
                        child: AnimatedBuilder(
                          animation: _pulseAnimation,
                          builder: (context, _) => GoogleLiveBusPuck(
                            pulseValue: _pulseAnimation.value,
                            bearingDegrees: _bearingDegrees,
                            isMoving: hasEstablishedRoute &&
                                widget.transit.isVehicleMoving,
                            puckSize: 38,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),

          // 2. Map Provider Badge (Only shown if controls are enabled)
          if (widget.showControls)
            Positioned(
              left: 10,
              bottom: 10,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.15),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.public_rounded,
                        size: 11, color: Color(0xFF2DD4BF)),
                    const SizedBox(width: 4),
                    Text(
                      _tileProviderLabel(),
                      style: GoogleFonts.inter(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // 3. Floating Interactive Controls (Only shown if showControls is true)
          if (widget.showControls)
            Positioned(
              right: 10,
              bottom: 10,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Recenter on bus
                  _buildMapControlBtn(
                    icon: Icons.my_location_rounded,
                    onTap: _recenterOnBus,
                    tooltip: 'Center on Bus',
                    isPrimary: true,
                  ),
                  const SizedBox(height: 6),

                  // Zoom controls group
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF121212) : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : const Color(0xFFCBD5E1),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black
                              .withValues(alpha: isDark ? 0.35 : 0.1),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        _buildSmallIconButton(
                          icon: Icons.add_rounded,
                          onTap: _zoomIn,
                          tooltip: 'Zoom In',
                          isDark: isDark,
                        ),
                        Divider(
                          height: 1,
                          thickness: 0.8,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.1)
                              : const Color(0xFFE2E8F0),
                        ),
                        _buildSmallIconButton(
                          icon: Icons.remove_rounded,
                          onTap: _zoomOut,
                          tooltip: 'Zoom Out',
                          isDark: isDark,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Toggle Tile Provider (Google / Satellite / OSM)
                  _buildMapControlBtn(
                    icon: Icons.layers_outlined,
                    onTap: _toggleTileProvider,
                    tooltip: 'Switch Map Layer',
                    isDark: isDark,
                  ),

                  // Fullscreen Map Button
                  if (widget.onFullscreenTap != null) ...[
                    const SizedBox(height: 6),
                    _buildMapControlBtn(
                      icon: Icons.open_in_full_rounded,
                      onTap: widget.onFullscreenTap!,
                      tooltip: 'Fullscreen Map',
                      isDark: isDark,
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMapControlBtn({
    required IconData icon,
    required VoidCallback onTap,
    required String tooltip,
    bool isPrimary = false,
    bool isDark = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: isPrimary
                ? const Color(0xFF2DD4BF)
                : (isDark ? const Color(0xFF121212) : Colors.white),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isPrimary
                  ? const Color(0xFF2DD4BF)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : const Color(0xFFCBD5E1)),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(
            icon,
            size: 19,
            color: isPrimary ? Colors.black : const Color(0xFF2DD4BF),
          ),
        ),
      ),
    );
  }

  Widget _buildSmallIconButton({
    required IconData icon,
    required VoidCallback onTap,
    required String tooltip,
    required bool isDark,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 36,
          height: 32,
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 18,
            color: isDark ? Colors.white70 : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }
}
