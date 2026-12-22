import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intelli_attend_faculty/main.dart' as app;

/// Smoothness trace for the Parent app (physical device, profile mode):
///   flutter test integration_test/perf_trace_test.dart -d <device> --profile
///
/// Uses binding.watchPerformance (the current IntegrationTestWidgetsFlutterBinding
/// API; traceAction/TimelineSummary were removed in newer SDKs). ADB gfxinfo
/// remains the primary smoothness source (see scripts/perf_measure.ps1).
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('perf trace: launch, switch tabs, scroll', (tester) async {
    await binding.watchPerformance(
      () async {
        app.main();
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));

        // Switch bottom-nav tabs if present on this build/state.
        for (final icon in [
          Icons.school_rounded,
          Icons.chat_bubble_rounded,
          Icons.campaign_rounded,
          Icons.person_rounded,
        ]) {
          final finder = find.byIcon(icon);
          if (finder.evaluate().isNotEmpty) {
            await tester.tap(finder.first);
            await tester.pump(const Duration(milliseconds: 800));
          }
        }

        // Back home, then scroll the dashboard list up/down several times.
        final home = find.byIcon(Icons.dashboard_rounded);
        if (home.evaluate().isNotEmpty) {
          await tester.tap(home.first);
          await tester.pump(const Duration(milliseconds: 800));
        }
        final list = find.byType(ListView);
        if (list.evaluate().isNotEmpty) {
          for (var i = 0; i < 5; i++) {
            await tester.drag(list.first, const Offset(0, -400));
            await tester.pump(const Duration(milliseconds: 300));
            await tester.drag(list.first, const Offset(0, 400));
            await tester.pump(const Duration(milliseconds: 300));
          }
        }
        await tester.pump(const Duration(seconds: 1));
      },
      reportKey: 'perf_trace',
    );

    final data = binding.reportData?['perf_trace'];
    // ignore: avoid_print
    print('PERF_SUMMARY $data');

    try {
      final file = File('perf-report/timeline-summary.json');
      await file.create(recursive: true);
      await file.writeAsString(jsonEncode(data ?? {}));
    } catch (_) {
      // Printed summary above is the portable record.
    }
  });
}
