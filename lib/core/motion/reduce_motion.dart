import 'package:flutter/widgets.dart';

/// True when the system asks for reduced motion (Android "Remove
/// animations", iOS "Reduce Motion"). Screens then show a static orb and a
/// plain countdown instead of pulsing or easing.
bool reduceMotionOf(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// [normal] with full motion, [Duration.zero] under reduced motion, for
/// implicit animations (AnimatedSwitcher, AnimatedContainer).
Duration motionDuration(BuildContext context, Duration normal) =>
    reduceMotionOf(context) ? Duration.zero : normal;
