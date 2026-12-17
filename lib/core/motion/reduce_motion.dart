import 'package:flutter/widgets.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// True when the system asks for reduced motion (Android "Remove
/// animations", iOS "Reduce Motion"). Screens then show a static orb and a
/// plain countdown instead of pulsing or easing.
bool reduceMotionOf(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// [normal] with full motion, [Duration.zero] under reduced motion, for
/// implicit animations (AnimatedSwitcher, AnimatedContainer).
Duration motionDuration(BuildContext context, Duration normal) =>
    reduceMotionOf(context) ? Duration.zero : normal;

extension MotionEntrance on Widget {
  Widget enter(bool reduceMotion, int delayMs,
      {bool slide = true, int durationMs = 400}) {
    if (reduceMotion) return this;
    final fade = animate().fadeIn(delay: delayMs.ms, duration: durationMs.ms);
    return slide ? fade.slideY(begin: 0.04, end: 0) : fade;
  }
}
