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
    _isFetching = false;
    _cachedRoute = const <LatLng>[];
  }

  /// Synchronously returns the current road polyline to display between [start]
  /// and [animatedBus], scheduling an asynchronous OSRM refresh toward
  /// [targetBus] (defaults to [animatedBus]) when needed.
  ///
  /// Returns an empty list if [animatedBus] is within [minDisplayMeters] of
  /// [start], preventing noisy stationary GPS trails.
  List<LatLng> getRouteOrFallback(
    LatLng start,
    LatLng animatedBus, {
    LatLng? targetBus,
    VoidCallback? onUpdated,
  }) {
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

    if (!_isFetching &&
        (startMoved ||
            _cachedRoute.isEmpty ||
            (busMovedEnough && cooldownElapsed))) {
      _triggerOsrmFetch(start, liveTarget, onUpdated: onUpdated);
    }

    if (_cachedRoute.length >= 2 && !startMoved) {
      // Only extend the cached road geometry if the bus has traveled past the
      // cached target; avoids backtracking while tweening toward liveTarget.
      final distCachedToAnimated =
          approxMetersBetween(_cachedRoute.last, animatedBus);
      if (_lastFetchedBus != null &&
          approxMetersBetween(start, animatedBus) >
              approxMetersBetween(start, _lastFetchedBus!) &&
          distCachedToAnimated > 5.0) {
        return <LatLng>[..._cachedRoute, animatedBus];
      }
      return _cachedRoute;
    }

    // Clean 2-point fallback while OSRM resolves or device is offline.
    return <LatLng>[start, animatedBus];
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
