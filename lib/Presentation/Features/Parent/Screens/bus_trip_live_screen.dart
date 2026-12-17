import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_map/flutter_map.dart';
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
import '../Widgets/eta_card.dart';
import '../Models/trip_eta_status.dart';
import 'parent_trip_details_screen.dart';
import 'parent_trip_splits_screen.dart';
import 'parent_trip_timeline_screen.dart';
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

  // Accumulated pull-down distance at the top of the card list. Opening the
  // old fullscreen map requires a continuous pull beyond the threshold.
  double _pullAccum = 0;
  bool _openingFullscreen = false;
  static const double _pullThreshold = 150;

  @override
  void initState() {
    super.initState();
    _transit = widget.initialTransit;
    _mapController = MapController();
    _ensureNotificationPermission();
  }

  Future<void> _ensureNotificationPermission() async {
    if (!Platform.isAndroid) return;
    try {
      final status = await Permission.notification.status;
      if (!status.isGranted && !status.isPermanentlyDenied) {
        await Permission.notification.request();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _mapController.dispose();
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
    // One-line share message. The link opens our app when installed and
    // the website (trip page) otherwise — never Google Maps.
    final cleanedBus = transit.busNumber.split('(').first.trim();
    final place = await resolvePickupPlaceName(transit);
    final student = widget.child.name.trim();
    final sharePath = (transit.sharePath ?? '').trim().isNotEmpty
        ? transit.sharePath!.trim()
        : ((transit.tripId ?? '').trim().isNotEmpty
            ? '/trip/${transit.tripId}${(transit.shareToken ?? '').trim().isNotEmpty ? '.${transit.shareToken!.trim()}' : ''}'
            : null);
    final link =
        sharePath == null ? null : 'https://intelliattend.app$sharePath';
    final text = link == null
        ? '$cleanedBus live tracking'
        : '$cleanedBus live tracking${student.isNotEmpty ? ' ($student, started from $place)' : ' (started from $place)'}: $link';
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

  Widget _buildSectionHeader(
      BuildContext context, String title, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Row(
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Color(0xFF2DD4BF),
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded,
                size: 24, color: Color(0xFF2DD4BF)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ParentController>();
    final transit = controller.childTransit(widget.child.id) ?? _transit;
    _transit = transit;
    // Trip screen follows the app theme (light/dark).
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF05080D) : AppTheme.bg(context);
    final headerMuted =
        isDark ? Colors.white54 : AppTheme.textSecondary(context);

    // Real distance when derivable from the GPS track; "--" until then.
    final derivedKm = derivedDistanceKm(transit);
    final distanceLabel =
        derivedKm == null ? '--' : derivedKm.toStringAsFixed(1);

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
                // No parallax shift: map stays put while the header shrinks.
                collapseMode: CollapseMode.none,
                background: LayoutBuilder(
                  builder: (context, constraints) {
                    // FlexibleSpaceBar lays the background out at full
                    // expanded size during collapse, so drive the blur from
                    // FlexibleSpaceBarSettings extent (not constraints).
                    final settings = context.dependOnInheritedWidgetOfExactType<
                        FlexibleSpaceBarSettings>();
                    final maxExtent = settings?.maxExtent ??
                        MediaQuery.of(context).size.height * 0.45;
                    final minExtent = settings?.minExtent ?? 80.0;
                    final currentExtent =
                        settings?.currentExtent ?? constraints.maxHeight;
                    final collapsed = currentExtent < 160;
                    // Apple-style collapse: map progressively blurs as the
                    // header shrinks (frosted bar), instead of a solid box.
                    final collapseT = maxExtent > minExtent
                        ? ((maxExtent - currentExtent) /
                                (maxExtent - minExtent))
                            .clamp(0.0, 1.0)
                        : 0.0;
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        DarkBusMap(
                          transit: transit,
                          isDark: true,
                          mapController: _mapController,
                          interactive: true,
                        ),
                        // gradient fade into background (visual only: ignore touches
                        // so map pan/zoom reaches the map below)
                        Positioned.fill(
                          child: IgnorePointer(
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
                        ),
                        // Frosted blur over the map as the header collapses.
                        if (collapseT > 0 && GlassCard.blurEnabled)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: ClipRect(
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                    sigmaX: 16 * collapseT,
                                    sigmaY: 16 * collapseT,
                                  ),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: bg.withValues(
                                          alpha: 0.65 * collapseT),
                                      border: Border(
                                        bottom: BorderSide(
                                          color: Colors.white.withValues(
                                              alpha: 0.12 * collapseT),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        // top buttons (pinned to the very top of the header)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: SafeArea(
                            bottom: false,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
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
                                        onTap: () =>
                                            _openLegacyFullscreen(transit),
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
                        ),
                        // ETA card (spec: over map, bottom, 16px margins, above safe area)
                        if (!collapsed &&
                            (transit.isOnBus ||
                                transit.isReached ||
                                transit.isConfirmedArrival))
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 16,
                            child: SafeArea(
                              top: false,
                              child: Builder(builder: (context) {
                                final p =
                                    transit.progressFraction.clamp(0.0, 1.0);
                                final status = TripEtaStatus.fromTransit(
                                    transit,
                                    computedProgress: p);
                                return EtaCard(
                                  busNumber: transit.busNumber,
                                  destinationLabel: transit.destinationType ==
                                          TransitDestinationType.home
                                      ? 'Home'
                                      : 'Campus',
                                  status: status,
                                  driverName: transit.driverName,
                                  driverPhone: transit.driverPhone,
                                );
                              }),
                            ),
                          ),
                        // header over map (expanded only)
                        if (!collapsed &&
                            !(transit.isOnBus ||
                                transit.isReached ||
                                transit.isConfirmedArrival))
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
                                      child: PickupPlaceText(
                                        transit: transit,
                                        style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: headerMuted),
                                        maxLines: 1,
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
                                                lastFixAt:
                                                    transit.lastFixReceivedAt,
                                                lastSeenAt:
                                                    transit.busLastSeenAt,
                                                busOnline: transit.busOnline,
                                                isDark: isDark,
                                                compact: true,
                                              ),
                                            )
                                          : BusFreshnessBadge(
                                              lastFixAt:
                                                  transit.lastFixReceivedAt,
                                              lastSeenAt: transit.busLastSeenAt,
                                              busOnline: transit.busOnline,
                                              isDark: isDark,
                                              compact: true,
                                            ),
                                    ),
                                  ],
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
                                      padding: const EdgeInsets.only(
                                          bottom: 6, left: 4),
                                      child: Text('KM',
                                          style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: headerMuted)),
                                    ),
                                  ],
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
                    _buildSectionHeader(context, 'Trip Details', () {
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) =>
                            ParentTripDetailsScreen(transit: transit),
                      ));
                    }),
                    TripDetailsCard(transit: transit),
                    const SizedBox(height: 16),
                    _buildSectionHeader(context, 'Splits', () {
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) =>
                            ParentTripSplitsScreen(transit: transit),
                      ));
                    }),
                    TripSplitsCard(transit: transit),
                    const SizedBox(height: 16),
                    _buildSectionHeader(context, 'Trip Timeline', () {
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) =>
                            ParentTripTimelineScreen(transit: transit),
                      ));
                    }),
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
