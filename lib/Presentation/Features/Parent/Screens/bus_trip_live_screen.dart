import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import '../Widgets/dark_bus_map.dart';
import '../Widgets/fullscreen_bus_map_view.dart';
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

  /// 1.0 = 45% header shown, 0.0 = header shrunk away (scroll-linked).
  final ValueNotifier<double> _headerScale = ValueNotifier<double>(1.0);

  @override
  void initState() {
    super.initState();
    _transit = widget.initialTransit;
  }

  @override
  void dispose() {
    _headerScale.dispose();
    super.dispose();
  }

  /// Pull down a little more (or tap expand) -> previous full-screen map
  /// (FullscreenOnlyMapView, unchanged, with all its controls).
  void _openLegacyFullscreen(StudentBusTransit transit) {
    HapticFeedback.selectionClick();
    final controller = context.read<ParentController>();
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (ctx, animation, secondaryAnimation) {
          return ChangeNotifierProvider.value(
            value: controller,
            child: FullscreenOnlyMapView(
              child: widget.child,
              initialTransit: transit,
              onDeboardTap: widget.onDeboardTap,
            ),
          );
        },
        transitionsBuilder: (ctx, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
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
          // Scroll up: header shrinks away. Scroll down: header returns.
          // Pull down a little more at the top: full-screen map.
          AnimatedBuilder(
            animation: _headerScale,
            builder: (context, _) {
              final screenH = MediaQuery.of(context).size.height;
              final h = screenH * 0.45 * _headerScale.value;
              if (h <= 0) return const SizedBox.shrink();
              return SizedBox(
                height: h,
                child: Stack(
              fit: StackFit.expand,
              children: [
                  DarkBusMap(
                    transit: transit,
                    isDark: true,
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
                                icon: Icons.open_in_full_rounded,
                                onTap: () => _openLegacyFullscreen(transit),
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
                );
            },
          ),
          Expanded(
            // Scroll-linked header + pull-down-to-full-screen (see handler).
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                // Scroll up (content moves up): shrink header away.
                // Scroll down: header grows back. Pull down a little more
                // at the top (header already full): open old fullscreen map.
                if (notification is OverscrollNotification &&
                    notification.overscroll < 0) {
                  if (_headerScale.value >= 1.0) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _openLegacyFullscreen(transit);
                    });
                  } else {
                    _headerScale.value = (_headerScale.value +
                            (-notification.overscroll) / 250)
                        .clamp(0.0, 1.0);
                  }
                  return true;
                }
                if (notification is ScrollUpdateNotification) {
                  final d = notification.scrollDelta ?? 0;
                  if (d != 0) {
                    final v =
                        (_headerScale.value - d / 250).clamp(0.0, 1.0);
                    if ((v - _headerScale.value).abs() > 0.002) {
                      _headerScale.value = v;
                    }
                  }
                }
                return false;
              },
              child: ListView(
                physics: const BouncingScrollPhysics(),
                children: [
                  Center(
                    child: GestureDetector(
                      onTap: () => _openLegacyFullscreen(transit),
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
    // Solid dark button (readable on light map tiles), like the previous
    // fullscreen floating buttons. No blur.
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: const Color(0xF21F2937),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          boxShadow: const [
            BoxShadow(
              color: Colors.black45,
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }
}