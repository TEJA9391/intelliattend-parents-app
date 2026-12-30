import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Freshness of the last accepted fix.
enum RouteProgressFreshness { fresh, stale, lost }

/// Immutable snapshot of bus progress along a route polyline.
class RouteProgress {
  const RouteProgress({
    required this.position,
    required this.distanceAlongM,
    required this.percent,
    required this.remainingM,
    this.etaSeconds,
    required this.freshness,
    required this.lastFixAt,
    required this.lastSeq,
    this.totalDistanceM = 0,
  });

  /// Position snapped to the nearest point on the route (or real position if
  /// off-route). Never null once a progress has been computed.
  final LatLng position;

  /// Distance travelled along the route from the start, in metres.
  final double distanceAlongM;

  /// Fraction of the route completed, clamped to [0, 1].
  final double percent;

  /// Remaining distance to the end of the route, in metres.
  final double remainingM;

  /// Estimated seconds to arrival, or null when unknown/unreliable.
  final double? etaSeconds;

  final RouteProgressFreshness freshness;
  final DateTime lastFixAt;
  final int lastSeq;

  /// Total route length in metres.
  final double totalDistanceM;

  RouteProgress copyWith({
    LatLng? position,
    double? distanceAlongM,
    double? percent,
    double? remainingM,
    double? etaSeconds,
    bool clearEta = false,
    RouteProgressFreshness? freshness,
    DateTime? lastFixAt,
    int? lastSeq,
    double? totalDistanceM,
  }) {
    return RouteProgress(
      position: position ?? this.position,
      distanceAlongM: distanceAlongM ?? this.distanceAlongM,
      percent: percent ?? this.percent,
      remainingM: remainingM ?? this.remainingM,
      etaSeconds: clearEta ? null : (etaSeconds ?? this.etaSeconds),
      freshness: freshness ?? this.freshness,
      lastFixAt: lastFixAt ?? this.lastFixAt,
      lastSeq: lastSeq ?? this.lastSeq,
      totalDistanceM: totalDistanceM ?? this.totalDistanceM,
    );
  }
}

/// A GPS fix fed into the engine.
class RouteFix {
  const RouteFix({
    required this.lat,
    required this.lng,
    this.seq,
    this.timestamp,
    this.speedMps,
    this.accuracyM,
  });

  final double lat;
  final double lng;
  final int? seq;
  final DateTime? timestamp;
  final double? speedMps;
  final double? accuracyM;

  LatLng get latLng => LatLng(lat, lng);
}

/// Pure-Dart, unit-testable route progress engine.
///
/// Given a route polyline and a stream of GPS fixes, computes the bus's
/// position along the route, percent complete, remaining distance and ETA.
///
/// Rules:
/// - Snap each fix to the nearest route segment, searching near the last
///   known progress (not globally) to avoid parallel-road snapping.
/// - Reject stale fixes (timestamp <= last accepted timestamp).
/// - Reject out-of-order fixes (seq < last accepted seq).
/// - Reject outliers (accuracy > [maxAccuracyM], or implied speed > [maxSpeedMps]).
/// - Never move backwards beyond [backwardToleranceM].
/// - Hold the last good position when fixes stop; mark freshness.
/// - Off-route: if the fix is farther than [offRouteThresholdM] from the route
///   for [offRouteHoldSeconds], report the real position without snapping.
class RouteProgressEngine {
  RouteProgressEngine({
    required this.route,
    this.maxAccuracyM = 50.0,
    this.maxSpeedMps = 40.0, // ~144 km/h
    this.backwardToleranceM = 10.0,
    this.offRouteThresholdM = 80.0,
    this.staleAfterSeconds = 30,
    this.lostAfterSeconds = 120,
    this.searchWindowSegments = 8,
  }) : _totalDistance = _computeRouteLength(route);

  final List<LatLng> route;
  final double maxAccuracyM;
  final double maxSpeedMps;
  final double backwardToleranceM;
  final double offRouteThresholdM;
  final int staleAfterSeconds;
  final int lostAfterSeconds;
  final int searchWindowSegments;

  final double _totalDistance;

  RouteProgress? _last;
  int _lastSeq = -1;
  DateTime? _lastTimestamp;
  DateTime? _offRouteSince;
  bool _offRoute = false;

  /// Total route length in metres.
  double get totalDistanceM => _totalDistance;

  /// Last computed progress, or null if no fix accepted yet.
  RouteProgress? get lastProgress => _last;

  /// Feed a new fix. Returns the (possibly unchanged) progress, or null if
  /// the fix was rejected or no route exists.
  RouteProgress? update(RouteFix fix, {DateTime? now}) {
    now ??= DateTime.now();
    if (route.length < 2) return _last;

    // --- staleness / ordering guards ---
    if (_lastTimestamp != null && fix.timestamp != null) {
      if (!fix.timestamp!.isAfter(_lastTimestamp!)) {
        // Stale or duplicate timestamp — reject.
        return _holdOrMarkStale(now);
      }
    }
    if (fix.seq != null && _lastSeq >= 0) {
      if (fix.seq! < _lastSeq) {
        // Out of order — reject.
        return _holdOrMarkStale(now);
      }
    }

    // --- accuracy gate ---
    if (fix.accuracyM != null && fix.accuracyM! > maxAccuracyM) {
      return _holdOrMarkStale(now);
    }

    // --- implied speed gate ---
    if (_last != null && fix.timestamp != null && _lastTimestamp != null) {
      final dt = fix.timestamp!.difference(_lastTimestamp!).inMilliseconds / 1000.0;
      if (dt > 0) {
        final dist = _haversine(_last!.position, fix.latLng);
        final impliedSpeed = dist / dt;
        if (impliedSpeed > maxSpeedMps) {
          return _holdOrMarkStale(now);
        }
      }
    }

    // --- off-route detection ---
    final nearest = _nearestPointOnRoute(fix.latLng, _last);
    final distToRoute = nearest.distanceM;
    if (distToRoute > offRouteThresholdM) {
      _offRouteSince ??= now;
      if (now.difference(_offRouteSince!).inSeconds >= 3) {
        _offRoute = true;
      }
    } else {
      _offRouteSince = null;
      _offRoute = false;
    }

    // --- monotonic progress (never move backwards beyond tolerance) ---
    double newDistanceAlong = nearest.distanceAlongM;
    if (_last != null) {
      if (newDistanceAlong < _last!.distanceAlongM - backwardToleranceM) {
        // Reject backward jump.
        return _holdOrMarkStale(now);
      }
      if (newDistanceAlong < _last!.distanceAlongM) {
        newDistanceAlong = _last!.distanceAlongM; // clamp
      }
    }

    // --- ETA ---
    double? eta;
    if (fix.speedMps != null && fix.speedMps! > 0.5) {
      final remaining = (_totalDistance - newDistanceAlong).clamp(0.0, _totalDistance);
      eta = remaining / fix.speedMps!;
    }

    final percent = _totalDistance > 0
        ? (newDistanceAlong / _totalDistance).clamp(0.0, 1.0)
        : 0.0;
    final remaining = (_totalDistance - newDistanceAlong).clamp(0.0, _totalDistance);

    final position = _offRoute ? fix.latLng : nearest.point;

    final progress = RouteProgress(
      position: position,
      distanceAlongM: newDistanceAlong,
      percent: percent,
      remainingM: remaining,
      etaSeconds: eta,
      freshness: RouteProgressFreshness.fresh,
      lastFixAt: fix.timestamp ?? now,
      lastSeq: fix.seq ?? (_lastSeq + 1),
      totalDistanceM: _totalDistance,
    );

    _last = progress;
    if (fix.seq != null) _lastSeq = fix.seq!;
    if (fix.timestamp != null) _lastTimestamp = fix.timestamp;
    return progress;
  }

  /// Returns the last progress with updated freshness, or null if none.
  RouteProgress? _holdOrMarkStale(DateTime now) {
    if (_last == null) return null;
    final age = now.difference(_last!.lastFixAt).inSeconds;
    RouteProgressFreshness f;
    if (age >= lostAfterSeconds) {
      f = RouteProgressFreshness.lost;
    } else if (age >= staleAfterSeconds) {
      f = RouteProgressFreshness.stale;
    } else {
      f = RouteProgressFreshness.fresh;
    }
    if (f != _last!.freshness) {
      _last = _last!.copyWith(freshness: f);
    }
    return _last;
  }

  /// Call when no new fix has arrived. Updates freshness only.
  RouteProgress? tick(DateTime now) {
    if (_last == null) return null;
    final age = now.difference(_last!.lastFixAt).inSeconds;
    RouteProgressFreshness f;
    if (age >= lostAfterSeconds) {
      f = RouteProgressFreshness.lost;
    } else if (age >= staleAfterSeconds) {
      f = RouteProgressFreshness.stale;
    } else {
      f = RouteProgressFreshness.fresh;
    }
    if (f != _last!.freshness) {
      _last = _last!.copyWith(freshness: f);
    }
    return _last;
  }

  /// Reset engine state (new trip).
  void reset() {
    _last = null;
    _lastSeq = -1;
    _lastTimestamp = null;
    _offRouteSince = null;
    _offRoute = false;
  }

  // ---- helpers ----

  static double _computeRouteLength(List<LatLng> route) {
    if (route.length < 2) return 0;
    var total = 0.0;
    for (var i = 1; i < route.length; i++) {
      total += _haversine(route[i - 1], route[i]);
    }
    return total;
  }

  static double _haversine(LatLng a, LatLng b) {
    const r = 6371000.0;
    final dLat = (b.latitude - a.latitude) * (math.pi / 180.0);
    final dLng = (b.longitude - a.longitude) * (math.pi / 180.0);
    final sinLat = math.sin(dLat / 2);
    final sinLng = math.sin(dLng / 2);
    final aa = sinLat * sinLat +
        math.cos(a.latitude * (math.pi / 180.0)) *
            math.cos(b.latitude * (math.pi / 180.0)) *
            sinLng *
            sinLng;
    return r * 2 * math.atan2(math.sqrt(aa), math.sqrt(1 - aa));
  }

  /// Nearest point on route to [point], searching near last progress.
  _NearestResult _nearestPointOnRoute(LatLng point, RouteProgress? last) {
    if (route.length < 2) {
      return _NearestResult(point, 0, 0);
    }
    // Determine search start segment index.
    int startIdx = 0;
    if (last != null && _totalDistance > 0) {
      // Find segment containing last progress.
      var acc = 0.0;
      for (var i = 1; i < route.length; i++) {
        final segLen = _haversine(route[i - 1], route[i]);
        if (acc + segLen >= last.distanceAlongM) {
          startIdx = (i - 1).clamp(0, route.length - 2);
          break;
        }
        acc += segLen;
      }
    }
    final endIdx = (startIdx + searchWindowSegments).clamp(0, route.length - 1);

    var bestDist = double.infinity;
    LatLng bestPoint = route[startIdx];
    double bestAlong = 0;
    var bestSeg = startIdx;

    for (var i = startIdx; i < endIdx && i < route.length - 1; i++) {
      final a = route[i];
      final b = route[i + 1];
      final proj = _projectOntoSegment(point, a, b);
      final d = _haversine(point, proj.point);
      if (d < bestDist) {
        bestDist = d;
        bestPoint = proj.point;
        bestSeg = i;
        // distance along = sum of segments before + projection fraction.
        var acc = 0.0;
        for (var j = 1; j <= i; j++) {
          acc += _haversine(route[j - 1], route[j]);
        }
        bestAlong = acc + proj.fraction * _haversine(a, b);
      }
    }

    // Fallback: if nothing found in window, search whole route.
    if (bestDist == double.infinity) {
      for (var i = 0; i < route.length - 1; i++) {
        final a = route[i];
        final b = route[i + 1];
        final proj = _projectOntoSegment(point, a, b);
        final d = _haversine(point, proj.point);
        if (d < bestDist) {
          bestDist = d;
          bestPoint = proj.point;
          bestSeg = i;
          var acc = 0.0;
          for (var j = 1; j <= i; j++) {
            acc += _haversine(route[j - 1], route[j]);
          }
          bestAlong = acc + proj.fraction * _haversine(a, b);
        }
      }
    }

    return _NearestResult(bestPoint, bestAlong, bestDist);
  }

  static _Projection _projectOntoSegment(LatLng p, LatLng a, LatLng b) {
    // Equirectangular projection for small segments.
    final cosLat = math.cos((a.latitude + b.latitude) * math.pi / 360.0);
    final ax = a.longitude * cosLat;
    final ay = a.latitude;
    final bx = b.longitude * cosLat;
    final by = b.latitude;
    final px = p.longitude * cosLat;
    final py = p.latitude;

    final dx = bx - ax;
    final dy = by - ay;
    final lenSq = dx * dx + dy * dy;
    if (lenSq == 0) {
      return _Projection(a, 0.0);
    }
    var t = ((px - ax) * dx + (py - ay) * dy) / lenSq;
    t = t.clamp(0.0, 1.0);
    final projLat = a.latitude + t * (b.latitude - a.latitude);
    final projLng = a.longitude + t * (b.longitude - a.longitude);
    return _Projection(LatLng(projLat, projLng), t);
  }
}

class _NearestResult {
  const _NearestResult(this.point, this.distanceAlongM, this.distanceM);
  final LatLng point;
  final double distanceAlongM;
  final double distanceM;
}

class _Projection {
  const _Projection(this.point, this.fraction);
  final LatLng point;
  final double fraction;
}