import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../../../Theme/app_theme.dart';
import '../Models/parent_models.dart';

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
    with SingleTickerProviderStateMixin {
  late final MapController _mapController;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _pulseAnimation = CurvedAnimation(parent: _pulseController, curve: Curves.easeOutQuad);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _mapController.move(_getBusLocation(), 15.5);
      }
    });
  }

  @override
  void dispose() {
    _mapController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  List<LatLng> _getRoutePoints() {
    return widget.transit.routePoints.map((p) => LatLng(p[0], p[1])).toList();
  }

  LatLng _getBusLocation() {
    final pos = widget.transit.liveBusPosition;
    return LatLng(pos.$1, pos.$2);
  }

  double _distance(LatLng a, LatLng b) {
    final dx = (b.longitude - a.longitude) *
        cos((a.latitude + b.latitude) * pi / 360);
    final dy = b.latitude - a.latitude;
    return sqrt(dx * dx + dy * dy);
  }

  double _bearing(LatLng from, LatLng to) {
    final lat1 = from.latitude * pi / 180;
    final lat2 = to.latitude * pi / 180;
    final dLon = (to.longitude - from.longitude) * pi / 180;
    final y = sin(dLon) * cos(lat2);
    final x = cos(lat1) * sin(lat2) -
        sin(lat1) * cos(lat2) * cos(dLon);
    return (atan2(y, x) * 180 / pi + 360) % 360;
  }

  double _busRotation() {
    final points = _getRoutePoints();
    final bus = _getBusLocation();
    if (points.length < 2) return 0;
    LatLng target = points.last;
    double bestDist = double.infinity;
    for (final p in points) {
      final d = _distance(bus, p);
      if (d > 0.0003 && d < bestDist) {
        bestDist = d;
        target = p;
      }
    }
    return _bearing(bus, target);
  }

  @override
  Widget build(BuildContext context) {
    final busLoc = _getBusLocation();
    final routePoints = _getRoutePoints();
    final rotation = _busRotation();

    return ClipRRect(
      borderRadius: BorderRadius.circular(14.8),
      clipBehavior: Clip.antiAliasWithSaveLayer,
      child: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: busLoc,
              initialZoom: 15.0,
              minZoom: 4.0,
              maxZoom: 19.0,
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
            ),
            children: [
              TileLayer(
                urlTemplate:
                    'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                userAgentPackageName: 'com.intelliattend.parent',
                maxZoom: 19,
                tileProvider: NetworkTileProvider(),
              ),
              if (routePoints.length >= 2) ...[
                // Route glow
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: routePoints,
                      color: const Color(0xFF2DD4BF).withValues(alpha: 0.22),
                      strokeWidth: 10,
                    ),
                  ],
                ),
                // Crisp route line
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: routePoints,
                      color: const Color(0xFF2DD4BF),
                      strokeWidth: 3.5,
                    ),
                  ],
                ),
              ],
              MarkerLayer(
                markers: [
                  if (routePoints.isNotEmpty) ...[
                    // Pickup / boarded pin
                    Marker(
                      point: routePoints.first,
                      width: 30,
                      height: 30,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Center(
                          child: Icon(Icons.person_pin_circle_rounded,
                              color: Colors.white, size: 16),
                        ),
                      ),
                    ),
                    // Destination pin
                    Marker(
                      point: routePoints.last,
                      width: 30,
                      height: 30,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF2DD4BF),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Center(
                          child: Icon(Icons.school_rounded,
                              color: Colors.white, size: 16),
                        ),
                      ),
                    ),
                  ],
                  // Live animated bus marker
                  Marker(
                    point: busLoc,
                    width: 62,
                    height: 62,
                    child: AnimatedBuilder(
                      animation: _pulseAnimation,
                      builder: (context, _) {
                        return Transform.rotate(
                          angle: rotation * pi / 180,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 42 + (_pulseAnimation.value * 26),
                                height: 42 + (_pulseAnimation.value * 26),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF10B981)
                                      .withValues(alpha:
                                          (1.0 - _pulseAnimation.value) * 0.5),
                                ),
                              ),
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF14B8A6),
                                      Color(0xFF2DD4BF)
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  border:
                                      Border.all(color: Colors.white, width: 2.5),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF2DD4BF)
                                          .withValues(alpha: 0.5),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: const Center(
                                  child: Icon(
                                    Icons.directions_bus_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xFF10B981),
                                    border:
                                        Border.all(color: Colors.white, width: 1.5),
                                  ),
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
            ],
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
                    color: (widget.isDark
                            ? const Color(0xFF18181B)
                            : Colors.white)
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
