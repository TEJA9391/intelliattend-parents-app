import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import '../Widgets/bus_trip_history_sheet.dart';
import '../Widgets/dark_bus_map.dart';
import '../Widgets/glass_card.dart';
import '../Widgets/trip_details_card.dart';
import '../Widgets/trip_splits_card.dart';
import '../Widgets/trip_timeline_card.dart';
import '../Widgets/google_bus_map_markers.dart';

/// Apple-Fitness-style live bus trip screen (dark, full-bleed map top ~45%).
class BusTripLiveScreen extends StatefulWidget {
  final ChildProfile child;
  final StudentBusTransit initialTransit;
  final VoidCallback onDeboardTap;

  const BusTripLiveScreen({
    super.key,
    required this.child,
    required this.initialTransit,
    required this.onDeboardTap,
  });

  @override
  State<BusTripLiveScreen> createState() => _BusTripLiveScreenState();
}

class _BusTripLiveScreenState extends State<BusTripLiveScreen> {
  late StudentBusTransit _transit;
  late final MapController _mapController;
  bool _mapExpanded = false;

  @override
  void initState() {
    super.initState();
    _transit = widget.initialTransit;
    _mapController = MapController();
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _toggleMapExpanded() {
    HapticFeedback.selectionClick();
    setState(() => _mapExpanded = !_mapExpanded);
  }

  void _zoomIn() {
    HapticFeedback.selectionClick();
    try {
      final c = _mapController.camera;
      _mapController.move(c.center, (c.zoom + 1).clamp(4.0, 19.0));
    } catch (_) {}
  }

  void _zoomOut() {
    HapticFeedback.selectionClick();
    try {
      final c = _mapController.camera;
      _mapController.move(c.center, (c.zoom - 1).clamp(4.0, 19.0));
    } catch (_) {}
  }

  void _flyToBus(StudentBusTransit transit) {
    HapticFeedback.mediumImpact();
    if (!transit.hasValidGps) return;
    final pos = transit.liveBusPosition;
    try {
      _mapController.move(LatLng(pos.$1, pos.$2), 17.0);
    } catch (_) {}
  }

  Future<void> _callDriver(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _shareTrip(StudentBusTransit transit) async {
    HapticFeedback.selectionClick();
    final speedLabel = transit.isServerStream
        ? (transit.isVehicleMoving
            ? 'Moving • ${transit.currentSpeed.toStringAsFixed(0)} km/h'
            : 'Halted • ${transit.currentSpeed.toStringAsFixed(0)} km/h')
        : 'In transit';
    final lines = <String>[
      '${transit.busNumber} • ${_isReached ? 'Trip Completed' : 'Live'}',
      if (widget.child.name.trim().isNotEmpty) 'Student: ${widget.child.name}',
      if (transit.pickupLocation.trim().isNotEmpty)
        'Pickup: ${transit.pickupLocation}',
      'Boarded: ${_transit.boardedAt.toLocal().toString().substring(11, 16)}',
      'Status: $speedLabel',
      'Distance: ${transit.distanceKm == null ? '--' : '${transit.distanceKm!.toStringAsFixed(1)} KM'}',
      if (transit.hasValidGps)
        'Bus location: ${transit.currentLat}, ${transit.currentLng}',
      if (transit.driverName.trim().isNotEmpty)
        'Driver: ${transit.driverName}',
    ];
    final text = lines.join('\n');
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Trip details copied — ready to share')),
        );
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = context.watch<ParentController>();
    final latest = controller.childTransit(widget.child.id);
    if (latest != null) _transit = latest;
  }

  bool get _isReached => _transit.isReached;
  String get _title => _isReached
      ? 'Trip Completed'
      : '${_transit.busNumber} • Live';

  String get _locationLine =>
      _transit.pickupLocation.trim().isNotEmpty
          ? _transit.pickupLocation
          : (_transit.routeName.trim().isNotEmpty ? _transit.routeName : 'Live tracking');

  String get _subline {
    final start =
        _transit.boardedAt.toLocal().toString().substring(11, 16);
    if (_isReached && _transit.reachedAt != null) {
      final end = _transit.reachedAt!.toLocal().toString().substring(11, 16);
      return '$start – $end';
    }
    return '$start – now';
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ParentController>();
    final transit = controller.childTransit(widget.child.id) ?? _transit;
    _transit = transit;

    // Placeholder until the server sends trip stats: "--" when absent.
    final distanceLabel =
        transit.distanceKm == null ? '--' : transit.distanceKm!.toStringAsFixed(1);

    return Scaffold(
      backgroundColor: const Color(0xFF05080D),
      // Fixed full-map header (top ~45%): stays fully visible while the
      // cards below scroll. Only the card list scrolls.
      body: Column(
        children: [
          SizedBox(
            // Pull down on the cards (or tap expand) -> full-screen map.
            height: _mapExpanded
                ? MediaQuery.of(context).size.height
                : MediaQuery.of(context).size.height * 0.45,
            child: Stack(
              fit: StackFit.expand,
              children: [
                  DarkBusMap(
                    transit: transit,
                    isDark: true,
                    mapController: _mapController,
                    interactive: _mapExpanded,
                  ),
                  // gradient fade into background
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.15),
                            Colors.black.withValues(alpha: 0.0),
                            const Color(0xFF05080D).withValues(alpha: 0.85),
                            const Color(0xFF05080D),
                          ],
                          stops: const [0.0, 0.4, 0.85, 1.0],
                        ),
                      ),
                    ),
                  ),
                  // top buttons
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _GlassCircleButton(
                            icon: Icons.arrow_back_rounded,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _GlassCircleButton(
                                icon: _mapExpanded
                                    ? Icons.close_fullscreen_rounded
                                    : Icons.open_in_full_rounded,
                                onTap: _toggleMapExpanded,
                              ),
                              const SizedBox(width: 8),
                              _GlassCircleButton(
                                icon: Icons.share_rounded,
                                onTap: () => _shareTrip(transit),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Previous fullscreen controls (shown in full-map mode):
                  // zoom +/-, recenter, call driver, trip history.
                  if (_mapExpanded)
                    Positioned(
                      right: 14,
                      bottom: 150,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _GlassCircleButton(
                            icon: Icons.add_rounded,
                            onTap: _zoomIn,
                          ),
                          const SizedBox(height: 8),
                          _GlassCircleButton(
                            icon: Icons.remove_rounded,
                            onTap: _zoomOut,
                          ),
                          const SizedBox(height: 8),
                          _GlassCircleButton(
                            icon: Icons.my_location_rounded,
                            onTap: () => _flyToBus(transit),
                          ),
                          if (transit.driverPhone.trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _GlassCircleButton(
                              icon: Icons.phone_rounded,
                              onTap: () => _callDriver(transit.driverPhone),
                            ),
                          ],
                          const SizedBox(height: 8),
                          _GlassCircleButton(
                            icon: Icons.timeline_rounded,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              BusTripHistorySheet.show(
                                context,
                                child: widget.child,
                                transit: transit,
                                notifications: controller.notifications,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  // header over map
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.location_on_rounded,
                                size: 14, color: Color(0xFF2DD4BF)),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                _locationLine,
                                style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white70),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            // Blur is allowed only here (top buttons + this
                            // chip) and only when GLASS_BLUR is enabled; the
                            // badge's own 1 s ticker logic is unchanged.
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: GlassCard.blurEnabled
                                  ? BackdropFilter(
                                      filter: ImageFilter.blur(
                                          sigmaX: 12, sigmaY: 12),
                                      child: BusFreshnessBadge(
                                        lastFixAt: transit.lastFixReceivedAt,
                                        lastSeenAt: transit.busLastSeenAt,
                                        busOnline: transit.busOnline,
                                        isDark: true,
                                        compact: true,
                                      ),
                                    )
                                  : BusFreshnessBadge(
                                      lastFixAt: transit.lastFixReceivedAt,
                                      lastSeenAt: transit.busLastSeenAt,
                                      busOnline: transit.busOnline,
                                      isDark: true,
                                      compact: true,
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _title,
                          style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: Colors.white),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              distanceLabel,
                              style: const TextStyle(
                                  fontSize: 40,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF34D399),
                                  height: 1.0),
                            ),
                            const Padding(
                              padding: EdgeInsets.only(bottom: 6, left: 4),
                              child: Text('KM',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white54)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _subline,
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white54),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            // Pull down at the top of the cards -> full-screen map.
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (!_mapExpanded &&
                    notification is OverscrollNotification &&
                    notification.overscroll < 0) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !_mapExpanded) _toggleMapExpanded();
                  });
                  return true;
                }
                return false;
              },
              child: ListView(
                physics: const BouncingScrollPhysics(),
                children: [
                  if (!_mapExpanded)
                    Center(
                      child: GestureDetector(
                        onTap: _toggleMapExpanded,
                        child: Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color:
                                    Colors.white.withValues(alpha: 0.12)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.open_in_full_rounded,
                                  size: 13, color: Colors.white70),
                              SizedBox(width: 6),
                              Text('Pull down for full map',
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white70)),
                            ],
                          ),
                        ),
                      ),
                    ),
                Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TripDetailsCard(transit: transit),
                  const SizedBox(height: 16),
                  TripSplitsCard(transit: transit),
                  const SizedBox(height: 16),
                  TripTimelineCard(transit: transit),
                  const SizedBox(height: 24),
                  if (transit.isReached)
                    GestureDetector(
                      onTap: widget.onDeboardTap,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2DD4BF),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Center(
                          child: Text('Arrived • Tap to exit',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                        ),
                      ),
                    ),
                ],
                ),
              ),
              ],
            ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _GlassCircleButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassCard(
        blur: true,
        radius: 22,
        padding: const EdgeInsets.all(0),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}