import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../Theme/app_theme.dart';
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

  // Accumulated pull-down distance at the top of the card list. Opening the
  // old fullscreen map requires a continuous pull beyond the threshold.
  double _pullAccum = 0;
  bool _openingFullscreen = false;
  static const double _pullThreshold = 150;

  @override
  void initState() {
    super.initState();
    _transit = widget.initialTransit;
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
    // Trip screen follows the app theme (light/dark).
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF05080D) : AppTheme.bg(context);
    final headerPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final headerMuted =
        isDark ? Colors.white54 : AppTheme.textSecondary(context);

    // Placeholder until the server sends trip stats: "--" when absent.
    final distanceLabel =
        transit.distanceKm == null ? '--' : transit.distanceKm!.toStringAsFixed(1);

    return Scaffold(
      backgroundColor: bg,
      // Collapsible map header: scroll up shrinks it away, scroll down
      // brings it back. Continuous pull down at the top -> old fullscreen.
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is OverscrollNotification &&
              notification.overscroll < 0) {
            _pullAccum += -notification.overscroll;
            if (_pullAccum > _pullThreshold && !_openingFullscreen) {
              _openingFullscreen = true;
              _pullAccum = 0;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                _openLegacyFullscreen(transit);
                _openingFullscreen = false;
              });
            }
            return true;
          }
          if (notification is ScrollUpdateNotification &&
              (notification.scrollDelta ?? 0) > 0) {
            _pullAccum = 0;
          }
          return false;
        },
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: MediaQuery.of(context).size.height * 0.45,
              // Apple-style: pinned compact bar + parallaxing map background.
              pinned: true,
              floating: false,
              backgroundColor: bg,
              automaticallyImplyLeading: false,
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.parallax,
                background: LayoutBuilder(
                  builder: (context, constraints) {
                    final collapsed = constraints.maxHeight < 160;
                    return Stack(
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
                            bg.withValues(alpha: 0.85),
                            bg,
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
                  // Condensed title shown only in the collapsed pinned bar.
                  if (collapsed)
                    Positioned(
                      left: 68,
                      right: 110,
                      bottom: 12,
                      child: Text(
                        _title,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: headerPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  // header over map (expanded only)
                  if (!collapsed)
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
                                style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: headerMuted),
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
                                        isDark: isDark,
                                        compact: true,
                                      ),
                                    )
                                  : BusFreshnessBadge(
                                      lastFixAt: transit.lastFixReceivedAt,
                                      lastSeenAt: transit.busLastSeenAt,
                                      busOnline: transit.busOnline,
                                      isDark: isDark,
                                      compact: true,
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _title,
                          style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: headerPrimary),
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
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6, left: 4),
                              child: Text('KM',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: headerMuted)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _subline,
                          style: TextStyle(fontSize: 12, color: headerMuted),
                        ),
                      ],
                    ),
                  ),
                      ],
                    );
                  },
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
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
          ),
          ],
        ),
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
    // Solid button following the theme (like the previous fullscreen
    // floating buttons): dark in dark mode, white in light mode. No blur.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xF21F2937)
              : Colors.white.withValues(alpha: 0.95),
          shape: BoxShape.circle,
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.35)
                : Colors.black.withValues(alpha: 0.12),
          ),
          boxShadow: const [
            BoxShadow(
              color: Colors.black45,
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon,
            color: isDark ? Colors.white : const Color(0xFF0F172A), size: 20),
      ),
    );
  }
}