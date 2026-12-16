import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../Theme/app_theme.dart';
import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import '../Widgets/google_bus_map_markers.dart';

/// Full-screen "Your Timeline" page showing real activity history.
/// Uses only data available from the controller (current trip + notifications).
/// Historical multi-trip data requires a backend endpoint (see SERVER_CHANGES_NEEDED.md).
class ParentTimelineScreen extends StatelessWidget {
  final ChildProfile child;

  const ParentTimelineScreen({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controller = context.watch<ParentController>();
    final transit = controller.childTransit(child.id);
    final notifications = controller.notifications
        .where((n) => n.childId == null || n.childId == child.id)
        .toList();

    // Build real timeline entries from transit + notifications.
    final entries = <_TimelineEntry>[];
    if (transit != null) {
      if (transit.boardedAt != null) {
        entries.add(_TimelineEntry(
          title: 'Boarded ${transit.busNumber}',
          subtitle: transit.pickupLocation.isNotEmpty
              ? 'From ${cleanPickupName(transit.pickupLocation)}'
              : 'Boarded bus',
          time: transit.boardedAt!,
          icon: Icons.directions_bus_rounded,
          color: const Color(0xFF2DD4BF),
        ));
      }
      if (transit.isReached && transit.reachedAt != null) {
        entries.add(_TimelineEntry(
          title: 'Arrived at ${transit.destinationTitle}',
          subtitle: 'Trip completed',
          time: transit.reachedAt!,
          icon: Icons.flag_rounded,
          color: const Color(0xFF10B981),
        ));
      }
      if (transit.deboardedAt != null) {
        entries.add(_TimelineEntry(
          title: 'Deboarded',
          subtitle: 'Safely exited the bus',
          time: transit.deboardedAt!,
          icon: Icons.exit_to_app_rounded,
          color: const Color(0xFF6366F1),
        ));
      }
    }
    for (final n in notifications) {
      entries.add(_TimelineEntry(
        title: n.title,
        subtitle: n.message,
        time: n.timestamp,
        icon: Icons.notifications_rounded,
        color: const Color(0xFF2DD4BF),
      ));
    }
    entries.sort((a, b) => b.time.compareTo(a.time));

    final pickup = transit != null ? resolvePickupSpot(transit) : null;
    final dest = transit != null ? resolveDestinationSpot(transit) : null;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      appBar: AppBar(
        title: const Text('Your Timeline'),
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
        elevation: 0,
      ),
      body: entries.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.timeline_rounded,
                        size: 48,
                        color: isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                    const SizedBox(height: 12),
                    Text(
                      'No activity yet',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Trip history and events will appear here as they happen.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white54 : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Map with recorded route
                if (transit != null &&
                    (pickup != null || dest != null || (transit.serverRoutePoints.isNotEmpty)))
                  Container(
                    height: 220,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : Colors.black.withValues(alpha: 0.08),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: FlutterMap(
                      options: MapOptions(
                        initialCenter: pickup ?? dest ?? const LatLng(15.465, 78.453),
                        initialZoom: 13.0,
                        interactionOptions: const InteractionOptions(
                          flags: InteractiveFlag.all,
                        ),
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}',
                          userAgentPackageName: 'com.intelliattend.parent',
                        ),
                        if (transit.serverRoutePoints.length >= 2)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: transit.serverRoutePoints
                                    .where((p) => p.length >= 2)
                                    .map((p) => LatLng(p[0], p[1]))
                                    .toList(),
                                strokeWidth: 4,
                                color: const Color(0xFF2DD4BF),
                                strokeCap: StrokeCap.round,
                              ),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            if (pickup != null)
                              Marker(
                                point: pickup,
                                width: 24,
                                height: 24,
                                child: const GooglePickupSpotMarker(size: 24),
                              ),
                            if (dest != null)
                              Marker(
                                point: dest,
                                width: 40,
                                height: 40,
                                alignment: Alignment.topCenter,
                                child: GoogleDestinationMarker(
                                  label: transit.destinationType == TransitDestinationType.school
                                      ? 'Campus'
                                      : 'Home',
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                // Timeline entries
                ...entries.map((e) => _TimelineTile(entry: e, isDark: isDark)),
              ],
            ),
    );
  }
}

class _TimelineEntry {
  final String title;
  final String subtitle;
  final DateTime time;
  final IconData icon;
  final Color color;

  _TimelineEntry({
    required this.title,
    required this.subtitle,
    required this.time,
    required this.icon,
    required this.color,
  });
}

class _TimelineTile extends StatelessWidget {
  final _TimelineEntry entry;
  final bool isDark;

  const _TimelineTile({required this.entry, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final timeStr =
        '${entry.time.hour.toString().padLeft(2, '0')}:${entry.time.minute.toString().padLeft(2, '0')}';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.black.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.10)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: entry.color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(entry.icon, size: 18, color: entry.color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                Text(
                  entry.subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          Text(
            timeStr,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }
}
