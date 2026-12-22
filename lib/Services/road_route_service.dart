import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Fetches and caches throttled road-following polylines between the pickup
/// spot and the moving bus using OSRM's public GeoJSON driving route API.
///
/// Stationary GPS jitter (< 15 m from pickup) returns no line at all so indoor
/// drift never draws noisy zigzag trails. Once the vehicle moves >= 15 m from
/// the pickup spot, a Google Maps-style road route is returned (with a clean
/// 2-point direct fallback while loading or offline).
class RoadRouteService {
  RoadRouteService._({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 6),
              ),
            );

  @visibleForTesting
  factory RoadRouteService.withDio(Dio dio) => RoadRouteService._(dio: dio);

  static final RoadRouteService instance = RoadRouteService._();

  /// Minimum distance from pickup before drawing any route line at all.
  static const double minDisplayMeters = 15.0;

  /// Minimum destination delta before re-querying OSRM for an updated road path.
  static const double refetchMoveThresholdMeters = 25.0;

  /// Minimum delay between OSRM requests.
  static const Duration minFetchInterval = Duration(seconds: 4);

  final Dio _dio;

  LatLng? _lastStart;
  LatLng? _lastFetchedBus;
  DateTime? _lastFetchAt;
  String? _lastTripId;
  bool _isFetching = false;
  List<LatLng> _cachedRoute = const <LatLng>[];

  /// Approximate ground distance in meters using equirectangular projection.
  static double approxMetersBetween(LatLng a, LatLng b) {
    const earthRadiusMeters = 6371000.0;
    final avgLatRad = ((a.latitude + b.latitude) * 0.5) * (pi / 180.0);
    final dLat = (b.latitude - a.latitude) * (pi / 180.0);
    final dLng = (b.longitude - a.longitude) * (pi / 180.0) * cos(avgLatRad);
    return earthRadiusMeters * sqrt(dLat * dLat + dLng * dLng);
  }

  /// Parses OSRM `/route/v1/driving/...` JSON (`routes[0].geometry.coordinates`)
  /// from GeoJSON `[lng, lat]` pairs into `[LatLng(lat, lng)]`.
  static List<LatLng> parseOsrmGeoJson(dynamic data) {
    if (data is! Map<String, dynamic>) return const <LatLng>[];
    final routes = data['routes'];
    if (routes is! List || routes.isEmpty) return const <LatLng>[];
    final firstRoute = routes.first;
    if (firstRoute is! Map<String, dynamic>) return const <LatLng>[];
    final geometry = firstRoute['geometry'];
    if (geometry is! Map<String, dynamic>) return const <LatLng>[];
    final coords = geometry['coordinates'];
    if (coords is! List) return const <LatLng>[];

    final parsed = <LatLng>[];
    for (final item in coords) {
      if (item is List && item.length >= 2) {
        final lng = (item[0] as num?)?.toDouble();
        final lat = (item[1] as num?)?.toDouble();
        if (lat != null && lng != null) {
          parsed.add(LatLng(lat, lng));
        }
      }
    }
    return parsed;
  }

  /// Clears any cached route state (useful for unit tests or session resets).
  void reset() {
    _lastStart = null;
    _lastFetchedBus = null;
    _lastFetchAt = null;
    _lastTripId = null;
    _isFetching = false;
    _cachedRoute = const <LatLng>[];
  }

  /// Synchronously returns the current road polyline to display between [start]
  /// and [animatedBus], scheduling an asynchronous OSRM refresh toward
  /// [targetBus] (defaults to [animatedBus]) when needed.
  ///
  /// Returns an empty list if [animatedBus] is within [minDisplayMeters] of
  /// [start], preventing noisy stationary GPS trails.
  ///
  /// When [isMoving] is true the returned road line always ends exactly at
  /// the moving bus ([animatedBus]): cached OSRM geometry beyond the bus is
  /// trimmed and a short final segment reaches the puck when the bus has
  /// moved past the last fetched OSRM target. When halted, the cached road
  /// line is returned unchanged so it stays on screen. Passing a new
  /// [tripId] discards the previous trip's cached line.
  List<LatLng> getRouteOrFallback(
    LatLng start,
    LatLng animatedBus, {
    LatLng? targetBus,
    VoidCallback? onUpdated,
    String? tripId,
    bool isMoving = false,
  }) {
    // A new trip must never inherit the previous trip's cached road line.
    if (tripId != null && tripId.isNotEmpty) {
      if (_lastTripId != null && _lastTripId != tripId) {
        reset();
      }
      _lastTripId = tripId;
    }
    final liveTarget = targetBus ?? animatedBus;
    final metersFromStart = approxMetersBetween(start, animatedBus);
    final targetMetersFromStart = approxMetersBetween(start, liveTarget);

    if (metersFromStart < minDisplayMeters &&
        targetMetersFromStart < minDisplayMeters) {
      return const <LatLng>[];
    }

    // Even when a long jump starts tweening from near startLoc, suppress
    // sub-15m jitter stubs until the animated puck separates cleanly.
    if (metersFromStart < minDisplayMeters) {
      return const <LatLng>[];
    }

    final startMoved = _lastStart == null ||
        approxMetersBetween(_lastStart!, start) >= refetchMoveThresholdMeters;
    final busMovedEnough = _lastFetchedBus == null ||
        approxMetersBetween(_lastFetchedBus!, liveTarget) >=
            refetchMoveThresholdMeters;
    final cooldownElapsed = _lastFetchAt == null ||
        DateTime.now().difference(_lastFetchAt!) >= minFetchInterval;

    // Throttle retries as well: while OSRM is failing/offline the fallback
    // must stay a clean [start, bus] line instead of refetching on every
    // rebuild. A moved start (new pickup/trip origin) refetches immediately.
    final needsFetch = startMoved || _cachedRoute.isEmpty || busMovedEnough;
    if (!_isFetching && needsFetch && (startMoved || cooldownElapsed)) {
      _triggerOsrmFetch(start, liveTarget, onUpdated: onUpdated);
    }

    if (_cachedRoute.length >= 2 && !startMoved) {
      if (!isMoving) return _cachedRoute;
      return _endAtBus(_cachedRoute, animatedBus);
    }

    // Clean 2-point fallback while OSRM resolves or device is offline.
    return <LatLng>[start, animatedBus];
  }

  /// Returns [route] trimmed/extended so it ends exactly at the moving
  /// [bus]: points past the bus are dropped (no overshoot or backtracking
  /// over the puck) and the final segment connects the road geometry to
  /// the bus when it has travelled beyond the last fetched OSRM target.
  static List<LatLng> _endAtBus(List<LatLng> route, LatLng bus) {
    var closestIndex = 0;
    var closestMeters = double.infinity;
    for (var i = 0; i < route.length; i++) {
      final meters = approxMetersBetween(route[i], bus);
      if (meters < closestMeters) {
        closestMeters = meters;
        closestIndex = i;
      }
    }
    final kept = route.sublist(0, closestIndex + 1);
    if (kept.length >= 2 && closestMeters <= 2.0) {
      return <LatLng>[...kept.sublist(0, kept.length - 1), bus];
    }
    if (kept.length == 1) {
      return <LatLng>[kept.first, bus];
    }
    return <LatLng>[...kept, bus];
  }

  void _triggerOsrmFetch(
    LatLng start,
    LatLng bus, {
    VoidCallback? onUpdated,
  }) {
    _isFetching = true;
    _lastStart = start;
    _lastFetchedBus = bus;
    _lastFetchAt = DateTime.now();

    unawaited(_fetchAndCache(start, bus, onUpdated: onUpdated));
  }

  /// Fetches a road route between [start] and [end] without touching the
  /// live-tracking cache. Returns the parsed polyline or an empty list on
  /// failure. Useful for planned routes (pickup -> destination).
  Future<List<LatLng>> fetchRouteBetween(LatLng start, LatLng end) async {
    try {
      final url = 'https://router.project-osrm.org/route/v1/driving/'
          '${start.longitude},${start.latitude};'
          '${end.longitude},${end.latitude}'
          '?overview=full&geometries=geojson';
      final response = await _dio.get<dynamic>(url);
      final parsed = parseOsrmGeoJson(response.data);
      debugPrint(
          '[RoadRoute] fetchRouteBetween ${start.latitude},${start.longitude} -> ${end.latitude},${end.longitude} pts=${parsed.length} first=${parsed.isEmpty ? '-' : '${parsed.first.latitude},${parsed.first.longitude}'} last=${parsed.isEmpty ? '-' : '${parsed.last.latitude},${parsed.last.longitude}'}');
      return parsed.length >= 2 ? parsed : const <LatLng>[];
    } catch (e) {
      debugPrint('[RoadRouteService] fetchRouteBetween fallback: $e');
      return const <LatLng>[];
    }
  }

  Future<void> _fetchAndCache(
    LatLng start,
    LatLng bus, {
    VoidCallback? onUpdated,
  }) async {
    try {
      final url = 'https://router.project-osrm.org/route/v1/driving/'
          '${start.longitude},${start.latitude};'
          '${bus.longitude},${bus.latitude}'
          '?overview=full&geometries=geojson';

      final response = await _dio.get<dynamic>(url);
      final parsed = parseOsrmGeoJson(response.data);
      if (parsed.length >= 2) {
        _cachedRoute = parsed;
        onUpdated?.call();
      }
    } catch (e) {
      debugPrint('[RoadRouteService] OSRM fetch fallback to direct line: $e');
    } finally {
      _isFetching = false;
    }
  }
}
