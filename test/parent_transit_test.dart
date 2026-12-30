import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intelli_attend_faculty/Core/Models/websocket_event.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Parent/Controllers/parent_controller.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Parent/Models/parent_models.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Parent/Widgets/bus_trip_history_sheet.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Parent/Widgets/fullscreen_bus_map_view.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Parent/Widgets/google_bus_map_markers.dart';
import 'package:intelli_attend_faculty/Services/road_route_service.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    const notifications =
        MethodChannel('dexterous.com/flutter/local_notifications');
    messenger.setMockMethodCallHandler(notifications, (call) async {
      if (call.method == 'initialize') return true;
      return null;
    });

    const secureStorage =
        MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    messenger.setMockMethodCallHandler(secureStorage, (call) async {
      if (call.method == 'read') return null;
      if (call.method == 'write' || call.method == 'delete') return null;
      return null;
    });

    const connectivity =
        MethodChannel('dev.fluttercommunity.plus/connectivity');
    messenger.setMockMethodCallHandler(connectivity, (call) async {
      if (call.method == 'check') return <String>['wifi'];
      return null;
    });

    const hardware = MethodChannel('com.intelliattend.faculty/hardware');
    messenger.setMockMethodCallHandler(hardware, (call) async {
      if (call.method == 'getDeviceMetadata') {
        return <String, dynamic>{'device_id': 'test_device'};
      }
      if (call.method == 'isDeviceRooted') return false;
      if (call.method == 'getMonotonicTime') return 0;
      return null;
    });
  });

  ChildProfile testChild({String id = 'child_1'}) => ChildProfile(
        id: id,
        name: 'Test Child',
        rollNumber: '1',
        program: 'Class 10',
        semester: 'A',
        avatarUrl: 'preset:aarav',
        bloodGroup: '--',
        mentorName: '--',
        mentorPhone: '--',
        overallAttendance: 0,
      );

  group('Parent Bus RFID Transit Tests', () {
    test('Default normal state: no transit until server reports RFID trip', () {
      final controller = ParentController();
      expect(controller.isChildOnBus, isFalse);
      expect(controller.activeChildTransit, isNull);
      controller.dispose();
    });

    test('Server RFID bus_transit_update starts real on-bus tracking only', () {
      final controller = ParentController();
      addTearDown(controller.dispose);
      controller.seedChildrenForTest([testChild()]);

      // Local tap helper must NOT fabricate an on-bus trip.
      controller.tapRfidBoardBus('child_1');
      expect(controller.isChildOnBus, isFalse);

      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_rfid_1',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'bus_number': 'Bus #14',
        'card_uid': 'RFID-88391-A',
        'lat': 15.4652,
        'lng': 78.4535,
      }));
      expect(controller.isChildOnBus, isTrue);
      final transit = controller.activeChildTransit!;
      expect(transit.isServerStream, isTrue);
      expect(transit.tripId, equals('trip_rfid_1'));
      expect(transit.busNumber, equals('Bus #14'));
      expect(transit.rfidCardNumber, equals('RFID-88391-A'));

      // Local deboard helper cannot end a server-confirmed trip.
      controller.tapRfidDeboardBus('child_1');
      expect(controller.isChildOnBus, isTrue);

      // Only a confirmed server arrival marks the trip ended (UI closes after
      // its 5s arrival grace period, server refresh removes isOnBus).
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_rfid_1',
        'stage': 'reached_school',
        'direction': 'IN',
        'is_on_bus': false,
        'reached_at': DateTime.now().toUtc().toIso8601String(),
        'lat': 15.4652,
        'lng': 78.4535,
      }));
      expect(controller.childTransit('child_1')!.isConfirmedArrival, isTrue);
    });

    test('Multi-child switcher preserves server-confirmed transit states', () {
      final controller = ParentController();
      addTearDown(controller.dispose);
      controller.seedChildrenForTest([testChild(), testChild(id: 'child_2')]);

      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_child1',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'lat': 15.4652,
        'lng': 78.4535,
      }));
      expect(controller.isChildIdOnBus('child_1'), isTrue);
      expect(controller.isChildIdOnBus('child_2'), isFalse);

      controller.switchChild('child_2');
      expect(controller.isChildOnBus, isFalse);

      controller.switchChild('child_1');
      expect(controller.isChildOnBus, isTrue);
    });

    test('onBusChildId finds the on-bus child when another child is active',
        () {
      final controller = ParentController();
      addTearDown(controller.dispose);
      // Active child is child_1 (default); bus trip is for child_2.
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_2',
        'trip_id': 'trip_child2',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'bus_number': 'Bus #14',
        'lat': 15.4652,
        'lng': 78.4535,
      }));
      expect(controller.activeChildId, isNot('child_2'));
      expect(controller.onBusChildId, equals('child_2'));
      expect(controller.onBusTransit?.tripId, equals('trip_child2'));
    });

    test('StudentBusTransit.fromJson parses live non-Bangalore GPS & direction',
        () {
      final transit = StudentBusTransit.fromJson('child_1', {
        'trip_id': 'trip_901',
        'stage': 'boarded',
        'direction': 'OUT',
        'bus_number': 'Bus 09',
        'card_uid': 'A1B2C3D4',
        'pickup_location': 'Jubilee Hills Checkpost',
        'pickup_lat': 17.4285,
        'pickup_lng': 78.4126,
        'current_lat': 17.4310,
        'current_lng': 78.4190,
        'speed_kph': 34.5,
        'dest_lat': 17.4480,
        'dest_lng': 78.3910,
        'track': [
          {'lat': 17.4285, 'lng': 78.4126, 'speed_kph': 12.0},
          {'lat': 17.4310, 'lng': 78.4190, 'speed_kph': 34.5},
        ],
      });

      expect(transit.isServerStream, isTrue);
      expect(transit.isOnBus, isTrue);
      expect(transit.tripId, equals('trip_901'));
      expect(transit.destinationType, equals(TransitDestinationType.home));
      expect(transit.rfidCardNumber, equals('A1B2C3D4'));
      expect(transit.pickupLocation, equals('Jubilee Hills Checkpost'));
      expect(transit.currentSpeed, equals(34.5));
      expect(transit.liveBusPosition, equals((17.4310, 78.4190)));
      expect(
          transit.routePoints,
          equals([
            [17.4285, 78.4126],
            [17.4310, 78.4190],
          ]));
      expect(transit.hasValidGps, isTrue);
    });

    test('StudentBusTransit.fromJson parses old payload with no trip-stats keys as null', () {
      final transit = StudentBusTransit.fromJson('child_1', {
        'trip_id': 'trip_old',
        'stage': 'boarded',
        'bus_number': 'Bus 09',
        'card_uid': 'A1B2C3D4',
        'pickup_location': 'Jubilee Hills Checkpost',
        'pickup_lat': 17.4285,
        'pickup_lng': 78.4126,
        'current_lat': 17.4310,
        'current_lng': 78.4190,
        'speed_kph': 34.5,
      });
      expect(transit.tripTimeSec, isNull);
      expect(transit.elapsedSec, isNull);
      expect(transit.distanceKm, isNull);
      expect(transit.avgSpeedKph, isNull);
      expect(transit.maxSpeedKph, isNull);
      expect(transit.haltedTimeSec, isNull);
      expect(transit.stopsCount, isNull);
      expect(transit.splits, isNull);
      expect(transit.tripTimeline, isNull);
    });

    test(
        'WebSocket incremental GPS updates preserve metadata and emit notifications',
        () {
      final controller = ParentController();
      addTearDown(controller.dispose);
      controller.seedChildrenForTest([testChild()]);

      // 1. Initial NFC boarding push from server
      final boardEvent = WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_live_1',
        'stage': 'boarded',
        'bus_number': 'Bus #22',
        'route_name': 'West Express',
        'pickup_location': 'Madhapur Main Stop',
        'pickup_lat': 17.4483,
        'pickup_lng': 78.3915,
        'lat': 17.4483,
        'lng': 78.3915,
        'speed_kph': 18.0,
      });
      expect(boardEvent.type, equals(WsEventType.busTransitUpdate));
      controller.handleWsEventForTest(boardEvent);

      final first = controller.childTransit('child_1')!;
      expect(first.isOnBus, isTrue);
      expect(first.isServerStream, isTrue);
      expect(first.busNumber, equals('Bus #22'));
      expect(first.pickupLocation, equals('Madhapur Main Stop'));
      // Initial app-open restore never creates phantom boarding notifications;
      // only a genuine mid-session transition emits one (asserted below).

      // 2. Subsequent lightweight GPS coordinate push
      final gpsEvent = WebSocketEvent.fromJson({
        'type': 'bus_location_update',
        'child_id': 'child_1',
        'trip_id': 'trip_live_1',
        'stage': 'in_transit',
        'lat': 17.4520,
        'lng': 78.3960,
        'speed_kph': 41.0,
      });
      expect(gpsEvent.type, equals(WsEventType.busLocationUpdate));
      controller.handleWsEventForTest(gpsEvent);

      final moved = controller.childTransit('child_1')!;
      expect(moved.busNumber, equals('Bus #22'));
      expect(moved.pickupLocation, equals('Madhapur Main Stop'));
      expect(moved.currentSpeed, equals(41.0));
      expect(moved.isVehicleMoving, isTrue);
      expect(moved.liveBusPosition, equals((17.4520, 78.3960)));
      expect(moved.routePoints.length, greaterThanOrEqualTo(2));

      // 3. Reached notification via FCM / WS
      controller.handleFcmEventForTest({
        'type': 'bus_transit_update',
        'student_id': 'child_1',
        'trip_id': 'trip_live_1',
        'stage': 'alighted',
        'direction': 'IN',
        'destination_campus': 'Main Campus Gate',
      });
      final arrived = controller.childTransit('child_1')!;
      expect(arrived.isReached, isTrue);
      expect(
        controller.notifications.any(
          (n) => n.title.contains('REACHED SCHOOL'),
        ),
        isTrue,
      );
    });

    test(
        'Step 0 regression: is_on_bus=false without confirmed arrival during IN trip does not exit',
        () {
      final controller = ParentController();
      addTearDown(controller.dispose);

      // Student boards bus (IN trip active).
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_in_guard',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'lat': 15.4652,
        'lng': 78.4535,
      }));
      expect(controller.isChildIdOnBus('child_1'), isTrue);

      // Spurious /transit poll or WS packet with is_on_bus=false but no
      // confirmed arrival (stage != alighted/reached* and reached_at == null).
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_in_guard',
        'stage': 'in_transit',
        'direction': 'IN',
        'is_on_bus': false,
        'lat': 15.4655,
        'lng': 78.4539,
      }));

      final current = controller.childTransit('child_1')!;
      expect(current.isOnBus, isTrue);
      expect(current.isConfirmedArrival, isFalse);
      expect(current.reachedAt, isNull);
    });

    testWidgets(
        'Step 0 regression: FullscreenOnlyMapView stays open on unconfirmed is_on_bus=false and exits 5s after alighted with reached_at',
        (tester) async {
      final controller = ParentController();

      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_exit_5s',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'bus_number': 'Bus #14',
        'lat': 15.4652,
        'lng': 78.4535,
      }));

      final initialTransit = controller.childTransit('child_1')!;
      controller.seedChildrenForTest([testChild()]);
      final child = controller.children.firstWhere((c) => c.id == 'child_1');

      await tester.pumpWidget(
        ChangeNotifierProvider<ParentController>.value(
          value: controller,
          child: MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: TextButton(
                  onPressed: () {
                    Navigator.of(ctx).push(
                      MaterialPageRoute<void>(
                        builder: (_) => FullscreenOnlyMapView(
                          child: child,
                          initialTransit: initialTransit,
                          onDeboardTap: () {},
                        ),
                      ),
                    );
                  },
                  child: const Text('Open Map'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Map'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(FullscreenOnlyMapView), findsOneWidget);

      // 1. Unconfirmed is_on_bus=false must NOT schedule exit or pop map.
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_exit_5s',
        'stage': 'in_transit',
        'direction': 'IN',
        'is_on_bus': false,
      }));
      await tester.pump(const Duration(seconds: 6));
      expect(find.byType(FullscreenOnlyMapView), findsOneWidget);
      expect(controller.isChildIdOnBus('child_1'), isTrue);

      // 2. Confirmed arrival (alighted + reached_at) waits 5 s, then exits both.
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_exit_5s',
        'stage': 'alighted',
        'direction': 'OUT',
        'is_on_bus': false,
        'reached_at': DateTime.now().toUtc().toIso8601String(),
      }));
      await tester.pump(); // rebuild widget so _maybeScheduleAutoExit starts the 5 s timer at t=0
      await tester.pump(const Duration(seconds: 4));
      expect(find.byType(FullscreenOnlyMapView), findsOneWidget);
      expect(controller.isChildIdOnBus('child_1'), isTrue);

      await tester.pump(const Duration(seconds: 1, milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(FullscreenOnlyMapView), findsNothing);
      expect(controller.childTransit('child_1')!.isConfirmedArrival, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });

    test(
        'Stale-trip release: 3 consecutive unconfirmed is_on_bus=false responses leave map',
        () {
      final controller = ParentController();
      addTearDown(controller.dispose);

      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_stale_streak',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'lat': 15.4652,
        'lng': 78.4535,
      }));
      expect(controller.isChildIdOnBus('child_1'), isTrue);

      for (var i = 1; i <= 2; i++) {
        controller.handleWsEventForTest(WebSocketEvent.fromJson({
          'type': 'bus_transit_update',
          'child_id': 'child_1',
          'trip_id': 'trip_stale_streak',
          'stage': 'in_transit',
          'direction': 'IN',
          'is_on_bus': false,
        }));
        expect(controller.isChildIdOnBus('child_1'), isTrue,
            reason: 'Response #$i must still hold live map');
      }

      // 3rd consecutive unconfirmed is_on_bus=false triggers stale-trip release.
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_stale_streak',
        'stage': 'idle',
        'direction': 'IN',
        'is_on_bus': false,
      }));
      expect(controller.isChildIdOnBus('child_1'), isFalse);
      expect(controller.childTransit('child_1')!.isConfirmedArrival, isFalse);
    });

    test(
        'Stale-trip release: 5 minutes without a position fix accepts unconfirmed is_on_bus=false',
        () {
      var now = DateTime.utc(2026, 12, 14, 4, 0, 0);
      final controller = ParentController(clock: () => now);
      addTearDown(controller.dispose);

      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_stale_timeout',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'lat': 15.4652,
        'lng': 78.4535,
      }));
      expect(controller.isChildIdOnBus('child_1'), isTrue);

      // Advance clock past 5 minutes with no new position fixes.
      now = now.add(const Duration(minutes: 5, seconds: 1));
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_stale_timeout',
        'stage': 'in_transit',
        'direction': 'IN',
        'is_on_bus': false,
      }));
      expect(controller.isChildIdOnBus('child_1'), isFalse);
      expect(controller.childTransit('child_1')!.isConfirmedArrival, isFalse);
    });

    test(
        'parseServerDateTime handles both naive and timezone-aware ISO strings for reached_at, boarded_at, and deboarded_at',
        () {
      final expectedUtc = DateTime.utc(2026, 12, 14, 3, 7, 8, 123);

      final naiveIso = StudentBusTransit.fromJson('child_1', {
        'trip_id': 'trip_dt_naive',
        'stage': 'alighted',
        'direction': 'OUT',
        'is_on_bus': false,
        'boarded_at': '2026-12-14T03:07:08.123000',
        'reached_at': '2026-12-14 03:07:08.123000',
        'deboarded_at': '2026-12-14T03:07:08.123000',
      });
      expect(naiveIso.boardedAt.toUtc(), equals(expectedUtc));
      expect(naiveIso.reachedAt?.toUtc(), equals(expectedUtc));
      expect(naiveIso.deboardedAt?.toUtc(), equals(expectedUtc));

      final awareIso = StudentBusTransit.fromJson('child_1', {
        'trip_id': 'trip_dt_aware',
        'stage': 'alighted',
        'direction': 'OUT',
        'is_on_bus': false,
        'boarded_at': '2026-12-14T03:07:08.123000Z',
        'reached_at': '2026-12-14T03:07:08.123000+00:00',
        'deboarded_at': '2026-12-14T08:37:08.123000+05:30',
      });
      expect(awareIso.boardedAt.toUtc(), equals(expectedUtc));
      expect(awareIso.reachedAt?.toUtc(), equals(expectedUtc));
      expect(awareIso.deboardedAt?.toUtc(), equals(expectedUtc));
    });
  });

  group('RoadRouteService & Road Polyline Tests', () {
    Dio osrmDio() {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'routes': [
                    {
                      'geometry': {
                        'coordinates': [
                          [78.4000, 17.4500],
                          [78.4010, 17.4510],
                          [78.4025, 17.4520],
                        ],
                      },
                    },
                  ],
                },
              ),
            );
          },
        ),
      );
      return dio;
    }

    test('parseOsrmGeoJson converts GeoJSON [lng, lat] to LatLng(lat, lng)',
        () {
      final parsed = RoadRouteService.parseOsrmGeoJson({
        'routes': [
          {
            'geometry': {
              'coordinates': [
                [78.4001, 17.4501],
                [78.4015, 17.4512],
                [78.4030, 17.4525],
              ],
            },
          },
        ],
      });

      expect(parsed.length, equals(3));
      expect(parsed[0].latitude, closeTo(17.4501, 1e-6));
      expect(parsed[0].longitude, closeTo(78.4001, 1e-6));
      expect(parsed[2].latitude, closeTo(17.4525, 1e-6));
      expect(parsed[2].longitude, closeTo(78.4030, 1e-6));
    });

    test('Suppresses line when stationary within 15m of pickup', () {
      final service = RoadRouteService.withDio(Dio());
      const pickup = LatLng(17.45000, 78.40000);
      const jitterNearPickup = LatLng(17.45005, 78.40004); // ~7m away

      expect(
        RoadRouteService.approxMetersBetween(pickup, jitterNearPickup),
        lessThan(RoadRouteService.minDisplayMeters),
      );
      expect(service.getRouteOrFallback(pickup, jitterNearPickup), isEmpty);
    });

    test('Returns OSRM road route when moved >= 15m and falls back cleanly',
        () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'routes': [
                    {
                      'geometry': {
                        'coordinates': [
                          [78.4000, 17.4500],
                          [78.4010, 17.4510],
                          [78.4025, 17.4520],
                        ],
                      },
                    },
                  ],
                },
              ),
            );
          },
        ),
      );

      final service = RoadRouteService.withDio(dio);
      const pickup = LatLng(17.4500, 78.4000);
      const movedBus = LatLng(17.4520, 78.4025);

      var notified = false;
      final initial = service.getRouteOrFallback(
        pickup,
        movedBus,
        onUpdated: () => notified = true,
      );
      expect(initial, equals([pickup, movedBus]));

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(notified, isTrue);

      final cachedRoad = service.getRouteOrFallback(pickup, movedBus);
      expect(cachedRoad.length, equals(3));
      expect(cachedRoad[1].latitude, closeTo(17.4510, 1e-6));

      final polylines = buildGoogleRoadPolylines(cachedRoad);
      expect(polylines.length, equals(2));
    });

    test('Moving bus beyond cached target: road line ends at moving bus',
        () async {
      final service = RoadRouteService.withDio(osrmDio());
      const pickup = LatLng(17.4500, 78.4000);
      const movedBus = LatLng(17.4520, 78.4025);
      const beyondBus = LatLng(17.4530, 78.4040);

      service.getRouteOrFallback(pickup, movedBus, isMoving: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final roadLine = service.getRouteOrFallback(
        pickup,
        beyondBus,
        targetBus: beyondBus,
        isMoving: true,
      );
      // Road geometry retained, final segment reaches the moving puck.
      expect(roadLine.length, equals(4));
      expect(roadLine[1].latitude, closeTo(17.4510, 1e-6));
      expect(roadLine.last, equals(beyondBus));
    });

    test('Moving bus back along road: line trims instead of overshooting',
        () async {
      final service = RoadRouteService.withDio(osrmDio());
      const pickup = LatLng(17.4500, 78.4000);
      const movedBus = LatLng(17.4520, 78.4025);
      const midBus = LatLng(17.4510, 78.4010);

      service.getRouteOrFallback(pickup, movedBus, isMoving: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final roadLine = service.getRouteOrFallback(
        pickup,
        midBus,
        targetBus: midBus,
        isMoving: true,
      );
      expect(roadLine.last, equals(midBus));
      expect(
        roadLine.any((p) => p == movedBus),
        isFalse,
        reason: 'line must not overshoot past the moving bus',
      );
    });

    test('New tripId discards previous trip cached road line', () async {
      final service = RoadRouteService.withDio(osrmDio());
      const pickup = LatLng(17.4500, 78.4000);
      const movedBus = LatLng(17.4520, 78.4025);
      const midRoadPoint = LatLng(17.4510, 78.4010);

      service.getRouteOrFallback(
        pickup,
        movedBus,
        tripId: 'trip-1',
        isMoving: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        service
            .getRouteOrFallback(
              pickup,
              movedBus,
              tripId: 'trip-1',
              isMoving: true,
            )
            .any((p) => p == midRoadPoint),
        isTrue,
      );

      final newTripLine = service.getRouteOrFallback(
        pickup,
        movedBus,
        tripId: 'trip-2',
        isMoving: true,
      );
      expect(newTripLine, equals([pickup, movedBus]));
    });

    test('OSRM failure: clean fallback without refetching every rebuild',
        () async {
      var requests = 0;
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests++;
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
                error: 'offline',
              ),
            );
          },
        ),
      );
      final service = RoadRouteService.withDio(dio);
      const pickup = LatLng(17.4500, 78.4000);
      const movedBus = LatLng(17.4520, 78.4025);

      expect(
        service.getRouteOrFallback(pickup, movedBus, isMoving: true),
        equals([pickup, movedBus]),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        service.getRouteOrFallback(pickup, movedBus, isMoving: true),
        equals([pickup, movedBus]),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(requests, equals(1));
    });
  });

  group('Step 3 Live WS Location, Link Status & Freshness Tests', () {
    test('Ignores stale and duplicate seq frames; resets seq on new trip_id',
        () {
      var fakeNow = DateTime.utc(2026, 12, 14, 5, 0, 0);
      final controller = ParentController(clock: () => fakeNow);
      addTearDown(controller.dispose);

      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': '10',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'pickup_lat': 15.4650,
        'pickup_lng': 78.4530,
        'lat': 15.4650,
        'lng': 78.4530,
      }));

      // seq 5 arrives (20s gap => ~26 km/h, within the 140 km/h position guard)
      fakeNow = fakeNow.add(const Duration(seconds: 20));
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_location_update',
        'child_id': 'child_1',
        'trip_id': '10',
        'seq': 5,
        'lat': 15.4660,
        'lng': 78.4540,
        'speed_kph': 22.0,
        'heading': 45.0,
      }));
      expect(controller.childTransit('child_1')!.lastSeq, 5);
      expect(controller.childTransit('child_1')!.currentLat, closeTo(15.4660, 1e-6));

      // Duplicate seq 5 -> ignored
      fakeNow = fakeNow.add(const Duration(seconds: 2));
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_location_update',
        'child_id': 'child_1',
        'trip_id': '10',
        'seq': 5,
        'lat': 15.9999,
        'lng': 78.9999,
        'speed_kph': 99.0,
      }));
      expect(controller.childTransit('child_1')!.currentLat, closeTo(15.4660, 1e-6));
      expect(controller.childTransit('child_1')!.currentSpeed, 22.0);

      // Out-of-order stale seq 3 -> ignored
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_location_update',
        'child_id': 'child_1',
        'trip_id': '10',
        'seq': 3,
        'lat': 15.1111,
        'lng': 78.1111,
        'speed_kph': 5.0,
      }));
      expect(controller.childTransit('child_1')!.lastSeq, 5);
      expect(controller.childTransit('child_1')!.currentLat, closeTo(15.4660, 1e-6));

      // Older /transit snapshot seq 4 -> must not overwrite seq 5 coordinates
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': '10',
        'stage': 'boarded',
        'is_on_bus': true,
        'seq': 4,
        'lat': 15.2222,
        'lng': 78.2222,
        'speed_kph': 10.0,
      }));
      expect(controller.childTransit('child_1')!.lastSeq, 5);
      expect(controller.childTransit('child_1')!.currentLat, closeTo(15.4660, 1e-6));

      // New trip_id '11' -> resets seq counter so seq 1 is accepted
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_location_update',
        'child_id': 'child_1',
        'trip_id': '11',
        'seq': 1,
        'lat': 15.4700,
        'lng': 78.4600,
        'speed_kph': 14.0,
      }));
      expect(controller.childTransit('child_1')!.tripId, '11');
      expect(controller.childTransit('child_1')!.lastSeq, 1);
      expect(controller.childTransit('child_1')!.currentLat, closeTo(15.4700, 1e-6));
    });

    testWidgets(
        'bus_link_status offline updates status without exiting FullscreenOnlyMapView',
        (tester) async {
      final controller = ParentController();

      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_link',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'lat': 15.4652,
        'lng': 78.4535,
      }));

      controller.seedChildrenForTest([testChild()]);
      final child = controller.children.firstWhere((c) => c.id == 'child_1');
      final navigatorKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        ChangeNotifierProvider<ParentController>.value(
          value: controller,
          child: MaterialApp(
            navigatorKey: navigatorKey,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(ctx).push(
                        MaterialPageRoute<void>(
                          builder: (_) => FullscreenOnlyMapView(
                            child: child,
                            initialTransit: controller.childTransit('child_1')!,
                            onDeboardTap: () {},
                          ),
                        ),
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(FullscreenOnlyMapView), findsOneWidget);

      // Dispatch bus_link_status online=false -> updates metadata, keeps isOnBus=true, stays on map.
      final linkEvt = WebSocketEvent.fromJson({
        'type': 'bus_link_status',
        'child_id': 'child_1',
        'trip_id': 'trip_link',
        'online': false,
        'last_seen_at': '2026-12-14T05:10:00+00:00',
      });
      expect(linkEvt.type, WsEventType.busLinkStatus);
      controller.handleWsEventForTest(linkEvt);

      await tester.pump(const Duration(seconds: 6));
      expect(controller.isChildIdOnBus('child_1'), isTrue);
      expect(controller.childTransit('child_1')!.busOnline, isFalse);
      expect(controller.childTransit('child_1')!.busLastSeenAt, isNotNull);
      expect(find.byType(FullscreenOnlyMapView), findsOneWidget);

      // Let the in-flight OSRM route mock (HTTP 400) settle before disposal.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });

    test('Freshness label thresholds: <=10s Live, 11..60s Updated Xs ago, >60s Last seen',
        () {
      final t0 = DateTime(2026, 12, 14, 10, 30, 0);

      final live0 = StudentBusTransit.formatFreshnessLabel(
        lastFixAt: t0,
        now: t0,
      );
      expect(live0.label, 'Live');
      expect(live0.isMuted, isFalse);

      final live10 = StudentBusTransit.formatFreshnessLabel(
        lastFixAt: t0,
        now: t0.add(const Duration(seconds: 10)),
      );
      expect(live10.label, 'Live');
      expect(live10.isMuted, isFalse);

      final updated11 = StudentBusTransit.formatFreshnessLabel(
        lastFixAt: t0,
        now: t0.add(const Duration(seconds: 11)),
      );
      expect(updated11.label, 'Updated 11s ago');
      expect(updated11.isMuted, isFalse);

      final updated60 = StudentBusTransit.formatFreshnessLabel(
        lastFixAt: t0,
        now: t0.add(const Duration(seconds: 60)),
      );
      expect(updated60.label, 'Updated 60s ago');
      expect(updated60.isMuted, isFalse);

      final stale61 = StudentBusTransit.formatFreshnessLabel(
        lastFixAt: t0,
        now: t0.add(const Duration(seconds: 61)),
      );
      expect(stale61.label, startsWith('Last seen '));
      expect(stale61.isMuted, isTrue);
    });

    test('/transit poll cadence switches between 12s disconnected and 60s connected',
        () {
      var wsConnected = false;
      final controller = ParentController(
        isWsConnectedOverride: () => wsConnected,
      );
      addTearDown(controller.dispose);

      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_poll',
        'stage': 'boarded',
        'is_on_bus': true,
        'lat': 15.4652,
        'lng': 78.4535,
      }));
      expect(controller.activeTransitPollIntervalForTest,
          const Duration(seconds: 12));

      wsConnected = true;
      controller.handleWsConnectionStateForTest(WsConnectionState.connected);
      expect(controller.activeTransitPollIntervalForTest,
          const Duration(seconds: 60));

      wsConnected = false;
      controller.handleWsConnectionStateForTest(WsConnectionState.disconnected);
      expect(controller.activeTransitPollIntervalForTest,
          const Duration(seconds: 12));
    });

    testWidgets('BusTripHistorySheet updates live while open', (tester) async {
      final controller = ParentController();

      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': 'trip_hist',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'bus_number': 'Bus #14',
        'pickup_lat': 15.4650,
        'pickup_lng': 78.4530,
        'lat': 15.4650,
        'lng': 78.4530,
        'speed_kph': 0.0,
      }));
      controller.seedChildrenForTest([testChild()]);
      final child = controller.children.firstWhere((c) => c.id == 'child_1');

      await tester.pumpWidget(
        ChangeNotifierProvider<ParentController>.value(
          value: controller,
          child: MaterialApp(
            home: Scaffold(
              body: BusTripHistorySheet(
                child: child,
                transit: controller.childTransit('child_1')!,
                notifications: controller.notifications,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('15.46500, 78.45300'), findsWidgets);

      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_location_update',
        'child_id': 'child_1',
        'trip_id': 'trip_hist',
        'seq': 2,
        'lat': 15.4680,
        'lng': 78.4560,
        'speed_kph': 28.0,
      }));
      // Rebuild the sheet with the latest transit snapshot from the controller.
      await tester.pumpWidget(
        ChangeNotifierProvider<ParentController>.value(
          value: controller,
          child: MaterialApp(
            home: Scaffold(
              body: BusTripHistorySheet(
                child: child,
                transit: controller.childTransit('child_1')!,
                notifications: controller.notifications,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.textContaining('15.46800, 78.45600'), findsOneWidget);
      expect(find.textContaining('28 km/h'), findsWidgets);

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });

    test(
        'Re-board seq reset: (a) new run_id resets seq=1 on same trip_id, (b) lower seq in same run_id is ignored, (c) snapshot after re-board applies',
        () {
      var fakeNow = DateTime.utc(2026, 12, 14, 6, 0, 0);
      final controller = ParentController(clock: () => fakeNow);
      addTearDown(controller.dispose);

      // 1. Initial IN boarding + run-1 up to seq 417
      fakeNow = fakeNow.add(const Duration(seconds: 20));
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': '1',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'lat': 15.4650,
        'lng': 78.4530,
      }));
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_location_update',
        'child_id': 'child_1',
        'trip_id': '1',
        'run_id': 'run-1',
        'seq': 417,
        'lat': 15.4660,
        'lng': 78.4540,
        'speed_kph': 20.0,
      }));
      expect(controller.childTransit('child_1')!.lastSeq, 417);
      expect(controller.childTransit('child_1')!.runId, 'run-1');

      // (b) Same run_id with lower seq is ignored
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_location_update',
        'child_id': 'child_1',
        'trip_id': '1',
        'run_id': 'run-1',
        'seq': 400,
        'lat': 15.1111,
        'lng': 78.1111,
        'speed_kph': 5.0,
      }));
      expect(controller.childTransit('child_1')!.lastSeq, 417);
      expect(controller.childTransit('child_1')!.currentLat, closeTo(15.4660, 1e-6));

      // (a) Same trip_id, new run_id restarting at seq=1 IS applied
      fakeNow = fakeNow.add(const Duration(seconds: 20));
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_location_update',
        'child_id': 'child_1',
        'trip_id': '1',
        'run_id': 'run-2',
        'seq': 1,
        'lat': 15.4670,
        'lng': 78.4550,
        'speed_kph': 24.0,
      }));
      expect(controller.childTransit('child_1')!.lastSeq, 1);
      expect(controller.childTransit('child_1')!.runId, 'run-2');
      expect(controller.childTransit('child_1')!.currentLat, closeTo(15.4670, 1e-6));

      // Push run-2 forward to seq=50, then confirm OUT arrival -> resets seq tracking
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_location_update',
        'child_id': 'child_1',
        'trip_id': '1',
        'run_id': 'run-2',
        'seq': 50,
        'lat': 15.4680,
        'lng': 78.4560,
        'speed_kph': 12.0,
      }));
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': '1',
        'stage': 'alighted',
        'direction': 'OUT',
        'is_on_bus': false,
        'reached_at': '2026-12-14T05:34:45Z',
      }));
      expect(controller.childTransit('child_1')!.isConfirmedArrival, isTrue);

      // (c) Re-board IN on same trip_id + reconnect snapshot (even with seq=2 < old 50, no run_id) is NOT blocked
      controller.handleWsEventForTest(WebSocketEvent.fromJson({
        'type': 'bus_transit_update',
        'child_id': 'child_1',
        'trip_id': '1',
        'stage': 'boarded',
        'direction': 'IN',
        'is_on_bus': true,
        'seq': 2,
        'lat': 15.4690,
        'lng': 78.4570,
        'speed_kph': 8.0,
        'boarded_at': '2026-12-14T05:35:21Z',
      }));
      expect(controller.childTransit('child_1')!.isOnBus, isTrue);
      expect(controller.childTransit('child_1')!.isConfirmedArrival, isFalse);
      expect(controller.childTransit('child_1')!.lastSeq, 2);
      expect(controller.childTransit('child_1')!.currentLat, closeTo(15.4690, 1e-6));
    });
  });
}
