import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/firebase_core_platform_interface.dart';
import 'package:firebase_core_platform_interface/src/pigeon/messages.pigeon.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:intelli_attend_faculty/main.dart';

class _FakeFirebaseCoreApi extends FirebaseCoreHostApi {
  static CoreInitializeResponse response(String name) => CoreInitializeResponse(
        name: name,
        options: CoreFirebaseOptions(
          apiKey: 'test-api-key',
          appId: '1:1234567890:android:test',
          messagingSenderId: '1234567890',
          projectId: 'test-project',
        ),
        isAutomaticDataCollectionEnabled: true,
        pluginConstants: const <String, dynamic>{},
      );

  @override
  Future<List<CoreInitializeResponse>> initializeCore() async =>
      [response('[DEFAULT]')];

  @override
  Future<CoreInitializeResponse> initializeApp(
    String appName,
    CoreFirebaseOptions initializeAppRequest,
  ) async =>
      response(appName);
}

/// Baseline smoke test that verifies the Faculty [IntelliAttendApp] widget
/// tree can mount without throwing.
///
/// Supplies [persistenceFuture] and [backgroundFuture] as required named
/// parameters — both resolve immediately — so the test focuses purely on
/// widget-tree construction rather than async boot sequencing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    const authChannel = MethodChannel('plugins.flutter.io/firebase_auth');
    messenger.setMockMethodCallHandler(authChannel, (call) async {
      if (call.method == 'Auth#registerAuthStateListener') return 0;
      if (call.method == 'Auth#currentUser') return null;
      return null;
    });

    MethodChannelFirebase.api = _FakeFirebaseCoreApi();
    await Firebase.initializeApp();
  });

  testWidgets('Faculty Application Baseline Boot Test',
      (WidgetTester tester) async {
    final mockPersistenceFuture = Future<void>.value();

    await tester.pumpWidget(
      IntelliAttendApp(
        persistenceFuture: mockPersistenceFuture,
        backgroundFuture: Future<void>.value(),
        firebaseReady: Future<void>.value(),
      ),
    );

    expect(find.byType(IntelliAttendApp), findsOneWidget);
  });
}
