import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../../Services/road_route_service.dart';
import '../../../../Theme/app_theme.dart';
import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import 'google_bus_map_markers.dart';

/// Google Maps Timeline-style trip & boarding history sheet for the active bus.
class BusTripHistorySheet extends StatelessWidget {
  final ChildProfile child;
  final StudentBusTransit transit;
  final List<ParentNotificationMessage> notifications;

  const BusTripHistorySheet({
    super.key,
    required this.child,
    required this.transit,
    required this.notifications,
  });

  static Future<void> show(
    BuildContext context, {
    required ChildProfile child,
    required StudentBusTransit transit,
    required List<ParentNotificationMessage> notifications,
  }) {
    ParentController? parentController;
    try {
      parentController = Provider.of<ParentController>(context, listen: false);
    } catch (_) {}
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        final sheet = BusTripHistorySheet(
          child: child,
          transit: transit,
          notifications: notifications,
        );
        if (parentController != null) {
          return ChangeNotifierProvider<ParentController>.value(
            value: parentController,
            child: sheet,
          );
        }
        return sheet;
      },
    );
  }

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final min = local.minute.toString().padLeft(2, '0');
    final suffix = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour12:$min $suffix';
  }

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(2)} km';
    }
    return '${meters.round()} m';
  }

  List<_TimelineEntry> _buildEntries(
    StudentBusTransit liveTransit,
    List<ParentNotificationMessage> liveNotifications,
  ) {
    final entries = <_TimelineEntry>[];
    final pickup = resolvePickupSpot(liveTransit);
    final livePos = LatLng(liveTransit.liveBusPosition.$1, liveTransit.liveBusPosition.$2);
    final traveledMeters =
        pickup != null ? RoadRouteService.approxMetersBetween(pickup, livePos) : 0.0;

    // 1. Live / Latest Bus Position at top (Google Maps Timeline reverse-chronological)
    final speedLabel = formatBusSpeedKmh(liveTransit.currentSpeed);
    final stateLabel = liveTransit.isReached
        ? 'Arrived at ${liveTransit.destinationTitle}'
        : (liveTransit.isVehicleMoving
            ? 'Moving • $speedLabel km/h'
            : 'Halted • $speedLabel km/h');

    entries.add(
      _TimelineEntry(
        title: stateLabel,
        subtitle:
            '${liveTransit.busNumber} • ${livePos.latitude.toStringAsFixed(5)}, ${livePos.longitude.toStringAsFixed(5)}',
        timeLabel: liveTransit.reachedAt != null ? _formatTime(liveTransit.reachedAt!) : 'Live',
        dotColor: liveTransit.isReached ? const Color(0xFF10B981) : const Color(0xFF1A73E8),
        isHighlight: true,
      ),
    );

    // 2. Transit / Boarding History Events for this child
    final busEvents = liveNotifications.where((n) {
      final childMatch = n.childId == null || n.childId == child.id;
      final roleLower = n.senderRole.toLowerCase();
      final titleLower = n.title.toLowerCase();
      final actionLower = (n.actionLabel ?? '').toLowerCase();
      return childMatch &&
          (roleLower.contains('bus') ||
              roleLower.contains('transport') ||
              titleLower.contains('bus') ||
              titleLower.contains('board') ||
              titleLower.contains('reached') ||
              actionLower.contains('map'));
    }).toList();

    for (final evt in busEvents.take(8)) {
      entries.add(
        _TimelineEntry(
          title: evt.title,
          subtitle: evt.message,
          timeLabel: _formatTime(evt.timestamp),
          dotColor: const Color(0xFF4285F4),
        ),
      );
    }

    // 3. Origin / Pickup Point
    if (pickup != null) {
      entries.add(
        _TimelineEntry(
          title: liveTransit.pickupLocation.isNotEmpty
              ? liveTransit.pickupLocation
              : 'Pickup Stop',
          subtitle:
              'Origin • ${pickup.latitude.toStringAsFixed(5)}, ${pickup.longitude.toStringAsFixed(5)}'
              '${traveledMeters > 0 ? ' • ${_formatDistance(traveledMeters)} away' : ''}',
          timeLabel: _formatTime(liveTransit.boardedAt),
          dotColor: const Color(0xFF10B981),
        ),
      );
    }

    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    ParentController? controller;
    try {
      controller = Provider.of<ParentController>(context);
    } catch (_) {}
    final liveTransit = controller?.childTransit(child.id) ?? transit;
    final liveNotifications = controller?.notifications ?? notifications;
    final pickup = resolvePickupSpot(liveTransit);
    final livePos = LatLng(liveTransit.liveBusPosition.$1, liveTransit.liveBusPosition.$2);
    final distanceMeters =
        pickup != null ? RoadRouteService.approxMetersBetween(pickup, livePos) : 0.0;
    final entries = _buildEntries(liveTransit, liveNotifications);

    return DraggableScrollableSheet(
      initialChildSize: 0.48,
      minChildSize: 0.30,
      maxChildSize: 0.82,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: AppTheme.card(context),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
                blurRadius: 20,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.border(context),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A73E8).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.timeline_rounded,
                        color: Color(0xFF1A73E8),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Trip History & Reports',
                            style: GoogleFonts.inter(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.text(context),
                            ),
                          ),
                          Text(
                            '${child.name} • ${liveTransit.busNumber} • ${_formatDistance(distanceMeters)} from start',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: AppTheme.textSecondary(context),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: (liveTransit.isVehicleMoving
                                ? const Color(0xFF1A73E8)
                                : const Color(0xFF10B981))
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${formatBusSpeedKmh(liveTransit.currentSpeed)} km/h',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: liveTransit.isVehicleMoving
                              ? const Color(0xFF1A73E8)
                              : const Color(0xFF10B981),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppTheme.border(context)),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final item = entries[index];
                    final isLast = index == entries.length - 1;
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 24,
                            child: Column(
                              children: [
                                Container(
                                  width: item.isHighlight ? 14 : 11,
                                  height: item.isHighlight ? 14 : 11,
                                  margin: const EdgeInsets.only(top: 3),
                                  decoration: BoxDecoration(
                                    color: item.dotColor,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                ),
                                if (!isLast)
                                  Expanded(
                                    child: Container(
                                      width: 2.2,
                                      margin: const EdgeInsets.symmetric(vertical: 3),
                                      color: const Color(0xFF4285F4).withValues(alpha: 0.35),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.title,
                                          style: GoogleFonts.inter(
                                            fontSize: 13.5,
                                            fontWeight: item.isHighlight
                                                ? FontWeight.w700
                                                : FontWeight.w600,
                                            color: AppTheme.text(context),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        item.timeLabel,
                                        style: GoogleFonts.inter(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.textSecondary(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    item.subtitle,
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary(context),
                                      height: 1.35,
                                    ),
                                  ),
                                ],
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
        );
      },
    );
  }
}

class _TimelineEntry {
  final String title;
  final String subtitle;
  final String timeLabel;
  final Color dotColor;
  final bool isHighlight;

  const _TimelineEntry({
    required this.title,
    required this.subtitle,
    required this.timeLabel,
    required this.dotColor,
    this.isHighlight = false,
  });
}
