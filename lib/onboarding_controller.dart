import 'dart:async';

import 'package:flutter/widgets.dart';

import 'tutorial_sheet.dart';

/// Runs first-launch onboarding — Quick Tips, then the Explore walkthrough —
/// with at most ONE run on screen at a time.
///
/// * A repeat call from the screen that already owns the run is ignored.
/// * A call from another screen waits until the current run ends or its
///   screen is thrown away, then re-checks the "seen" flags. So a replacement
///   home screen takes over cleanly and the overlays never stack.
class OnboardingController {
  OnboardingController._();

  static BuildContext? _owner;
  static Completer<void>? _done;

  /// True while a run owned by a still-mounted screen is in progress.
  static bool get isRunning {
    final owner = _owner;
    return owner != null && isScreenAlive(owner);
  }

  /// [walkthrough] shows the spotlight tour; it receives `force`.
  /// With [force] (Account → replay tour) Quick Tips is skipped and the
  /// walkthrough is shown even if it was seen before.
  static Future<void> run(
    BuildContext context, {
    required Future<void> Function(bool force) walkthrough,
    bool force = false,
  }) async {
    if (identical(_owner, context) && isRunning) return;
    while (isRunning) {
      // The outgoing screen's sheet may never complete when its route is
      // removed, so also re-check every 200 ms whether it is still mounted.
      await Future.any<void>([
        _done!.future,
        Future<void>.delayed(const Duration(milliseconds: 200)),
      ]);
      if (!context.mounted) return;
    }
    if (!context.mounted || !isScreenAlive(context)) return;

    _owner = context;
    final done = _done = Completer<void>();
    try {
      if (!force) {
        await showTutorialIfNeeded(context);
        if (!context.mounted || !isScreenAlive(context)) return;
      }
      await walkthrough(force);
    } finally {
      if (identical(_done, done)) {
        _owner = null;
        _done = null;
      }
      done.complete();
    }
  }

  @visibleForTesting
  static void reset() {
    _owner = null;
    _done = null;
  }
}
