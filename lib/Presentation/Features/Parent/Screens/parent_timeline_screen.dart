import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../Services/road_route_service.dart';
import '../Controllers/parent_controller.dart';
import '../Models/parent_models.dart';
import '../Widgets/google_bus_map_markers.dart';
import '../Widgets/offline_banner.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../../../Theme/app_theme.dart';

/// Trip Timeline (Profile > Your Timeline).
/// Real data only. No fabricated history/links/submissions.
class ParentTimelineScreen extends StatefulWidget {
  final ChildProfile child;
  const ParentTimelineScreen({super.key, required this.child});
  @override
  State<ParentTimelineScreen> createState() => _ParentTimelineScreenState();
}

enum _Period { today, yesterday, lastWeek }

class _ParentTimelineScreenState extends State<ParentTimelineScreen> {
  _Period _period = _Period.today;
  DateTime? _customDate;
  List<LatLng> _roadRoute = const [];
  String? _roadRouteKey;
  bool _routeLoading = false;
  bool _showBusDetails = false;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  bool _isConnected = true;

  DateTime get _now => DateTime.now();
  DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  ({DateTime start, DateTime end, String label}) get _range {
    final today = _dayOnly(_now);
    if (_customDate != null) {
      final d = _dayOnly(_customDate!);
      return (
        start: d,
        end: d.add(const Duration(days: 1)),
        label: _fmtDate(d)
      );
    }
    switch (_period) {
      case _Period.today:
        return (
          start: today,
          end: today.add(const Duration(days: 1)),
          label: _fmtDate(today)
        );
      case _Period.yesterday:
        final y = today.subtract(const Duration(days: 1));
        return (start: y, end: today, label: _fmtDate(y));
      case _Period.lastWeek:
        // Previous calendar week (Mon-Sun) in local/school timezone.
        final thisMonday = today.subtract(Duration(days: today.weekday - 1));
        final lastMonday = thisMonday.subtract(const Duration(days: 7));
        final lastSunday = thisMonday.subtract(const Duration(days: 1));
        return (
          start: lastMonday,
          end: thisMonday,
          label: '${_fmtDate(lastMonday)} - ${_fmtDate(lastSunday)}'
        );
    }
  }

  bool _inRange(DateTime t) {
    final r = _range;
    return !t.isBefore(r.start) && t.isBefore(r.end);
  }

  String _fmtDate(DateTime d) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  String _fmtTime(DateTime? d) {
    if (d == null) return '--';
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final min = d.minute.toString().padLeft(2, '0');
    final ap = d.hour >= 12 ? 'PM' : 'AM';
    return '$h:$min $ap';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppTheme.bg(context);
    final surface = AppTheme.card(context);
    final border = AppTheme.border(context);
    final text = AppTheme.text(context);
    final sub = AppTheme.textSecondary(context);

    final controller = context.watch<ParentController>();
    final transit = controller.childTransit(widget.child.id);
    final notifications = controller.notifications
        .where((n) => n.childId == null || n.childId == widget.child.id)
        .toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    // Real trips available now: current/last known transit only.
    final trips = <StudentBusTransit>[];
    if (transit != null) {
      // For today we show current trip; for yesterday/lastWeek only if its timestamps fall in range.
      final include = (_period == _Period.today && _customDate == null)
          ? true
          : (_inRange(transit.boardedAt) ||
              (transit.reachedAt != null && _inRange(transit.reachedAt!)));
      if (include) trips.add(transit);
    }
    // Fetch date-wise trip history from server when not today. Graceful
    // fallback (404/timeout) — no fake data.
    if (_period != _Period.today || _customDate != null) {
      final range = _range;
      context.read<ParentController>().fetchTripHistory(
            widget.child.id,
            from: range.start,
            to: range.end,
          );
    }
    final selectedTrip = trips.isNotEmpty ? trips.first : null;
    _ensureRoute(selectedTrip);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF0A0A0A) : Colors.white,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        title: Text('Trip Timeline',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: text)),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () =>
                _showNotificationsSheet(context, notifications, isDark),
            icon: Semantics(
              label: 'Notifications',
              button: true,
              child: Icon(Icons.notifications_none_rounded, color: text),
            ),
          ),
          IconButton(
            tooltip: 'Calendar',
            onPressed: _pickDate,
            icon: Semantics(
              label: 'Select trip date',
              button: true,
              child: Icon(Icons.calendar_today_outlined, color: text, size: 20),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          OfflineBanner(isOffline: !_isConnected),
          _buildPeriodSelector(isDark, border, text, sub),
          const SizedBox(height: 10),
          Text(_range.label,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w500, color: sub)),
          const SizedBox(height: 14),
          if (selectedTrip == null)
            _buildNoTripState(isDark, surface, border, text, sub)
          else ...[
            _buildSummary(isDark, surface, border, text, sub, trips),
            const SizedBox(height: 14),
            _buildMapCard(isDark, surface, border, text, sub, selectedTrip),
            const SizedBox(height: 14),
            _buildTripQuickInfo(
                isDark, surface, border, text, sub, selectedTrip),
            const SizedBox(height: 14),
            _buildTripDetails(isDark, surface, border, text, sub, selectedTrip),
            const SizedBox(height: 14),
            if (_isActive(selectedTrip))
              _buildLiveTracking(
                  isDark, surface, border, text, sub, selectedTrip),
            if (_isActive(selectedTrip)) const SizedBox(height: 14),
            _buildBusDriver(isDark, surface, border, text, sub, selectedTrip),
            const SizedBox(height: 14),
            _buildActivity(isDark, surface, border, text, sub, selectedTrip,
                notifications),
          ],
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _checkConnectivity();
    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      if (!mounted) return;
      setState(() {
        _isConnected = results.any((r) => r != ConnectivityResult.none);
      });
    });
  }

  Future<void> _checkConnectivity() async {
    final results = await Connectivity().checkConnectivity();
    if (!mounted) return;
    setState(() {
      _isConnected = results.any((r) => r != ConnectivityResult.none);
    });
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  bool _isActive(StudentBusTransit t) =>
      _period == _Period.today &&
      _customDate == null &&
      t.isOnBus &&
      !t.isConfirmedArrival;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _customDate ?? now,
      firstDate: now.subtract(const Duration(days: 90)),
      lastDate: now,
      helpText: 'Select trip date',
    );
    if (picked == null) return;
    final d = _dayOnly(picked);
    final today = _dayOnly(now);
    setState(() {
      _customDate = d;
      _roadRoute = const [];
      _roadRouteKey = null;
      if (_sameDay(d, today)) {
        _period = _Period.today;
        _customDate = null;
      } else if (_sameDay(d, today.subtract(const Duration(days: 1)))) {
        _period = _Period.yesterday;
        _customDate = null;
      }
    });
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _buildPeriodSelector(
      bool isDark, Color border, Color text, Color sub) {
    Widget chip(String label, _Period p) {
      final sel = _period == p;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() {
            _period = p;
            _roadRoute = const [];
            _roadRouteKey = null;
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: sel
                  ? AppTheme.accentTeal.withValues(alpha: isDark ? 0.18 : 0.10)
                  : (isDark ? const Color(0xFF121212) : Colors.white),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: sel ? AppTheme.accentTeal : border),
            ),
            alignment: Alignment.center,
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: sel ? AppTheme.accentTeal : sub)),
          ),
        ),
      );
    }

    return Row(children: [
      chip('Today', _Period.today),
      const SizedBox(width: 8),
      chip('Yesterday', _Period.yesterday),
      const SizedBox(width: 8),
      chip('Last Week', _Period.lastWeek)
    ]);
  }

  Widget _card(bool isDark, Color surface, Color border,
      {required Widget child, EdgeInsets? padding}) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border)),
      child: child,
    );
  }

  Widget _sectionTitle(String title, Color text) => Text(title,
      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: text));

  Widget _buildNoTripState(
      bool isDark, Color surface, Color border, Color text, Color sub) {
    final msg = (_period == _Period.today && _customDate == null)
        ? 'Trip details will appear here once a trip is recorded for today.'
        : _customDate != null
            ? 'No trip was recorded for this date, or history is not available on this device yet.'
            : _period == _Period.yesterday
                ? 'No trip was recorded for yesterday, or history is not available on this device yet.'
                : 'Last week trips will appear here when trip history is available. No fabricated records are shown.';
    return _card(isDark, surface, border,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(children: [
            Icon(Icons.route_outlined, size: 34, color: sub),
            const SizedBox(height: 12),
            Text('No trips recorded',
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700, color: text)),
            const SizedBox(height: 6),
            Text(msg,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.45, color: sub)),
          ]),
        ));
  }

  Widget _buildSummary(bool isDark, Color surface, Color border, Color text,
      Color sub, List<StudentBusTransit> trips) {
    final t = trips.first;
    final status = _statusLabel(t);
    final dist = derivedDistanceKm(t);
    final dur = derivedElapsedSec(t);
    return _card(isDark, surface, border,
        child: Row(children: [
          _metric('Trips', '${trips.length}', text, sub),
          _vdiv(border),
          _metric('Distance',
              dist != null ? '${dist.toStringAsFixed(1)} km' : '--', text, sub),
          _vdiv(border),
          _metric('Duration', dur != null ? '${(dur / 60).round()} min' : '--',
              text, sub),
          _vdiv(border),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Status', style: TextStyle(fontSize: 11, color: sub)),
                const SizedBox(height: 4),
                Text(status,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: text)),
              ])),
        ]));
  }

  Widget _metric(String k, String v, Color text, Color sub) => Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k, style: TextStyle(fontSize: 11, color: sub)),
        const SizedBox(height: 4),
        Text(v,
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w700, color: text))
      ]));
  Widget _vdiv(Color border) => Container(
      width: 1,
      height: 34,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: border);

  String _statusLabel(StudentBusTransit t) {
    if (t.isConfirmedArrival || t.isReached || t.deboardedAt != null)
      return 'Completed';
    if (t.isOnBus) return 'In progress';
    return 'Scheduled';
  }

  void _ensureRoute(StudentBusTransit? t) {
    if (t == null) return;
    final pickup = resolvePickupSpot(t);
    final dest = resolveDestinationSpot(t);
    if (pickup == null || dest == null) return;
    if (approxDegreeDistance(pickup, dest) < 0.0015) return;
    final server = t.serverRoutePoints
        .where((p) =>
            p.length >= 2 && (p[0].abs() > 0.0001 || p[1].abs() > 0.0001))
        .map((p) => LatLng(p[0], p[1]))
        .toList();
    final key =
        '${t.tripId ?? t.boardedAt.millisecondsSinceEpoch}|${pickup.latitude.toStringAsFixed(4)},${pickup.longitude.toStringAsFixed(4)}|${dest.latitude.toStringAsFixed(4)},${dest.longitude.toStringAsFixed(4)}|${server.length}';
    if (_roadRouteKey == key) return;
    _roadRouteKey = key;
    if (server.length >= 2) {
      _roadRoute = server;
      _routeLoading = false;
      return;
    }
    _roadRoute = const [];
    _routeLoading = true;
    RoadRouteService.instance.fetchRouteBetween(pickup, dest).then((pts) {
      if (!mounted || _roadRouteKey != key) return;
      setState(() {
        _roadRoute = pts;
        _routeLoading = false;
      });
    }).catchError((_) {
      if (!mounted || _roadRouteKey != key) return;
      setState(() => _routeLoading = false);
    });
  }

  Widget _buildMapCard(bool isDark, Color surface, Color border, Color text,
      Color sub, StudentBusTransit t) {
    final pickup = resolvePickupSpot(t);
    final dest = resolveDestinationSpot(t);
    final points = <LatLng>[
      ..._roadRoute,
      if (pickup != null) pickup,
      if (dest != null) dest
    ];
    final center = pickup ??
        dest ??
        (t.hasValidGps
            ? LatLng(t.liveBusPosition.$1, t.liveBusPosition.$2)
            : const LatLng(15.465, 78.453));
    final bounds = points.length >= 2 ? LatLngBounds.fromPoints(points) : null;
    final routeLabel = t.destinationType == TransitDestinationType.school
        ? 'Morning to School'
        : 'Afternoon to Home';
    final destLabel = t.destinationType == TransitDestinationType.school
        ? 'School Campus'
        : 'Home';
    return _card(isDark, surface, border,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: _sectionTitle('Route', text)),
            Text(routeLabel,
                style: TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w600, color: sub))
          ]),
          const SizedBox(height: 12),
          ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                  height: 240,
                  child: Stack(children: [
                    FlutterMap(
                      options: MapOptions(
                          initialCenter: center,
                          initialZoom: 13.2,
                          initialCameraFit: bounds == null
                              ? null
                              : CameraFit.bounds(
                                  bounds: bounds,
                                  padding: const EdgeInsets.all(36))),
                      children: [
                        TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.intelliattend.parent'),
                        if (_roadRoute.length >= 2)
                          PolylineLayer(polylines: [
                            Polyline(
                                points: _roadRoute,
                                strokeWidth: 5,
                                color: const Color(0xFF2563EB),
                                borderStrokeWidth: 2,
                                borderColor:
                                    Colors.white.withValues(alpha: 0.8))
                          ]), // blue allowed inside map only
                        MarkerLayer(markers: [
                          if (pickup != null)
                            Marker(
                                point: pickup,
                                width: 28,
                                height: 28,
                                child: const _DotMarker(
                                    color: Color(0xFF10B981),
                                    icon: Icons.trip_origin_rounded)),
                          if (dest != null)
                            Marker(
                                point: dest,
                                width: 52,
                                height: 56,
                                alignment: Alignment.topCenter,
                                child: GoogleDestinationMarker(
                                    label: destLabel, size: 28)),
                          if (_isActive(t) && t.hasValidGps)
                            Marker(
                                point: LatLng(
                                    t.liveBusPosition.$1, t.liveBusPosition.$2),
                                width: 34,
                                height: 34,
                                child: Container(
                                    decoration: BoxDecoration(
                                        color: const Color(0xFF111111),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                            color: Colors.white, width: 2)),
                                    child: const Icon(
                                        Icons.directions_bus_rounded,
                                        color: Colors.white,
                                        size: 18))),
                        ]),
                      ],
                    ),
                    if (_routeLoading)
                      Positioned(
                          left: 10,
                          top: 10,
                          child: _mapBadge(
                              isDark, Icons.sync_rounded, 'Loading route...')),
                    if (!_routeLoading &&
                        _roadRoute.length < 2 &&
                        pickup != null &&
                        dest != null)
                      Positioned(
                          left: 10,
                          top: 10,
                          child: _mapBadge(isDark, Icons.info_outline_rounded,
                              'Road route unavailable')),
                    Positioned(
                        right: 10,
                        bottom: 10,
                        child: _mapIconButton(isDark, Icons.fullscreen_rounded,
                            () => _openFullMap(t))),
                  ]))),
          const SizedBox(height: 12),
          _placeRow(
              Icons.trip_origin_rounded,
              const Color(0xFF10B981),
              'Pickup',
              t.pickupLocation.isNotEmpty
                  ? cleanPickupName(t.pickupLocation)
                  : 'Pickup point',
              _fmtTime(t.boardedAt),
              text,
              sub),
          const SizedBox(height: 8),
          _placeRow(Icons.place_rounded, const Color(0xFFEF4444), 'Drop',
              destLabel, _fmtTime(t.reachedAt ?? t.deboardedAt), text, sub),
        ]));
  }

  Widget _mapBadge(bool isDark, IconData icon, String label) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
          color: (isDark ? Colors.black : Colors.white).withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon,
            size: 14, color: isDark ? Colors.white70 : const Color(0xFF555555)),
        const SizedBox(width: 6),
        Text(label,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white70 : const Color(0xFF555555)))
      ]));
  Widget _mapIconButton(
          bool isDark, IconData icon, VoidCallback onTap) =>
      Material(
          color: (isDark ? Colors.black : Colors.white).withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(icon,
                      size: 18,
                      color:
                          isDark ? Colors.white : const Color(0xFF333333)))));
  Widget _placeRow(IconData icon, Color color, String label, String value,
          String time, Color text, Color sub) =>
      Row(children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: TextStyle(
                  fontSize: 10, fontWeight: FontWeight.w600, color: sub)),
          const SizedBox(height: 1),
          Text(value,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: text),
              maxLines: 1,
              overflow: TextOverflow.ellipsis)
        ])),
        const SizedBox(width: 8),
        Text(time,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600, color: sub))
      ]);

  void _openFullMap(StudentBusTransit t) {
    final pickup = resolvePickupSpot(t);
    final dest = resolveDestinationSpot(t);
    final center = pickup ??
        dest ??
        (t.hasValidGps
            ? LatLng(t.liveBusPosition.$1, t.liveBusPosition.$2)
            : const LatLng(15.465, 78.453));
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return Container(
              height: MediaQuery.of(ctx).size.height * 0.86,
              decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF111111) : Colors.white,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24))),
              child: Column(children: [
                const SizedBox(height: 10),
                Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2))),
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                    child: Row(children: [
                      Expanded(
                          child: Text('Route map',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF111111)))),
                      IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(ctx),
                          icon: Semantics(
                            label: 'Close',
                            button: true,
                            child: const Icon(Icons.close_rounded),
                          ))
                    ])),
                Expanded(
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: FlutterMap(
                                options: MapOptions(
                                    initialCenter: center, initialZoom: 13.5),
                                children: [
                                  TileLayer(
                                      urlTemplate:
                                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                      userAgentPackageName:
                                          'com.intelliattend.parent'),
                                  if (_roadRoute.length >= 2)
                                    PolylineLayer(polylines: [
                                      Polyline(
                                          points: _roadRoute,
                                          strokeWidth: 3.5,
                                          color: const Color(0xFF2563EB),
                                          borderStrokeWidth: 1.5,
                                          borderColor: Colors.white
                                              .withValues(alpha: 0.85))
                                    ]),
                                  MarkerLayer(markers: [
                                    if (pickup != null)
                                      Marker(
                                          point: pickup,
                                          width: 28,
                                          height: 28,
                                          child: const _DotMarker(
                                              color: Color(0xFF10B981),
                                              icon: Icons.trip_origin_rounded)),
                                    if (dest != null)
                                      Marker(
                                          point: dest,
                                          width: 52,
                                          height: 56,
                                          alignment: Alignment.topCenter,
                                          child: GoogleDestinationMarker(
                                              label: t.destinationType ==
                                                      TransitDestinationType
                                                          .school
                                                  ? 'Campus'
                                                  : 'Home',
                                              size: 28))
                                  ]),
                                ])))),
              ]));
        });
  }

  Widget _buildTripQuickInfo(bool isDark, Color surface, Color border,
      Color text, Color sub, StudentBusTransit t) {
    final pickupName = t.pickupLocation.isNotEmpty
        ? cleanPickupName(t.pickupLocation)
        : 'Pickup point';
    final km = derivedDistanceKm(t);
    final destLabel = t.destinationType == TransitDestinationType.school
        ? 'School Campus'
        : 'Home';
    return _card(isDark, surface, border,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Icon(Icons.trip_origin_rounded, size: 16, color: AppTheme.accentTeal),
          const SizedBox(width: 8),
          Expanded(
            child: Text(pickupName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600, color: text)),
          ),
          const SizedBox(width: 8),
          Icon(Icons.arrow_forward_rounded, size: 14, color: sub),
          const SizedBox(width: 8),
          Flexible(
            child: Text(destLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w500, color: sub)),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color:
                  AppTheme.accentTeal.withValues(alpha: isDark ? 0.16 : 0.10),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(km != null ? '${km.toStringAsFixed(1)} km' : '-- km',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.accentTeal)),
          ),
        ]));
  }

  Widget _buildTripDetails(bool isDark, Color surface, Color border, Color text,
      Color sub, StudentBusTransit t) {
    final distKm = derivedDistanceKm(t);
    final durSec = derivedElapsedSec(t);
    final lastUpdate = t.lastFixReceivedAt ?? t.reachedAt ?? t.boardedAt;
    final destLabel = t.destinationType == TransitDestinationType.school
        ? 'School Campus'
        : 'Home';
    Widget row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 120,
              child: Text(k, style: TextStyle(fontSize: 12, color: sub))),
          Expanded(
              child: Text(v,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, color: text)))
        ]));
    return _card(isDark, surface, border,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: _sectionTitle('Trip details', text)),
            const SizedBox(width: 8),
            _statusPill(_statusLabel(t), isDark)
          ]),
          const SizedBox(height: 10),
          row(
              'Pickup',
              t.pickupLocation.isNotEmpty
                  ? cleanPickupName(t.pickupLocation)
                  : 'Not available'),
          row('Actual pickup', _fmtTime(t.boardedAt)),
          row('Destination', destLabel),
          row('Actual arrival', _fmtTime(t.reachedAt ?? t.deboardedAt)),
          row(
              'Distance',
              distKm != null
                  ? '${distKm.toStringAsFixed(1)} km'
                  : 'Not available'),
          row(
              'Travel duration',
              durSec != null
                  ? '${(durSec / 60).round()} min'
                  : 'Not available'),
          row('Last GPS update', _fmtTime(lastUpdate)),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),
          // Compact action row (no separate Actions card)
          Wrap(spacing: 8, runSpacing: 8, children: [
            _smallAction(Icons.ios_share_rounded, 'Share', () => _shareTrip(t)),
            _smallAction(Icons.download_rounded, 'Download report',
                () => _downloadReport(t)),
            _smallAction(Icons.report_gmailerrorred_rounded, 'Report issue',
                () => _showReportIssueSheet(t)),
            _smallAction(Icons.directions_outlined, 'Directions',
                () => _openDirections(t)),
          ]),
        ]));
  }

  Widget _statusPill(String status, bool isDark) {
    final done = status == 'Completed';
    final inProgress = status == 'In progress';
    final Color fg;
    final Color bg;
    if (done) {
      fg = const Color(0xFF0F9D58);
      bg = const Color(0xFF0F9D58).withValues(alpha: 0.14);
    } else if (inProgress) {
      fg = AppTheme.accentTeal;
      bg = AppTheme.accentTeal.withValues(alpha: 0.14);
    } else {
      fg = isDark ? Colors.white70 : const Color(0xFF444444);
      bg = isDark
          ? Colors.white.withValues(alpha: 0.08)
          : const Color(0xFFEEEEEE);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(status,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style:
              TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Widget _smallAction(IconData icon, String label, VoidCallback onTap) {
    final fg = AppTheme.accentTeal;
    final border = AppTheme.accentTeal.withValues(alpha: 0.35);
    return OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 16),
        label: Text(label),
        style: OutlinedButton.styleFrom(
            foregroundColor: fg,
            side: BorderSide(color: border),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            textStyle:
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10))));
  }

  Future<void> _openDirections(StudentBusTransit t) async {
    final pickup = resolvePickupSpot(t);
    final dest = resolveDestinationSpot(t);
    if (pickup == null || dest == null) {
      _snack('Pickup or destination coordinates are not available.');
      return;
    }
    final uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&origin=${pickup.latitude},${pickup.longitude}&destination=${dest.latitude},${dest.longitude}&travelmode=driving');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) _snack('Could not open maps.');
  }

  Widget _buildLiveTracking(bool isDark, Color surface, Color border,
      Color text, Color sub, StudentBusTransit t) {
    final hasEta = t.estimatedMinutes > 0 && t.isOnBus && !t.isConfirmedArrival;
    final etaText =
        hasEta ? '${t.estimatedMinutes} min (estimated)' : 'Unavailable';
    final lastUpdate = t.lastFixReceivedAt;
    final stale = lastUpdate != null &&
        DateTime.now().difference(lastUpdate).inMinutes > 5;
    final conn = t.isServerStream
        ? (stale ? 'Stale GPS data' : 'Connected')
        : 'Last server sync';
    String status;
    if (t.isConfirmedArrival || t.isReached) {
      status = t.destinationType == TransitDestinationType.school
          ? 'Reached school'
          : 'Reached home';
    } else if (t.isOnBus && t.isVehicleMoving) {
      status = (hasEta && t.estimatedMinutes <= 5)
          ? 'Approaching destination'
          : 'On the way';
    } else if (t.isOnBus) {
      status = 'Trip started';
    } else {
      status = 'Waiting for bus';
    }
    Widget row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          SizedBox(
              width: 120,
              child: Text(k, style: TextStyle(fontSize: 12, color: sub))),
          Expanded(
              child: Text(v,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, color: text)))
        ]));
    return _card(isDark, surface, border,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: _sectionTitle('Live tracking', text)),
            Text(conn,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: stale
                        ? const Color(0xFFB45309)
                        : const Color(0xFF166534)))
          ]),
          const SizedBox(height: 10),
          row('Status', status),
          row('Bus movement',
              t.isVehicleMoving ? 'Moving' : 'Stopped / waiting'),
          row('ETA', etaText),
          row('Last update', _fmtTime(lastUpdate)),
          if (stale)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Location is stale. Showing last known position.',
                    style: TextStyle(
                        fontSize: 11, color: const Color(0xFFB45309)))),
        ]));
  }

  Widget _buildBusDriver(bool isDark, Color surface, Color border, Color text,
      Color sub, StudentBusTransit t) {
    Widget line(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          SizedBox(
              width: 120,
              child: Text(k, style: TextStyle(fontSize: 12, color: sub))),
          Expanded(
              child: Text(v,
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, color: text)))
        ]));
    final hasDriverPhone = t.driverPhone.trim().isNotEmpty;
    return _card(isDark, surface, border,
        padding: EdgeInsets.zero,
        child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: _showBusDetails,
              onExpansionChanged: (v) => setState(() => _showBusDetails = v),
              tilePadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              iconColor: sub,
              collapsedIconColor: sub,
              title: Text('Bus & driver details',
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: text)),
              subtitle: Text('Authorized transport information',
                  style: TextStyle(fontSize: 11, color: sub)),
              children: [
                line('Bus number',
                    t.busNumber.isNotEmpty ? t.busNumber : 'Not available'),
                line(
                    'Route',
                    t.destinationType == TransitDestinationType.school
                        ? 'Home to School'
                        : 'School to Home'),
                line(
                    'Driver',
                    t.driverName.trim().isNotEmpty
                        ? t.driverName
                        : 'Not available'),
                line('Contact',
                    hasDriverPhone ? t.driverPhone : 'Not available'),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                      child: OutlinedButton.icon(
                          onPressed: hasDriverPhone
                              ? () => _confirmCall(t.driverPhone)
                              : null,
                          icon: const Icon(Icons.call_rounded, size: 18),
                          label: const Text('Call Driver'),
                          style: _neutralBtnStyle(isDark))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: OutlinedButton.icon(
                          onPressed: _contactSchoolTransport,
                          icon:
                              const Icon(Icons.support_agent_rounded, size: 18),
                          label: const Text('School Transport'),
                          style: _neutralBtnStyle(isDark))),
                ]),
                if (!hasDriverPhone)
                  Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                          'Driver contact is shown only when provided by the school.',
                          style: TextStyle(fontSize: 11, color: sub))),
              ],
            )));
  }

  ButtonStyle _neutralBtnStyle(bool isDark) {
    final fg = AppTheme.accentTeal;
    final border = AppTheme.accentTeal.withValues(alpha: 0.35);
    return OutlinedButton.styleFrom(
        foregroundColor: fg,
        side: BorderSide(color: border),
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)));
  }

  Future<void> _confirmCall(String phone) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Call driver?'),
              content: Text('This will open the phone dialer for $phone.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accentTeal),
                    child: const Text('Call'))
              ],
            ));
    if (ok != true) return;
    final uri = Uri(scheme: 'tel', path: phone.trim());
    final launched = await launchUrl(uri);
    if (!launched && mounted) _snack('Could not start call.');
  }

  Future<void> _contactSchoolTransport() async {
    final ctrl = context.read<ParentController>();
    final contacts = ctrl.supportContacts;
    if (contacts.isEmpty) {
      _snack('School transport contact is not available.');
      return;
    }
    Map<String, String> pick = contacts.first;
    for (final c in contacts) {
      final role = (c['role'] ?? '').toLowerCase();
      if (role.contains('transport') ||
          role.contains('admin') ||
          role.contains('office')) {
        pick = c;
        break;
      }
    }
    final phone = (pick['phone'] ?? '').trim();
    final name = (pick['label'] ?? pick['name'] ?? 'School transport').trim();
    if (phone.isEmpty) {
      _snack('$name contact number is not available.');
      return;
    }
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(name),
              content: Text('Call $phone?'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accentTeal),
                    child: const Text('Call'))
              ],
            ));
    if (ok != true) return;
    final launched = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!launched && mounted) _snack('Could not start call.');
  }

  Widget _buildActivity(
      bool isDark,
      Color surface,
      Color border,
      Color text,
      Color sub,
      StudentBusTransit t,
      List<ParentNotificationMessage> notifications) {
    final events = <_Event>[];
    final busLabel = t.busNumber.trim();
    events.add(_Event(
        'Bus assigned',
        busLabel.isNotEmpty ? busLabel : 'Bus assigned for this trip',
        t.boardedAt,
        Icons.directions_bus_rounded));
    events.add(_Event(
        'Student picked up',
        t.pickupLocation.isNotEmpty
            ? 'From ${cleanPickupName(t.pickupLocation)}'
            : 'Pickup confirmed',
        t.boardedAt,
        Icons.hail_rounded));
    if (t.isOnBus && !t.isConfirmedArrival)
      events.add(_Event(
          'On the way',
          t.destinationType == TransitDestinationType.school
              ? 'Heading to school campus'
              : 'Heading home',
          t.lastFixReceivedAt ?? t.boardedAt,
          Icons.navigation_rounded));
    if (t.reachedAt != null || t.isReached)
      events.add(_Event(
          t.destinationType == TransitDestinationType.school
              ? 'Reached school'
              : 'Reached home',
          t.destinationTitle,
          t.reachedAt ?? t.lastFixReceivedAt ?? t.boardedAt,
          Icons.flag_rounded));
    if (t.deboardedAt != null)
      events.add(_Event('Student dropped off', 'Trip completed safely',
          t.deboardedAt!, Icons.check_circle_rounded));
    for (final n in notifications) {
      if (_inRange(n.timestamp))
        events.add(_Event(
            n.title, n.message, n.timestamp, Icons.notifications_none_rounded));
    }
    final deduped = <_Event>[];
    for (final e in events) {
      final exists = deduped.any((x) =>
          x.title == e.title &&
          (x.time.difference(e.time).inMinutes).abs() <= 2);
      if (!exists) deduped.add(e);
    }
    deduped.sort((a, b) => b.time.compareTo(a.time));

    return _card(isDark, surface, border,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _sectionTitle('Trip activity', text),
          const SizedBox(height: 12),
          for (var i = 0; i < deduped.length; i++)
            _timelineRow(
                deduped[i], i == deduped.length - 1, isDark, text, sub),
        ]));
  }

  Widget _timelineRow(_Event e, bool last, bool isDark, Color text, Color sub) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
          width: 24,
          child: Column(children: [
            Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                    color: isDark ? Colors.white70 : const Color(0xFF444444),
                    shape: BoxShape.circle)),
            if (!last)
              Container(
                  width: 1.5,
                  height: 48,
                  color: isDark ? Colors.white12 : const Color(0xFFDCDCDC))
          ])),
      const SizedBox(width: 10),
      Expanded(
          child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Expanded(
                          child: Text(e.title,
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: text))),
                      Text(_fmtTime(e.time),
                          style: TextStyle(fontSize: 11, color: sub))
                    ]),
                    const SizedBox(height: 3),
                    Text(e.subtitle,
                        style:
                            TextStyle(fontSize: 12, height: 1.35, color: sub))
                  ]))),
    ]);
  }

  Future<void> _shareTrip(StudentBusTransit t) async {
    // Try server-generated secure share link first.
    final tripId = t.tripId ?? '';
    if (tripId.isNotEmpty) {
      final url = await context.read<ParentController>().createTripShareLink(tripId);
      if (url != null && url.isNotEmpty) {
        await SharePlus.instance.share(ShareParams(text: url, subject: 'IntelliAttend Trip'));
        return;
      }
    }
    // Fall back to local text summary (no fake link).
    final dist = derivedDistanceKm(t);
    final dur = derivedElapsedSec(t);
    final dest = t.destinationType == TransitDestinationType.school
        ? 'School Campus'
        : 'Home';
    final msg = StringBuffer()
      ..writeln('IntelliAttend Trip')
      ..writeln('Student: ${widget.child.name}')
      ..writeln('Date: ${_fmtDate(t.boardedAt)}')
      ..writeln('Bus: ${t.busNumber}')
      ..writeln(
          'Pickup: ${t.pickupLocation.isNotEmpty ? cleanPickupName(t.pickupLocation) : "Not available"} (${_fmtTime(t.boardedAt)})')
      ..writeln(
          'Destination: $dest (${_fmtTime(t.reachedAt ?? t.deboardedAt)})')
      ..writeln('Status: ${_statusLabel(t)}');
    if (dist != null) msg.writeln('Distance: ${dist.toStringAsFixed(1)} km');
    if (dur != null) msg.writeln('Duration: ${(dur / 60).round()} min');
    msg.writeln(
        'Note: Shared as trip summary from the app. Secure server-authorized live-tracking link requires backend support.');
    await SharePlus.instance.share(ShareParams(
        text: msg.toString().trim(), subject: 'IntelliAttend Trip'));
  }

  Future<void> _downloadReport(StudentBusTransit t) async {
    // Try server-authorized PDF first.
    final tripId = t.tripId ?? '';
    if (tripId.isNotEmpty) {
      final bytes = await context.read<ParentController>().fetchTripReport(tripId);
      if (bytes != null && bytes.isNotEmpty) {
        try {
          await Printing.sharePdf(bytes: Uint8List.fromList(bytes), filename: 'trip_report_${widget.child.id}_${t.boardedAt.millisecondsSinceEpoch}.pdf');
          return;
        } catch (_) {}
      }
    }
    // Fall back to local PDF from real trip data.
    try {
      final dist = derivedDistanceKm(t);
      final dur = derivedElapsedSec(t);
      final dest = t.destinationType == TransitDestinationType.school
          ? 'School Campus'
          : 'Home';
      final doc = pw.Document();
      doc.addPage(pw.MultiPage(
          build: (ctx) => [
                pw.Text('IntelliAttend - Trip Report',
                    style: pw.TextStyle(
                        fontSize: 20, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 12),
                pw.Text('Student: ${widget.child.name}'),
                pw.Text('Date: ${_fmtDate(t.boardedAt)}'),
                pw.Text('Bus: ${t.busNumber}'),
                pw.Text(
                    'Driver: ${t.driverName.isNotEmpty ? t.driverName : "Not available"}'),
                pw.SizedBox(height: 8),
                pw.Text(
                    'Pickup: ${t.pickupLocation.isNotEmpty ? cleanPickupName(t.pickupLocation) : "Not available"}'),
                pw.Text('Actual pickup: ${_fmtTime(t.boardedAt)}'),
                pw.Text('Destination: $dest'),
                pw.Text(
                    'Actual arrival: ${_fmtTime(t.reachedAt ?? t.deboardedAt)}'),
                pw.Text('Status: ${_statusLabel(t)}'),
                pw.Text(
                    'Distance: ${dist != null ? "${dist.toStringAsFixed(1)} km" : "Not available"}'),
                pw.Text(
                    'Duration: ${dur != null ? "${(dur / 60).round()} min" : "Not available"}'),
                pw.SizedBox(height: 10),
                pw.Text(
                    'Generated from real trip data in the IntelliAttend Parent app.',
                    style: const pw.TextStyle(fontSize: 10)),
              ]));
      await Printing.sharePdf(
          bytes: await doc.save(),
          filename:
              'trip_report_${widget.child.id}_${t.boardedAt.millisecondsSinceEpoch}.pdf');
    } catch (e) {
      if (mounted) _snack('Could not generate report.');
    }
  }

  void _showReportIssueSheet(StudentBusTransit t) {
    final desc = TextEditingController();
    String category = 'Incorrect pickup location';
    final categories = const [
      'Incorrect pickup location',
      'Incorrect drop location',
      'Missing trip',
      'Incorrect trip time',
      'GPS tracking problem',
      'Incorrect bus/driver information',
      'Route deviation concern',
      'Other'
    ];
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final bg = isDark ? const Color(0xFF141414) : Colors.white;
          final text = isDark ? Colors.white : const Color(0xFF111111);
          final sub = isDark ? Colors.white60 : const Color(0xFF666666);
          return StatefulBuilder(builder: (ctx, setModalState) {
            return Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.of(ctx).viewInsets.bottom),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  decoration: BoxDecoration(
                      color: bg,
                      borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(24))),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                            child: Container(
                                width: 36,
                                height: 4,
                                decoration: BoxDecoration(
                                    color: Colors.grey.withValues(alpha: 0.4),
                                    borderRadius: BorderRadius.circular(2)))),
                        const SizedBox(height: 14),
                        Text('Report issue',
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: text)),
                        const SizedBox(height: 4),
                        Text('Trip: ${t.busNumber} • ${_fmtDate(t.boardedAt)}',
                            style: TextStyle(fontSize: 12, color: sub)),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: category,
                          isExpanded: true,
                          menuMaxHeight: 320,
                          items: categories
                              .map((c) => DropdownMenuItem<String>(
                                  value: c,
                                  child: Text(c,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13))))
                              .toList(),
                          onChanged: (v) =>
                              setModalState(() => category = v ?? category),
                          decoration: const InputDecoration(
                              labelText: 'Category',
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 14)),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                            controller: desc,
                            maxLines: 4,
                            maxLength: 500,
                            decoration: const InputDecoration(
                                labelText: 'Description',
                                hintText: 'Describe the issue briefly',
                                border: OutlineInputBorder())),
                        const SizedBox(height: 8),
                        SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: () async {
                                final textVal = desc.text.trim();
                                if (textVal.isEmpty) {
                                  _snack('Please add a short description.');
                                  return;
                                }
                                Navigator.pop(ctx);
                                // Attempt backend submission; fall back to
                                // honest unavailable state if endpoint missing.
                                try {
                                  final res = await context.read<ParentController>().submitReportIssue(
                                        tripId: t.tripId ?? '',
                                        category: category,
                                        description: textVal,
                                      );
                                  if (res != null && res.isNotEmpty) {
                                    _snack('Issue submitted. Reference: $res');
                                  } else {
                                    _snack(
                                        'Not submitted: no transport issue-report backend is configured. No fake submission was recorded.');
                                  }
                                } catch (e) {
                                  _snack(
                                      'Not submitted: no transport issue-report backend is configured. No fake submission was recorded.');
                                }
                              },
                              style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.accentTeal,
                                  foregroundColor: Colors.black,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12))),
                              child: const Text('Submit report'),
                            )),
                        const SizedBox(height: 6),
                        Text(
                            'Reports are submitted only after backend confirmation. This app will not claim submission without it.',
                            style: TextStyle(fontSize: 11, color: sub)),
                      ]),
                ));
          });
        }).whenComplete(desc.dispose);
  }

  void _showNotificationsSheet(BuildContext context,
      List<ParentNotificationMessage> items, bool isDark) {
    showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (ctx) => Container(
              height: MediaQuery.of(ctx).size.height * 0.7,
              decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF141414) : Colors.white,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24))),
              child: Column(children: [
                const SizedBox(height: 10),
                Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2))),
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                    child: Row(children: [
                      Expanded(
                          child: Text('Trip notifications',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF111111)))),
                      IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(ctx),
                          icon: Semantics(
                            label: 'Close',
                            button: true,
                            child: const Icon(Icons.close_rounded),
                          ))
                    ])),
                Expanded(
                    child: items.isEmpty
                        ? Center(
                            child: Text('No notifications yet.',
                                style: TextStyle(
                                    color: isDark
                                        ? Colors.white60
                                        : const Color(0xFF666666))))
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                            itemCount: items.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (ctx, i) {
                              final n = items[i];
                              return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(
                                      n.isRead
                                          ? Icons.notifications_none_rounded
                                          : Icons.notifications_active_rounded,
                                      color: n.isRead
                                          ? const Color(0xFF9A9A9A)
                                          : const Color(0xFF1C1C1E)),
                                  title: Text(n.title,
                                      style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: n.isRead
                                              ? FontWeight.w500
                                              : FontWeight.w700)),
                                  subtitle: Text(n.message,
                                      style: const TextStyle(fontSize: 12)),
                                  trailing: Text(_fmtTime(n.timestamp),
                                      style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF8A8A8A))));
                            })),
              ]),
            ));
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

class _DotMarker extends StatelessWidget {
  final Color color;
  final IconData icon;
  const _DotMarker({required this.color, required this.icon});
  @override
  Widget build(BuildContext context) => Container(
      decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: color, width: 3),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.15), blurRadius: 6)
          ]),
      child: Icon(icon, size: 14, color: color));
}

class _Event {
  final String title;
  final String subtitle;
  final DateTime time;
  final IconData icon;
  const _Event(this.title, this.subtitle, this.time, this.icon);
}
