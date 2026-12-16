import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/color_tokens.dart';
import '../../../core/widgets/breathing_orb.dart';

// ── Warm palette ───────────────────────────────────────────────────────────────
// Labour breathing intentionally departs from the cool teal of the ADHD
// tools: warmer, softer colours for a different context and user.

class _WarmColors {
  final Color primary;
  final Color subtle;
  final Color accent;

  const _WarmColors({
    required this.primary,
    required this.subtle,
    required this.accent,
  });

  static const dark = _WarmColors(
    primary: Color(0xFFD4A8CF),
    subtle: Color(0xFF261B2E),
    accent: Color(0xFFE8B4C8),
  );

  static const light = _WarmColors(
    primary: Color(0xFFA678A0),
    subtle: Color(0xFFF6EDF5),
    accent: Color(0xFFC98BA8),
  );

  static _WarmColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

// ── Technique definitions ─────────────────────────────────────────────────────

class _Technique {
  final String name;
  final String tag;
  final String when;
  final int inhale;
  final int hold;
  final int exhale;

  /// Where to breathe from — shown under the phase label mid-exercise.
  final String inhaleVia;
  final String exhaleVia;

  /// Single-cycle techniques (cleansing breath) run once and stop.
  final bool singleCycle;

  /// Hide per-second counts (cleansing breath is guided by feel, not counting).
  final bool showCounts;

  const _Technique({
    required this.name,
    required this.tag,
    required this.when,
    required this.inhale,
    this.hold = 0,
    required this.exhale,
    required this.inhaleVia,
    required this.exhaleVia,
    this.singleCycle = false,
    this.showCounts = true,
  });

  String get rhythmLabel {
    if (!showCounts) return 'One deep breath in · one long breath out';
    final parts = ['In $inhale'];
    if (hold > 0) parts.add('hold $hold');
    parts.add('out $exhale');
    return parts.join(' · ');
  }
}

const _techniques = [
  _Technique(
    name: 'Slow Breathing',
    tag: 'EARLY LABOUR',
    when: 'Early labour — stay relaxed while contractions are mild.',
    inhale: 4,
    exhale: 6,
    inhaleVia: 'through your nose',
    exhaleVia: 'through your mouth',
  ),
  _Technique(
    name: 'Cleansing Breath',
    tag: 'START & END',
    when: 'One deep breath at the start and end of every contraction.',
    inhale: 4,
    exhale: 6,
    inhaleVia: 'deep, through your nose',
    exhaleVia: 'long and slow, like blowing out a candle',
    singleCycle: true,
    showCounts: false,
  ),
  _Technique(
    name: 'Surge Breathing',
    tag: 'ACTIVE',
    when: 'Active contractions — ride the surge through its peak.',
    inhale: 4,
    exhale: 8,
    inhaleVia: 'through your nose',
    exhaleVia: 'through your mouth, jaw relaxed',
  ),
  _Technique(
    name: 'Butterfly Breathing',
    tag: 'INTENSE',
    when: 'Intense contractions — light, shallow, quick rhythm.',
    inhale: 2,
    exhale: 2,
    inhaleVia: 'light, through your mouth',
    exhaleVia: 'light, through your mouth',
  ),
  _Technique(
    name: 'J-Breath',
    tag: 'PUSHING',
    when: 'Pushing stage — deep breath, brief hold, slow exhale with effort.',
    inhale: 4,
    hold: 2,
    exhale: 6,
    inhaleVia: 'deep, through your nose',
    exhaleVia: 'through your mouth, directed down like a J',
  ),
];

// ── Screen ─────────────────────────────────────────────────────────────────────

enum _Phase { ready, inhale, hold, exhale }

class LabourBreathingScreen extends StatefulWidget {
  const LabourBreathingScreen({super.key});

  @override
  State<LabourBreathingScreen> createState() => _LabourBreathingScreenState();
}

class _LabourBreathingScreenState extends State<LabourBreathingScreen>
    with SingleTickerProviderStateMixin {
  int _selected = 0;
  _Phase _phase = _Phase.ready;
  int _secondsLeft = 0;
  Timer? _timer;
  late final AnimationController _orb;

  _Technique get _tech => _techniques[_selected];

  @override
  void initState() {
    super.initState();
    _orb = AnimationController(vsync: this);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _orb.dispose();
    super.dispose();
  }

  void _selectTechnique(int i) {
    if (i == _selected) return;
    _stopBreathing();
    setState(() => _selected = i);
  }

  void _startBreathing() => _runPhase(_Phase.inhale);

  void _runPhase(_Phase phase) {
    final duration = switch (phase) {
      _Phase.inhale => _tech.inhale,
      _Phase.hold => _tech.hold,
      _Phase.exhale => _tech.exhale,
      _Phase.ready => 0,
    };
    setState(() {
      _phase = phase;
      _secondsLeft = duration;
    });
    HapticFeedback.lightImpact();

    switch (phase) {
      case _Phase.inhale:
        _orb.animateTo(1.0,
            duration: Duration(seconds: duration), curve: Curves.easeInOut);
      case _Phase.exhale:
        _orb.animateTo(0.0,
            duration: Duration(seconds: duration), curve: Curves.easeInOut);
      default:
        break;
    }

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsLeft > 1) {
        setState(() => _secondsLeft--);
      } else {
        t.cancel();
        _advancePhase();
      }
    });
  }

  void _advancePhase() {
    switch (_phase) {
      case _Phase.inhale:
        _runPhase(_tech.hold > 0 ? _Phase.hold : _Phase.exhale);
      case _Phase.hold:
        _runPhase(_Phase.exhale);
      case _Phase.exhale:
        if (_tech.singleCycle) {
          _stopBreathing();
        } else {
          _runPhase(_Phase.inhale);
        }
      case _Phase.ready:
        break;
    }
  }

  void _stopBreathing() {
    _timer?.cancel();
    _orb.animateTo(0.0,
        duration: const Duration(milliseconds: 500), curve: Curves.easeOut);
    setState(() => _phase = _Phase.ready);
  }

  String get _phaseLabel => switch (_phase) {
        _Phase.ready => _tech.singleCycle ? 'Tap for one breath' : 'Tap to begin',
        _Phase.inhale => 'Inhale',
        _Phase.hold => 'Hold',
        _Phase.exhale => 'Exhale',
      };

  /// Nose/mouth guidance for the current phase.
  String? get _phaseCue => switch (_phase) {
        _Phase.inhale => _tech.inhaleVia,
        _Phase.exhale => _tech.exhaleVia,
        _Phase.hold => 'gently, don\'t strain',
        _Phase.ready => null,
      };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final w = _WarmColors.of(context);

    return Scaffold(
      backgroundColor: c.background,
      body: Stack(
        children: [
          // Warm ambient glow — distinct from the teal regulate glow.
          Positioned(
            top: -80,
            right: -80,
            child: IgnorePointer(
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    w.primary.withValues(alpha: 0.10),
                    Colors.transparent,
                  ]),
                ),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                        if (_phase != _Phase.ready)
                          TextButton(
                            onPressed: _stopBreathing,
                            child: Text('Stop',
                                style: TextStyle(
                                    color: c.textMuted, fontSize: 13)),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Labour Breathing',
                            style:
                                Theme.of(context).textTheme.headlineMedium),
                        const SizedBox(height: 4),
                        Text('Breathe with the wave, not against it.',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: c.textMuted)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Technique chips: the row sizes to its content (so large
                  // text never clips) and fades at an edge with more chips.
                  _ChipScroller(
                    children: [
                      for (int i = 0; i < _techniques.length; i++)
                        _TechniqueChip(
                          label: _techniques[i].name,
                          selected: i == _selected,
                          primary: w.primary,
                          subtle: w.subtle,
                          onTap: () => _selectTechnique(i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // When-to-use line + rhythm
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: w.primary.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color: w.primary.withValues(alpha: 0.25),
                                    width: 0.5),
                              ),
                              child: Text(_tech.tag,
                                  style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                      color: w.primary)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(_tech.rhythmLabel,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: w.accent,
                                      fontWeight: FontWeight.w500)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(_tech.when,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: c.textSecondary)),
                      ],
                    ),
                  ),

                  // Breathing orb guide
                  const SizedBox(height: 8),
                  Center(
                    child: GestureDetector(
                      onTap: _phase == _Phase.ready ? _startBreathing : null,
                      child: BreathingOrb(
                        controller: _orb,
                        color: w.primary,
                        minSize: 110,
                        maxSize: 210,
                        centerChild: _phase == _Phase.ready
                            ? Text('TAP',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 2,
                                    color: c.orbLabel))
                            : null,
                      ),
                    ),
                  ),

                  // Phase label + count
                  Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 400),
                      transitionBuilder: (child, animation) =>
                          FadeTransition(opacity: animation, child: child),
                      child: Column(
                        key: ValueKey('$_phase-${_tech.name}'),
                        children: [
                          Text(_phaseLabel,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w300)),
                          if (_phaseCue != null) ...[
                            const SizedBox(height: 4),
                            Text(_phaseCue!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontStyle: FontStyle.italic,
                                    color: w.accent)),
                          ],
                          if (_phase != _Phase.ready && _tech.showCounts) ...[
                            const SizedBox(height: 6),
                            Text('$_secondsLeft',
                                style: TextStyle(
                                    fontSize: 40,
                                    fontWeight: FontWeight.w100,
                                    color: w.primary,
                                    letterSpacing: 2)),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Contraction timer — runs alongside whichever technique is active
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 40),
                    child: _ContractionTimer(warm: w),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Contraction timer ─────────────────────────────────────────────────────────

class _Contraction {
  final DateTime start;
  final Duration duration;
  const _Contraction({required this.start, required this.duration});
}

class _ContractionTimer extends StatefulWidget {
  final _WarmColors warm;
  const _ContractionTimer({required this.warm});

  @override
  State<_ContractionTimer> createState() => _ContractionTimerState();
}

class _ContractionTimerState extends State<_ContractionTimer> {
  final List<_Contraction> _history = [];
  DateTime? _activeStart;
  Timer? _ticker;

  bool get _running => _activeStart != null;

  Duration get _elapsed =>
      _running ? DateTime.now().difference(_activeStart!) : Duration.zero;

  /// Time from the previous contraction's start to the most recent start.
  Duration? get _frequency {
    final starts = [
      ..._history.map((c) => c.start),
      if (_activeStart != null) _activeStart!,
    ]..sort();
    if (starts.length < 2) return null;
    return starts.last.difference(starts[starts.length - 2]);
  }

  Duration? get _averageDuration {
    if (_history.isEmpty) return null;
    final totalMs = _history.fold<int>(
        0, (sum, c) => sum + c.duration.inMilliseconds);
    return Duration(milliseconds: totalMs ~/ _history.length);
  }

  void _toggle() {
    HapticFeedback.mediumImpact();
    if (_running) {
      final contraction = _Contraction(
        start: _activeStart!,
        duration: DateTime.now().difference(_activeStart!),
      );
      _ticker?.cancel();
      setState(() {
        _history.insert(0, contraction);
        _activeStart = null;
      });
    } else {
      setState(() => _activeStart = DateTime.now());
      _ticker = Timer.periodic(
          const Duration(seconds: 1), (_) => setState(() {}));
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  static String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  static String _fmtClock(DateTime t) {
    final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h12:${t.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final w = widget.warm;
    final last3 = _history.take(3).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surface,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [w.primary.withValues(alpha: 0.06), c.surface],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: _running
                ? w.primary.withValues(alpha: 0.4)
                : c.border.withValues(alpha: 0.6),
            width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('CONTRACTION TIMER',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                      color: w.primary)),
              const Spacer(),
              if (_averageDuration != null)
                Text('avg ${_fmt(_averageDuration!)}',
                    style: TextStyle(fontSize: 12, color: c.textMuted)),
            ],
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              // Start/stop button
              GestureDetector(
                onTap: _toggle,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _running
                        ? w.accent.withValues(alpha: 0.18)
                        : w.subtle,
                    border: Border.all(
                        color: _running ? w.accent : w.primary, width: 1.4),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _running
                            ? Icons.stop_rounded
                            : Icons.play_arrow_rounded,
                        color: _running ? w.accent : w.primary,
                        size: 26,
                      ),
                      Text(_running ? 'STOP' : 'START',
                          style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                              color: _running ? w.accent : w.primary)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 20),

              // Live stats
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _running ? _fmt(_elapsed) : '—',
                      style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w200,
                          letterSpacing: 1,
                          color: _running ? w.accent : c.textMuted),
                    ),
                    Text(
                      _running ? 'contraction in progress' : 'duration',
                      style: TextStyle(fontSize: 11, color: c.textMuted),
                    ),
                    if (_frequency != null) ...[
                      const SizedBox(height: 6),
                      Text('${_fmt(_frequency!)} apart',
                          style: TextStyle(
                              fontSize: 13,
                              color: c.textSecondary,
                              fontWeight: FontWeight.w500)),
                    ],
                  ],
                ),
              ),
            ],
          ),

          // Last 3 contractions
          if (last3.isNotEmpty) ...[
            const SizedBox(height: 16),
            Divider(color: c.border.withValues(alpha: 0.5), height: 1),
            const SizedBox(height: 10),
            ...last3.asMap().entries.map((entry) {
              final i = entry.key;
              final con = entry.value;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: w.primary.withValues(alpha: 1 - i * 0.3),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(_fmtClock(con.start),
                        style: TextStyle(
                            fontSize: 13, color: c.textSecondary)),
                    const Spacer(),
                    Text('lasted ${_fmt(con.duration)}',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary)),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

// ── Technique chip row ────────────────────────────────────────────────────────

/// Horizontal scroller that sizes to its tallest chip and fades whichever edge
/// still has chips hidden behind it, as a "scroll for more" cue.
class _ChipScroller extends StatefulWidget {
  final List<Widget> children;
  const _ChipScroller({required this.children});

  @override
  State<_ChipScroller> createState() => _ChipScrollerState();
}

class _ChipScrollerState extends State<_ChipScroller> {
  final _ctrl = ScrollController();
  bool _moreLeft = false;
  bool _moreRight = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_update);
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  void _update() {
    if (!mounted || !_ctrl.hasClients) return;
    final p = _ctrl.position;
    final left = p.pixels > p.minScrollExtent + 1;
    final right = p.pixels < p.maxScrollExtent - 1;
    if (left != _moreLeft || right != _moreRight) {
      setState(() {
        _moreLeft = left;
        _moreRight = right;
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final row = SingleChildScrollView(
      controller: _ctrl,
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < widget.children.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            widget.children[i],
          ],
        ],
      ),
    );

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _update());
        return false;
      },
      child: IntrinsicHeight(
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => LinearGradient(
            colors: [
              _moreLeft ? Colors.transparent : Colors.black,
              Colors.black,
              Colors.black,
              _moreRight ? Colors.transparent : Colors.black,
            ],
            stops: const [0.0, 0.08, 0.92, 1.0],
          ).createShader(rect),
          child: row,
        ),
      ),
    );
  }
}

class _TechniqueChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color primary;
  final Color subtle;
  final VoidCallback onTap;

  const _TechniqueChip({
    required this.label,
    required this.selected,
    required this.primary,
    required this.subtle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? subtle : c.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: selected ? primary : c.border,
                width: selected ? 1.2 : 0.8,
              ),
            ),
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                color: selected ? primary : c.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
