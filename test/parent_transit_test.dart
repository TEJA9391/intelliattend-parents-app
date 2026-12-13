import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intelli_attend_faculty/Core/Models/websocket_event.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Parent/Controllers/parent_controller.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Parent/Models/parent_models.dart';
import 'package:intelli_attend_faculty/Presentation/Features/Parent/Widgets/google_bus_map_markers.dart';
import 'package:intelli_attend_faculty/Services/road_route_service.dart';
import 'package:latlong2/latlong.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Parent Bus RFID Transit Tests', () {
    test('Default normal state: Child is not on bus', () {
      final controller = ParentController();
      expect(controller.isChildOnBus, isFalse);
      expect(controller.activeChildTransit, isNotNull);
      expect(controller.activeChildTransit!.isOnBus, isFalse);
      controller.dispose();
    });

    test('Student enters bus & taps RFID: Map transit starts', () {
      final controller = ParentController();
      controller.tapRfidBoardBus('child_1');

      expect(controller.isChildOnBus, isTrue);
      final transit = controller.activeChildTransit!;
      expect(transit.isOnBus, isTrue);
      expect(transit.busNumber, equals('Bus #14'));
      expect(transit.vehiclePlate, equals('KA-04-E-2048'));
      expect(transit.driverName, equals('Ramesh Sharma'));
      expect(transit.rfidCardNumber, equals('RFID-88391-A'));
      expect(transit.estimatedMinutes, equals(14));
      expect(transit.remainingKm, equals(4.8));

      // Student taps RFID on exit/deboard
      controller.tapRfidDeboardBus('child_1');
      expect(controller.isChildOnBus, isFalse);
      controller.dispose();
    });

    test('Multi-child switcher preserves individual transit states', () {
      final controller = ParentController();
      controller.tapRfidBoardBus('child_1');
      expect(controller.isChildIdOnBus('child_1'), isTrue);
      expect(controller.isChildIdOnBus('child_2'), isFalse);

      controller.switchChild('child_2');
      expect(controller.isChildOnBus, isFalse);

      controller.switchChild('child_1');
      expect(controller.isChildOnBus, isTrue);
      controller.dispose();
    });

    test('StudentBusTransit.fromJson parses live non-Bangalore GPS & direction', () {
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
      expect(transit.routePoints, equals([
        [17.4285, 78.4126],
        [17.4310, 78.4190],
      ]));
      expect(transit.hasValidGps, isTrue);
    });

    test('WebSocket incremental GPS updates preserve metadata and emit notifications', () {
      final controller = ParentController();
      addTearDown(controller.dispose);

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
      expect(
        controller.notifications.any(
          (n) => n.title.contains('Bus Started from Madhapur Main Stop'),
        ),
        isTrue,
      );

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
      expect(gpsEvent.type, equals(WsEventType.busTransitUpdate));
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
  });

  group('RoadRouteService & Road Polyline Tests', () {
    test('parseOsrmGeoJson converts GeoJSON [lng, lat] to LatLng(lat, lng)', () {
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

    test('Returns OSRM road route when moved >= 15m and falls back cleanly', () async {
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
  });
}

