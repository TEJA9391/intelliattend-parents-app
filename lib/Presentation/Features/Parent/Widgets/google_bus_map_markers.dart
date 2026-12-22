import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import '../Models/parent_models.dart';

/// Formats speed in km/h cleanly (integer when whole, 1 decimal otherwise).
String formatBusSpeedKmh(double speedKph) {
  final safe = speedKph.isFinite && speedKph > 0 ? speedKph : 0.0;
  if ((safe - safe.roundToDouble()).abs() < 0.05) {
    return safe.round().toString();
  }
  return safe.toStringAsFixed(1);
}

/// Computes compass bearing in degrees `[0, 360)` from [from] to [to].
double computeBearingDegrees(LatLng from, LatLng to) {
  final lat1 = from.latitude * pi / 180;
  final lat2 = to.latitude * pi / 180;
  final dLon = (to.longitude - from.longitude) * pi / 180;
  final y = sin(dLon) * cos(lat2);
  final x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon);
  return (atan2(y, x) * 180 / pi + 360) % 360;
}

/// Approximate angular degree distance squared/Euclidean for small-scale deltas.
double approxDegreeDistance(LatLng a, LatLng b) {
  final dx =
      (b.longitude - a.longitude) * cos((a.latitude + b.latitude) * pi / 360);
  final dy = b.latitude - a.latitude;
  return sqrt(dx * dx + dy * dy);
}

/// Resolves the canonical pickup/origin spot for a live bus trip, ignoring `(0, 0)`.
LatLng? resolvePickupSpot(StudentBusTransit transit) {
  if (transit.pickupLat != null &&
      transit.pickupLng != null &&
      (transit.pickupLat!.abs() > 0.0001 ||
          transit.pickupLng!.abs() > 0.0001)) {
    return LatLng(transit.pickupLat!, transit.pickupLng!);
  }
  if (transit.routePoints.isNotEmpty) {
    final first = transit.routePoints.first;
    if (first.length >= 2) {
      return LatLng(first[0], first[1]);
    }
  }
  return null;
}

/// Resolves the canonical destination spot for a live bus trip, ignoring `(0, 0)`.
/// Dest coordinates come from the server or the local fallback (campus/home).
LatLng? resolveDestinationSpot(StudentBusTransit transit) {
  final lat = transit.destLat;
  final lng = transit.destLng;
  if (lat.abs() > 0.0001 || lng.abs() > 0.0001) {
    return LatLng(lat, lng);
  }
  return null;
}

/// Destination marker (red Google Maps-style pin) with a campus/home label.
class GoogleDestinationMarker extends StatelessWidget {
  final String label;
  final double size;

  const GoogleDestinationMarker({
    super.key,
    required this.label,
    this.size = 30,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1F2937),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Icon(
          Icons.location_pin,
          color: const Color(0xFFEA4335),
          size: size,
          shadows: [
            Shadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
      ],
    );
  }
}

/// Google Maps-style blue road casing + inner stroke rendered beneath markers.
/// Returns the remaining route from the bus's nearest point on [route] to the
/// destination (end of route). Used to "shrink" the blue line as the bus
/// approaches. Pure local math — no network, no refetch.
List<LatLng> remainingRouteFromBus(List<LatLng> route, LatLng bus) {
  if (route.length < 2) return route;
  // Find nearest segment.
  var bestIdx = 0;
  var bestT = 0.0;
  var bestDist = double.infinity;
  for (var i = 0; i < route.length - 1; i++) {
    final a = route[i];
    final b = route[i + 1];
    final dx = b.longitude - a.longitude;
    final dy = b.latitude - a.latitude;
    final len2 = dx * dx + dy * dy;
    double t = 0.0;
    if (len2 > 0) {
      t = (((bus.longitude - a.longitude) * dx +
                  (bus.latitude - a.latitude) * dy) /
              len2)
          .clamp(0.0, 1.0);
    }
    final px = a.longitude + dx * t;
    final py = a.latitude + dy * t;
    final ddx = bus.longitude - px;
    final ddy = bus.latitude - py;
    final d = ddx * ddx + ddy * ddy;
    if (d < bestDist) {
      bestDist = d;
      bestIdx = i;
      bestT = t;
    }
  }
  // Don't snap when bus is far off-route (> ~300m in deg^2 approx).
  if (bestDist > 0.00002) return route;
  final a = route[bestIdx];
  final b = route[bestIdx + 1];
  final snapped = LatLng(
    a.latitude + (b.latitude - a.latitude) * bestT,
    a.longitude + (b.longitude - a.longitude) * bestT,
  );
  final out = <LatLng>[snapped];
  for (var i = bestIdx + 1; i < route.length; i++) {
    out.add(route[i]);
  }
  return out.length >= 2 ? out : route;
}

List<Polyline> buildGoogleRoadPolylines(List<LatLng> points) {
  if (points.length < 2) return const <Polyline>[];
  return [
    Polyline(
      points: points,
      strokeWidth: 7.5,
      color: const Color(0xFF1558D6),
      strokeCap: StrokeCap.round,
      strokeJoin: StrokeJoin.round,
    ),
    Polyline(
      points: points,
      strokeWidth: 4.5,
      color: const Color(0xFF4285F4),
      strokeCap: StrokeCap.round,
      strokeJoin: StrokeJoin.round,
    ),
  ];
}

/// Static origin / pickup spot marker styled like a Google Maps start dot.
class GooglePickupSpotMarker extends StatelessWidget {
  final double size;

  const GooglePickupSpotMarker({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(3.5),
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF0F9D58),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Container(
            width: size * 0.26,
            height: size * 0.26,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

/// Google Maps-style live moving vehicle spot with accuracy halo and bearing arrow.
class GoogleLiveBusPuck extends StatelessWidget {
  final double pulseValue;
  final double bearingDegrees;
  final bool isMoving;
  final double puckSize;

  const GoogleLiveBusPuck({
    super.key,
    required this.pulseValue,
    required this.bearingDegrees,
    required this.isMoving,
    this.puckSize = 38,
  });

  @override
  Widget build(BuildContext context) {
    const googleBlue = Color(0xFF1A73E8);
    final haloColor = isMoving ? googleBlue : const Color(0xFF4285F4);

    return Stack(
      alignment: Alignment.center,
      children: [
        // Google Maps style soft accuracy / pulse halo
        Container(
          width: puckSize + 8 + (pulseValue * 18),
          height: puckSize + 8 + (pulseValue * 18),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: haloColor.withValues(alpha: (1.0 - pulseValue) * 0.28),
          ),
        ),
        // Directional heading indicator cone when moving
        if (isMoving)
          Transform.rotate(
            angle: bearingDegrees * pi / 180,
            child: Transform.translate(
              offset: Offset(0, -(puckSize * 0.56)),
              child: const Icon(
                Icons.navigation_rounded,
                size: 15,
                color: googleBlue,
              ),
            ),
          ),
        // Core Google Blue moving puck
        Container(
          width: puckSize,
          height: puckSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: googleBlue,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [
              BoxShadow(
                color: googleBlue.withValues(alpha: 0.42),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Center(
            child: Icon(
              Icons.directions_bus_rounded,
              color: Colors.white,
              size: puckSize * 0.52,
            ),
          ),
        ),
      ],
    );
  }
}

/// Google Maps navigation-style floating Speedometer badge showing live velocity.
class GoogleSpeedometerBadge extends StatelessWidget {
  final double speedKph;
  final bool isMoving;
  final bool isDark;
  final bool compact;

  const GoogleSpeedometerBadge({
    super.key,
    required this.speedKph,
    required this.isMoving,
    required this.isDark,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final bg = (isDark ? const Color(0xFF1E293B) : Colors.white)
        .withValues(alpha: 0.96);
    final accent = isMoving ? const Color(0xFF1A73E8) : const Color(0xFF64748B);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);

    if (compact) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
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
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isMoving
                    ? const Color(0xFF10B981)
                    : const Color(0xFFF59E0B),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '${formatBusSpeedKmh(speedKph)} km/h',
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: textPrimary,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: 68,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent.withValues(alpha: isMoving ? 0.35 : 0.18),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatBusSpeedKmh(speedKph),
            style: GoogleFonts.inter(
              fontSize: 20,
              height: 1.0,
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'km/h',
            style: GoogleFonts.inter(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white60 : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color:
                  (isMoving ? const Color(0xFF10B981) : const Color(0xFFF59E0B))
                      .withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              isMoving ? 'MOVING' : 'HALTED',
              style: GoogleFonts.inter(
                fontSize: 8.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: isMoving
                    ? const Color(0xFF059669)
                    : const Color(0xFFD97706),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Google Maps-style live data freshness pill with a 1-second UI ticker so
/// "Live" -> "Updated Xs ago" -> "Last seen <time>" updates smoothly between frames.
class BusFreshnessBadge extends StatefulWidget {
  final DateTime? lastFixAt;
  final DateTime? lastSeenAt;
  final bool busOnline;
  final bool isDark;
  final bool compact;
  final DateTime Function()? clock;

  const BusFreshnessBadge({
    super.key,
    required this.lastFixAt,
    this.lastSeenAt,
    this.busOnline = true,
    this.isDark = false,
    this.compact = false,
    this.clock,
  });

  @override
  State<BusFreshnessBadge> createState() => _BusFreshnessBadgeState();
}

class _BusFreshnessBadgeState extends State<BusFreshnessBadge> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = (widget.clock ?? DateTime.now)();
    final res = StudentBusTransit.formatFreshnessLabel(
      lastFixAt: widget.lastFixAt,
      lastSeenAt: widget.lastSeenAt,
      busOnline: widget.busOnline,
      now: now,
    );
    final isLive = res.label == 'Live' && !res.isMuted;
    final fg = res.isMuted
        ? (widget.isDark ? Colors.white54 : const Color(0xFF64748B))
        : (isLive
            ? (widget.isDark
                ? const Color(0xFF34D399)
                : const Color(0xFF059669))
            : (widget.isDark
                ? const Color(0xFFFBBF24)
                : const Color(0xFFD97706)));
    final bg = res.isMuted
        ? (widget.isDark
            ? const Color(0xFF1E293B).withValues(alpha: 0.9)
            : const Color(0xFFF1F5F9))
        : fg.withValues(alpha: 0.14);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? 6 : 8,
        vertical: widget.compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        res.label,
        style: GoogleFonts.inter(
          fontSize: widget.compact ? 9.5 : 10.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

double _haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  const earthR = 6371000.0;
  final dLat = (lat2 - lat1) * pi / 180;
  final dLng = (lng2 - lng1) * pi / 180;
  final a = sin(dLat / 2) * sin(dLat / 2) +
      cos(lat1 * pi / 180) *
          cos(lat2 * pi / 180) *
          sin(dLng / 2) *
          sin(dLng / 2);
  return earthR * 2 * atan2(sqrt(a), sqrt(1 - a));
}

/// Track distance in km from counted GPS segments (>= 15 m steps only, so
/// stationary jitter doesn't inflate it). Null when no real track exists.
double? _trackDistanceKm(StudentBusTransit transit) {
  final pts = transit.serverRoutePoints;
  if (pts.length < 2) return null;
  var total = 0.0;
  var last = pts.first;
  for (final p in pts.skip(1)) {
    if (p.length < 2) continue;
    final d = _haversineMeters(last[0], last[1], p[0], p[1]);
    if (d >= 15) {
      total += d;
      last = p;
    }
  }
  return total > 0 ? total / 1000 : null;
}

/// Real distance (km): server field, else straight pickup->live-bus
/// distance, else GPS-track distance.
double? derivedDistanceKm(StudentBusTransit transit) {
  if (transit.distanceKm != null) return transit.distanceKm;
  if (transit.isServerStream && transit.hasValidGps) {
    final pickup = resolvePickupSpot(transit);
    if (pickup != null) {
      final pos = transit.liveBusPosition;
      return _haversineMeters(
              pickup.latitude, pickup.longitude, pos.$1, pos.$2) /
          1000;
    }
  }
  return _trackDistanceKm(transit);
}

/// Real elapsed seconds: server field, else boardedAt -> reachedAt/now.
double? derivedElapsedSec(StudentBusTransit transit) {
  if (transit.elapsedSec != null) return transit.elapsedSec;
  if (!transit.isServerStream && !transit.hasExplicitBoardedAt) return null;
  final end = transit.reachedAt ?? DateTime.now();
  final s = end.difference(transit.boardedAt).inSeconds;
  return s >= 0 ? s.toDouble() : null;
}

/// TEMP demo splits/timeline (keep false in production).
const bool kDemoTripData = false;

/// Splits: server splits win. Otherwise derived from the real GPS track.
List<TripSplit> derivedTripSplits(StudentBusTransit transit) {
  if (transit.splits != null && transit.splits!.isNotEmpty) {
    return transit.splits!;
  }
  if (kDemoTripData) {
    const times = [128, 121, 134, 118, 126, 119, 131, 122, 124, 117, 129, 123];
    return [
      for (var i = 0; i < times.length; i++)
        TripSplit(
            km: i + 1,
            timeSec: times[i].toDouble(),
            avgSpeedKph: 3600 / times[i]),
    ];
  }
  final totalKm = _trackDistanceKm(transit);
  final elapsed = derivedElapsedSec(transit);
  if (totalKm == null || totalKm < 1 || elapsed == null || elapsed <= 0) {
    return const [];
  }
  final perKmSec = elapsed / totalKm;
  final completed = totalKm.floor();
  if (perKmSec <= 0) return const [];
  return [
    for (var i = 1; i <= completed; i++)
      TripSplit(km: i, timeSec: perKmSec, avgSpeedKph: 3600 / perKmSec),
  ];
}

/// Strips a trailing "(lat, lng)" coordinate suffix from a pickup label.
String cleanPickupName(String raw) {
  final cleaned =
      raw.replaceAll(RegExp(r'\s*\(-?\d+\.\d+,\s*-?\d+\.\d+\)\s*$'), '').trim();
  return cleaned.isEmpty ? raw.trim() : cleaned;
}

/// Resolves the pickup place name (local clean fallback; no external API).
Future<String> resolvePickupPlaceName(StudentBusTransit transit) async {
  final base = cleanPickupName(transit.pickupLocation);
  return base.isNotEmpty ? base : 'Pickup Stop';
}

/// Shows the pickup place name (cleaned), updating if transit changes.
class PickupPlaceText extends StatelessWidget {
  final StudentBusTransit transit;
  final TextStyle? style;
  final int? maxLines;

  const PickupPlaceText({
    super.key,
    required this.transit,
    this.style,
    this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    final base = cleanPickupName(transit.pickupLocation);
    final fallback = base.isNotEmpty ? base : 'Pickup Stop';
    return Text(
      fallback,
      style: style,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}
