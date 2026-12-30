import 'package:flutter/material.dart';

/// Starts/stops an infinite bus-puck pulse controller based on live trip state,
/// app lifecycle and reduced-motion accessibility.
///
/// Keeps completed-trip and backgrounded screens from repainting at 60/120fps
/// for no visual benefit — a concrete battery and frame-smoothness win on both
/// Android and iOS.
void syncBusPulse(
  AnimationController controller, {
  required bool isOnBus,
}) {
  final lifecycle = WidgetsBinding.instance.lifecycleState;
  final backgrounded = lifecycle == AppLifecycleState.paused ||
      lifecycle == AppLifecycleState.inactive;
  final reduceMotion = WidgetsBinding.instance.platformDispatcher
      .accessibilityFeatures.reduceMotion;
  final shouldRun = isOnBus && !backgrounded && !reduceMotion;
  if (shouldRun) {
    if (!controller.isAnimating) controller.repeat();
  } else if (controller.isAnimating) {
    controller.stop();
  }
}
