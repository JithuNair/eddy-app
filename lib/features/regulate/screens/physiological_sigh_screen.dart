import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/color_tokens.dart';
import '../../../core/theme/eddy_theme.dart';
import '../../../core/widgets/eddy_scaffold.dart';
import '../../../core/widgets/eddy_buttons.dart';
import '../../../core/widgets/breathing_orb.dart';
import '../../../core/motion/reduce_motion.dart';

enum _SighPhase { ready, inhale1, inhale2, exhale, rest, done }

/// The solid pill behind the orb "TAP" label and wind icon (dark mode only).
const sighTapPillKey = ValueKey('sighTapPill');

/// The 3-step cue bar ("1. Inhale" / "2. Top-up" / "3. Exhale").
const sighStepBarKey = ValueKey('sighStepBar');

/// The remaining-time countdown under the phase label.
const sighCountdownKey = ValueKey('sighCountdown');

/// Where a session is at a given elapsed time.
class _SighCue {
  final _SighPhase phase;
  final int round;
  final Duration phaseElapsed;
  final Duration phaseLength;

  const _SighCue(this.phase, this.round, this.phaseElapsed, this.phaseLength);

  Duration get remaining => phaseLength - phaseElapsed;
}

class PhysiologicalSighScreen extends StatefulWidget {
  const PhysiologicalSighScreen({super.key});

  @override
  State<PhysiologicalSighScreen> createState() =>
      _PhysiologicalSighScreenState();
}

class _PhysiologicalSighScreenState extends State<PhysiologicalSighScreen>
    with TickerProviderStateMixin {
  _SighPhase _phase = _SighPhase.ready;
  int _round = 0;
  static const int _totalRounds = 3;

  late AnimationController _orbController;
  late AnimationController _pulseController;

  /// Drives the session. Phases are derived from the ticker's elapsed time,
  /// so the countdown never drifts against the phase changes.
  late final Ticker _ticker;

  /// The countdown text currently shown; setState only when it changes.
  String _countdown = '';
  bool _reduceMotion = false;

  static const _inhale1Duration = Duration(milliseconds: 1800);
  static const _inhale2Duration = Duration(milliseconds: 800);
  static const _exhaleDuration = Duration(milliseconds: 4000);
  static const _betweenDuration = Duration(milliseconds: 1200);

  /// Orb value held through every phase under reduced motion (150dp).
  static const double _staticOrb = 0.5;

  @override
  void initState() {
    super.initState();
    _orbController = AnimationController(vsync: this);
    _pulseController = AnimationController(vsync: this, duration: 3.seconds);
    _ticker = createTicker(_onTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = reduceMotionOf(context);
    if (_reduceMotion) {
      // Static orb: no idle pulse, no grow/shrink.
      _pulseController
        ..stop()
        ..value = _staticOrb;
      if (_phase != _SighPhase.ready) _orbController.value = _staticOrb;
    } else if (!_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _orbController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  /// The session timeline: 3 rounds of inhale 1 (1.8s), inhale 2 (0.8s),
  /// exhale (4.0s), with a 1.2s pause between rounds; done right after the
  /// last exhale.
  static _SighCue _cueAt(Duration elapsed) {
    var t = elapsed;
    for (var round = 1; round <= _totalRounds; round++) {
      for (final (phase, length) in [
        (_SighPhase.inhale1, _inhale1Duration),
        (_SighPhase.inhale2, _inhale2Duration),
        (_SighPhase.exhale, _exhaleDuration),
        if (round < _totalRounds) (_SighPhase.rest, _betweenDuration),
      ]) {
        if (t < length) return _SighCue(phase, round, t, length);
        t -= length;
      }
    }
    return const _SighCue(
        _SighPhase.done, _totalRounds, Duration.zero, Duration.zero);
  }

  /// Orb size (0..1) for a cue, with full motion. Both inhales run as ONE
  /// continuous curve so there is no velocity jump at the 1.8s boundary.
  static double _orbValueFor(_SighCue cue) {
    const totalInhale = 2600; // 1800 + 800
    switch (cue.phase) {
      case _SighPhase.inhale1:
      case _SighPhase.inhale2:
        final ms = cue.phaseElapsed.inMilliseconds +
            (cue.phase == _SighPhase.inhale2 ? 1800 : 0);
        return const _InhaleDoubleCurve().transform(ms / totalInhale);
      case _SighPhase.exhale:
        final p =
            cue.phaseElapsed.inMilliseconds / cue.phaseLength.inMilliseconds;
        return 1.0 - Curves.easeInOut.transform(p);
      default:
        return 0.0;
    }
  }

  /// Tenths ("1.8s" .. "0.1s") with full motion; whole seconds rounded up
  /// ("2s", "1s") under reduced motion, so the text changes once a second.
  static String _formatRemaining(_SighCue cue, bool reduceMotion) {
    switch (cue.phase) {
      case _SighPhase.inhale1:
      case _SighPhase.inhale2:
      case _SighPhase.exhale:
        final ms = cue.remaining.inMilliseconds;
        if (reduceMotion) return '${(ms / 1000).ceil()}s';
        final tenths = (ms / 100).ceil().clamp(1, 1 << 30);
        return '${(tenths / 10).toStringAsFixed(1)}s';
      case _SighPhase.rest:
        return '1s';
      default:
        return '';
    }
  }

  void _onTick(Duration elapsed) {
    final cue = _cueAt(elapsed);
    if (cue.phase == _SighPhase.done) {
      _ticker.stop();
      _orbController.value = 0.0;
      setState(() {
        _phase = _SighPhase.done;
        _countdown = '';
      });
      return;
    }
    if (!_reduceMotion) _orbController.value = _orbValueFor(cue);
    final text = _formatRemaining(cue, _reduceMotion);
    if (cue.phase != _phase || cue.round != _round || text != _countdown) {
      setState(() {
        _phase = cue.phase;
        _round = cue.round;
        _countdown = text;
      });
    }
  }

  void _start() {
    _ticker.stop();
    _orbController.value = _reduceMotion ? _staticOrb : 0.0;
    setState(() {
      _round = 1;
      _phase = _SighPhase.inhale1;
      _countdown = _formatRemaining(_cueAt(Duration.zero), _reduceMotion);
    });
    _ticker.start();
  }

  void _reset() {
    _ticker.stop();
    _orbController.value = 0.0;
    setState(() {
      _phase = _SighPhase.ready;
      _round = 0;
      _countdown = '';
    });
  }

  String get _phaseLabel => switch (_phase) {
        _SighPhase.ready => 'Ready when you are',
        _SighPhase.inhale1 => 'Inhale · 1 of 2',
        _SighPhase.inhale2 => 'Inhale · 2 of 2',
        _SighPhase.exhale => 'Exhale',
        _SighPhase.rest => 'Pause',
        _SighPhase.done => 'Well done',
      };

  // The done line stays as on main pending clinician copy review.
  String get _phaseSub => switch (_phase) {
        _SighPhase.ready => 'Tap the orb to begin',
        _SighPhase.inhale1 => 'Deep breath in through your nose',
        _SighPhase.inhale2 => 'Short top-up sip through your nose',
        _SighPhase.exhale => 'Long, slow breath out through your mouth',
        _SighPhase.rest => 'Next breath starting',
        _SighPhase.done => 'Your nervous system has been reset',
      };

  static const _allLabels = [
    'Ready when you are',
    'Inhale · 1 of 2',
    'Inhale · 2 of 2',
    'Exhale',
    'Pause',
    'Well done',
  ];

  static const _allSubs = [
    'Tap the orb to begin',
    'Deep breath in through your nose',
    'Short top-up sip through your nose',
    'Long, slow breath out through your mouth',
    'Next breath starting',
    'Your nervous system has been reset',
  ];

  /// Active step in the cue bar: 0, 1, 2, or -1 (none).
  int get _activeStep => switch (_phase) {
        _SighPhase.inhale1 => 0,
        _SighPhase.inhale2 => 1,
        _SighPhase.exhale => 2,
        _ => -1,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final labelStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w400,
        );
    final subStyle = Theme.of(context)
        .textTheme
        .bodyMedium
        ?.copyWith(color: c.textSecondary);
    final doneButtons = Column(
      children: [
        EddyPillButton(
          label: 'Do it again',
          color: c.regulate,
          onPressed: _start,
        ),
        const SizedBox(height: 12),
        EddyGhostButton(
          label: 'Back to tools',
          color: c.textSecondary,
          onPressed: () => context.go('/regulate'),
        ),
      ],
    );
    return EddyScaffold(
      accentColor: c.regulate,
      body: SafeArea(
        // Scrolls only when 2x text makes the content taller than the screen.
        child: _FitOrScroll(
            child: Column(
          children: [
            // Top bar
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.go('/regulate'),
                    icon: Icon(Icons.arrow_back_ios_new_rounded,
                        size: 18, color: c.textSecondary),
                  ),
                  const Spacer(),
                  if (_round > 0 && _phase != _SighPhase.done)
                    Text('$_round / $_totalRounds',
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(color: c.regulateText)),
                  // Hidden once done: "Do it again" already restarts.
                  if (_phase != _SighPhase.ready &&
                      _phase != _SighPhase.done)
                    TextButton(
                      onPressed: _reset,
                      child: Text('Reset',
                          style: TextStyle(color: c.textMuted, fontSize: 13)),
                    ),
                ],
              ),
            ),

            // Full-width header block so its start-aligned title and
            // subtitle sit under the back chevron (the screen Column centres
            // narrower children, which centred this block — audit item 15).
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Physiological Sigh',
                      style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text('Fastest-acting technique for acute dysregulation',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: c.textSecondary)),
                ],
              ),
            ),

            const Spacer(),

            // Breathing orb. Fixed slot (the larger session orb's box) so the
            // cue bar and labels don't jump when a session starts.
            SizedBox(
              height: 280,
              child: Center(
                child: GestureDetector(
                  onTap: _phase == _SighPhase.ready ? _start : null,
                  child: _phase == _SighPhase.ready
                      ? BreathingOrb(
                          controller: _pulseController,
                          color: c.regulate,
                          minSize: 120,
                          maxSize: 180,
                          // Dark mode: the translucent orb pulses down to
                          // ~2.8:1 behind the wind icon and ~3.9:1 behind the
                          // label, so both sit on one solid regulate pill
                          // (10.5:1 with onRegulate) for the whole pulse. The
                          // pill is painted outside the content box, so layout
                          // is unchanged. Light mode keeps the bare icon and
                          // label: the pale orb reads higher (~10:1) than a
                          // regulate pill would.
                          centerChild: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              if (Theme.of(context).brightness ==
                                  Brightness.dark)
                                Positioned(
                                  left: -10,
                                  right: -10,
                                  top: -6,
                                  bottom: -4,
                                  child: DecoratedBox(
                                    key: sighTapPillKey,
                                    decoration: BoxDecoration(
                                      color: c.regulate,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.air_rounded,
                                      size: 26, color: c.onRegulate),
                                  const SizedBox(height: 4),
                                  Text('TAP',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: c.onRegulate,
                                        letterSpacing: 2,
                                      )),
                                ],
                              ),
                            ],
                          ),
                        )
                      : _phase == _SighPhase.done
                          ? Container(
                              width: 160,
                              height: 160,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: c.regulate.withValues(alpha: 0.15),
                                border: Border.all(
                                    color: c.regulate.withValues(alpha: 0.4)),
                                boxShadow: EddyGlow.accent(c.regulate),
                              ),
                              child: _reduceMotion
                                  ? Icon(Icons.check_rounded,
                                      size: 48, color: c.regulateText)
                                  : Icon(Icons.check_rounded,
                                          size: 48, color: c.regulateText)
                                      .animate()
                                      .scale(begin: const Offset(0.5, 0.5))
                                      .fadeIn(),
                            )
                          : BreathingOrb(
                              controller: _orbController,
                              color: c.regulate,
                              minSize: 100,
                              maxSize: 200,
                            ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            // 3-step cue bar: space kept when idle so nothing jumps.
            Visibility(
              visible: _phase != _SighPhase.ready && _phase != _SighPhase.done,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: _SighStepBar(key: sighStepBarKey, active: _activeStep),
              ),
            ),

            const SizedBox(height: 20),

            // Phase label, countdown and cue. Each row reserves the height
            // of its tallest text so the orb and cue bar never shift.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                children: [
                  _ReservedText(
                    options: _allLabels,
                    style: labelStyle,
                    child: _switcher(
                      Semantics(
                        key: ValueKey(_phaseLabel),
                        liveRegion: true,
                        child: Text(_phaseLabel,
                            textAlign: TextAlign.center, style: labelStyle),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Visibility(
                    visible: _countdown.isNotEmpty,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: Text(
                      _countdown.isEmpty ? '0.0s' : _countdown,
                      key: sighCountdownKey,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w300,
                        color: c.regulateText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _ReservedText(
                    options: _allSubs,
                    style: subStyle,
                    child: _switcher(
                      Text(_phaseSub,
                          key: ValueKey(_phaseSub),
                          textAlign: TextAlign.center,
                          style: subStyle),
                    ),
                  ),
                ],
              ),
            ),

            const Spacer(),

            if (_phase == _SighPhase.done)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
                child: _reduceMotion
                    ? doneButtons
                    : doneButtons
                        .animate()
                        .fadeIn(duration: 400.ms)
                        .slideY(begin: 0.08, end: 0),
              ),

            const SizedBox(height: 32),
          ],
        )),
      ),
    );
  }

  /// Label swap: 150ms fade so the 0.8s second inhale shows promptly;
  /// instant under reduced motion.
  Widget _switcher(Widget child) => AnimatedSwitcher(
        duration:
            _reduceMotion ? Duration.zero : const Duration(milliseconds: 150),
        reverseDuration:
            _reduceMotion ? Duration.zero : const Duration(milliseconds: 80),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          children: [...previous, if (current != null) current],
        ),
        transitionBuilder: (child, animation) =>
            FadeTransition(opacity: animation, child: child),
        child: child,
      );
}

/// Fills the screen (so Spacers share the free height) and scrolls when the
/// content is taller, e.g. at 2x text on a short phone.
class _FitOrScroll extends StatelessWidget {
  final Widget child;

  const _FitOrScroll({required this.child});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: IntrinsicHeight(child: child),
        ),
      ),
    );
  }
}

/// Shows [child] in a box as tall as the tallest of [options] (same style,
/// same width), so the row keeps one height in every phase and follows the
/// system text scale.
class _ReservedText extends StatelessWidget {
  final List<String> options;
  final TextStyle? style;
  final Widget child;

  const _ReservedText({
    required this.options,
    required this.style,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        for (final o in options)
          ExcludeSemantics(
            child: Visibility(
              visible: false,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: Text(o, textAlign: TextAlign.center, style: style),
            ),
          ),
        SizedBox(width: double.infinity, child: child),
      ],
    );
  }
}

/// "1. Inhale" · "2. Top-up" · "3. Exhale". Whole pills wrap to a new line
/// at large text sizes, so words never break. Static styling only.
class _SighStepBar extends StatelessWidget {
  final int active;

  const _SighStepBar({super.key, required this.active});

  static const steps = ['1. Inhale', '2. Top-up', '3. Exhale'];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < steps.length; i++)
          Container(
            key: ValueKey('sighStep$i'),
            // The inactive border is 0.4dp thinner; pad by the difference so
            // every pill is the same size and nothing shifts between phases.
            padding: EdgeInsets.symmetric(
              horizontal: i == active ? 12 : 12.4,
              vertical: i == active ? 6 : 6.4,
            ),
            decoration: BoxDecoration(
              color: i == active ? c.regulateSubtle : c.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: i == active ? c.regulateText : c.border,
                width: i == active ? 1.2 : 0.8,
              ),
            ),
            child: Text(
              steps[i],
              style: TextStyle(
                fontSize: 12,
                color: i == active ? c.regulateText : c.textSecondary,
                fontWeight: i == active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
      ],
    );
  }
}

// ── Smooth double-inhale curve ─────────────────────────────────────────────────
//
// Maps [0,1] progress to orb size [0,1] across both inhale phases in one
// uninterrupted motion, eliminating the velocity discontinuity that caused
// choppiness when two separate animateTo() calls were chained.
//
//  t ∈ [0, split)    → first inhale  (0 → 0.65) with easeIn
//  t ∈ [split, 1]    → second inhale (0.65 → 1.0) with easeOut
//  split = 1800 / 2600 ≈ 0.692
class _InhaleDoubleCurve extends Curve {
  const _InhaleDoubleCurve();

  static const double _split = 1800 / 2600; // fraction of time for phase 1
  static const double _mid = 0.65; // orb value at the boundary

  @override
  double transform(double t) {
    if (t <= _split) {
      final p = t / _split;
      return Curves.easeIn.transform(p) * _mid;
    } else {
      final p = (t - _split) / (1.0 - _split);
      return _mid + Curves.easeOut.transform(p) * (1.0 - _mid);
    }
  }
}
