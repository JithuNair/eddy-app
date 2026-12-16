import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/color_tokens.dart';
import '../../../core/widgets/breathing_orb.dart';
import '../../../core/motion/reduce_motion.dart';
import '../models/contraction.dart';
import '../services/contraction_store.dart';

/// Key on the contraction timer's START/STOP button (layout tests).
const labourTimerButtonKey = ValueKey('labour_timer_button');

/// Empty-state copy for the contraction history (P0-7 §2). It deliberately
/// avoids naming the button label and gives no interpretation of timings.
const labourTimerEmptyHint =
    'Tap the button when a contraction starts and again when it ends. '
    'Your three most recent will show here.';

// Labour colours come from ColorTokens (labour, labourSubtle, labourAccent,
// labourText, onLabour): warmer, softer than the teal ADHD tools.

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

    // Reduced motion: a static orb at mid size; label + count carry it.
    if (reduceMotionOf(context)) {
      _orb.value = 0.5;
    } else {
      switch (phase) {
        case _Phase.inhale:
          _orb.animateTo(1.0,
              duration: Duration(seconds: duration),
              curve: Curves.easeInOut);
        case _Phase.exhale:
          _orb.animateTo(0.0,
              duration: Duration(seconds: duration),
              curve: Curves.easeInOut);
        default:
          break;
      }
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
    if (reduceMotionOf(context)) {
      _orb.value = 0.0;
    } else {
      _orb.animateTo(0.0,
          duration: const Duration(milliseconds: 500), curve: Curves.easeOut);
    }
    setState(() => _phase = _Phase.ready);
  }

  String get _phaseLabel => switch (_phase) {
        _Phase.ready =>
          _tech.singleCycle ? 'Tap for one breath' : 'Tap to begin',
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

  /// Every label the phase row can show in any technique; the row
  /// reserves the height of the tallest so it never changes size.
  List<String> get _allPhaseLabels => const [
        'Tap for one breath',
        'Tap to begin',
        'Inhale',
        'Hold',
        'Exhale',
      ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final showCount = _phase != _Phase.ready && _tech.showCounts;
    final labelStyle = Theme.of(context)
        .textTheme
        .titleMedium
        ?.copyWith(fontSize: 20, fontWeight: FontWeight.w300);
    final cueStyle = TextStyle(
        fontSize: 13, fontStyle: FontStyle.italic, color: c.labourText);
    final countStyle = TextStyle(
        fontSize: 40,
        fontWeight: FontWeight.w100,
        color: c.labourText,
        letterSpacing: 2);
    final whenStyle = Theme.of(context)
        .textTheme
        .bodyMedium
        ?.copyWith(color: c.textSecondary);
    final rhythmStyle = TextStyle(
        fontSize: 12, color: c.labourText, fontWeight: FontWeight.w500);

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
                    c.labour.withValues(alpha: 0.10),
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
                        // Space is kept when hidden so the header never
                        // changes height.
                        Visibility(
                          visible: _phase != _Phase.ready,
                          maintainSize: true,
                          maintainAnimation: true,
                          maintainState: true,
                          child: TextButton(
                            onPressed: _stopBreathing,
                            child: Text('Stop',
                                style: TextStyle(
                                    color: c.textMuted, fontSize: 13)),
                          ),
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
                            style: Theme.of(context).textTheme.headlineMedium),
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
                          primary: c.labourText,
                          subtle: c.labourSubtle,
                          onTap: () => _selectTechnique(i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // When-to-use line + rhythm. Both reserve the height of
                  // the tallest technique so switching never moves content.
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
                                color: c.labour.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color: c.labour.withValues(alpha: 0.25),
                                    width: 0.5),
                              ),
                              // Width of the widest tag, so the rhythm text
                              // keeps the same wrap width per technique.
                              child: _TallestOf(
                                  options: [for (final t in _techniques) t.tag],
                                  current: _tech.tag,
                                  style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                      color: c.labourText)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _TallestOf(
                                options: [
                                  for (final t in _techniques) t.rhythmLabel
                                ],
                                current: _tech.rhythmLabel,
                                style: rhythmStyle,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _TallestOf(
                          options: [for (final t in _techniques) t.when],
                          current: _tech.when,
                          style: whenStyle,
                        ),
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
                        color: c.labour,
                        minSize: 110,
                        maxSize: 210,
                        // The orb is a translucent tint, which in dark
                        // mode is too dim for ink (3.2:1). The label sits on
                        // a solid `labour` pill so onLabour gets its 9:1.
                        centerChild: _phase == _Phase.ready
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: c.labour,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text('TAP',
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 2,
                                        color: c.onLabour)),
                              )
                            : null,
                      ),
                    ),
                  ),

                  // Phase label + cue + count. All three rows are always
                  // laid out (invisible when unused) so the block keeps one
                  // height in every phase and technique (P0-7 §1).
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: motionDuration(
                            context, const Duration(milliseconds: 400)),
                        transitionBuilder: (child, animation) =>
                            FadeTransition(opacity: animation, child: child),
                        child: Column(
                          key: ValueKey('$_phase-${_tech.name}'),
                          children: [
                            _TallestOf(
                              options: _allPhaseLabels,
                              current: _phaseLabel,
                              style: labelStyle,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 4),
                            _ReservedLines(
                              text: _phaseCue ?? '',
                              lines: 2,
                              style: cueStyle,
                            ),
                            const SizedBox(height: 6),
                            Visibility(
                              visible: showCount,
                              maintainSize: true,
                              maintainAnimation: true,
                              maintainState: true,
                              child: Text(showCount ? '$_secondsLeft' : '0',
                                  style: countStyle),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Contraction timer — runs alongside whichever technique is active
                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 0, 24, 40),
                    child: _ContractionTimer(),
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

// ── Fixed-height text helpers ─────────────────────────────────────────────────

/// Shows [current] but reserves the size (height and width) of the largest
/// of [options], so the row never grows or shrinks when the text changes. Follows the system
/// text scale because the placeholders use the same style.
class _TallestOf extends StatelessWidget {
  final List<String> options;
  final String current;
  final TextStyle? style;
  final TextAlign textAlign;

  const _TallestOf({
    required this.options,
    required this.current,
    required this.style,
    this.textAlign = TextAlign.start,
  });

  @override
  Widget build(BuildContext context) {
    final align = textAlign == TextAlign.center
        ? Alignment.topCenter
        : AlignmentDirectional.topStart;
    return Stack(
      alignment: align,
      children: [
        for (final o in {...options}.where((o) => o != current))
          ExcludeSemantics(
            child: Opacity(
              opacity: 0,
              child: Text(o, style: style, textAlign: textAlign),
            ),
          ),
        Text(current, style: style, textAlign: textAlign),
      ],
    );
  }
}

/// Shows [text] (up to [lines], ellipsised) inside a box that is always
/// [lines] tall in [style].
class _ReservedLines extends StatelessWidget {
  final String text;
  final int lines;
  final TextStyle style;

  const _ReservedLines(
      {required this.text, required this.lines, required this.style});

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        ExcludeSemantics(
          child: Opacity(
            opacity: 0,
            child: Text(List.filled(lines, 'A').join('\n'),
                style: style, maxLines: lines),
          ),
        ),
        Text(text,
            textAlign: TextAlign.center,
            maxLines: lines,
            overflow: TextOverflow.ellipsis,
            style: style),
      ],
    );
  }
}

// ── Contraction timer ─────────────────────────────────────────────────────────

class _ContractionTimer extends ConsumerStatefulWidget {
  const _ContractionTimer();

  @override
  ConsumerState<_ContractionTimer> createState() => _ContractionTimerState();
}

class _ContractionTimerState extends ConsumerState<_ContractionTimer> {
  late final ContractionStore _store;
  List<Contraction> _history = const [];
  DateTime? _activeStart;
  Timer? _ticker;
  bool _loaded = false;

  bool get _running => _activeStart != null;

  Duration get _elapsed =>
      _running ? DateTime.now().difference(_activeStart!) : Duration.zero;

  Duration? get _frequency => ContractionRules.interval(_history, _activeStart);

  Duration? get _averageDuration => ContractionRules.averageDuration(_history);

  @override
  void initState() {
    super.initState();
    _store = ref.read(contractionStoreProvider);
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await _store.load(DateTime.now());
      if (!mounted) return;
      setState(() {
        _history = result.log.items;
        _activeStart = result.log.activeStart?.toLocal();
        _loaded = true;
      });
      if (_running) _startTicker();
      if (result.droppedActive) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(content: Text('An unfinished timing was cleared.')));
      }
    } catch (e, st) {
      // Storage unavailable: the timer still works in memory for this visit.
      reportContractionStorageError(e, st);
      if (mounted) setState(() => _loaded = true);
    }
  }

  void _persist(Future<void> Function() write) {
    write().catchError(reportContractionStorageError);
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker =
        Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  void _toggle() {
    if (!_loaded) return;
    HapticFeedback.mediumImpact();
    if (_running) {
      final now = DateTime.now();
      final contraction = Contraction(
        start: _activeStart!,
        duration: now.difference(_activeStart!),
      );
      _ticker?.cancel();
      final next = ContractionRules.prepend(_history, contraction);
      setState(() {
        _history = next;
        _activeStart = null;
      });
      _persist(() => _store.saveStopped(next));
    } else {
      final start = DateTime.now();
      setState(() => _activeStart = start);
      _startTicker();
      _persist(() => _store.saveActive(start));
    }
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      // Colours from the dialog's own context: follows a live theme switch.
      builder: (ctx) {
        final c = ctx.colors;
        return AlertDialog(
        backgroundColor: c.surface,
        title: const Text('Clear contraction history?'),
        content:
            const Text('This removes all timed contractions from this phone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: TextStyle(color: c.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Clear', style: TextStyle(color: c.labourText)),
          ),
        ],
      );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() => _history = const []);
    _persist(_store.clear);
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(const SnackBar(content: Text('History cleared')));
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
    final local = t.toLocal();
    final h12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    return '$h12:${local.minute.toString().padLeft(2, '0')}';
  }

  Widget _historyRow(BuildContext context, Contraction? con, int i) {
    final c = context.colors;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.labour.withValues(alpha: 1 - i * 0.3),
            ),
          ),
          const SizedBox(width: 10),
          Text(con == null ? '12:00' : _fmtClock(con.start),
              style: TextStyle(fontSize: 13, color: c.textSecondary)),
          const SizedBox(width: 12),
          Expanded(
            child: Text('lasted ${con == null ? '0:00' : _fmt(con.duration)}',
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary)),
          ),
        ],
      ),
    );
    // Empty rows keep their space so the card never changes height.
    return Visibility(
      visible: con != null,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: row,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final last3 = _history.take(3).toList();
    final avg = _averageDuration;
    final interval = _frequency;
    final showClear = _history.isNotEmpty && !_running;
    final fg = c.labourText;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surface,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.labour.withValues(alpha: 0.06), c.surface],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: _running
                ? c.labour.withValues(alpha: 0.4)
                : c.border.withValues(alpha: 0.6),
            width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Title with "avg" underneath; Clear sits on the right.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CONTRACTION TIMER',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                            color: fg)),
                    Visibility(
                      visible: avg != null,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: Text('avg ${_fmt(avg ?? Duration.zero)}',
                          style: TextStyle(fontSize: 12, color: c.textMuted)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Visibility(
                visible: showClear,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: TextButton(
                  onPressed: showClear ? _confirmClear : null,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    foregroundColor: c.textSecondary,
                  ),
                  child: Text('Clear',
                      style: TextStyle(fontSize: 13, color: c.textSecondary)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          Row(
            children: [
              // Start/stop button — fixed 76dp circle; only colours change.
              GestureDetector(
                key: labourTimerButtonKey,
                onTap: _toggle,
                child: AnimatedContainer(
                  duration: motionDuration(
                      context, const Duration(milliseconds: 200)),
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _running
                        ? c.labourAccent.withValues(alpha: 0.18)
                        : c.labourSubtle,
                    border: Border.all(
                        color: _running ? c.labourAccent : c.labour,
                        width: 1.4),
                  ),
                  // Fixed circle: cap text growth inside it so the label
                  // never overflows at large font scales.
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _running
                              ? Icons.stop_rounded
                              : Icons.play_arrow_rounded,
                          color: fg,
                          size: 26,
                        ),
                        Text(_running ? 'STOP' : 'START',
                            style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1,
                                color: fg)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 20),

              // Live stats — always three rows.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _running ? _fmt(_elapsed) : '—',
                      maxLines: 1,
                      style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w200,
                          letterSpacing: 1,
                          color: _running ? fg : c.textMuted),
                    ),
                    _TallestOf(
                      options: const ['contraction in progress', 'duration'],
                      current:
                          _running ? 'contraction in progress' : 'duration',
                      style: TextStyle(fontSize: 11, color: c.textMuted),
                    ),
                    const SizedBox(height: 6),
                    Visibility(
                      visible: interval != null,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: Text('${_fmt(interval ?? Duration.zero)} apart',
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 13,
                              color: c.textSecondary,
                              fontWeight: FontWeight.w500)),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // History: divider + 3 reserved rows; the empty hint sits inside
          // the same height.
          const SizedBox(height: 16),
          Divider(color: c.border.withValues(alpha: 0.5), height: 1),
          const SizedBox(height: 10),
          Stack(
            children: [
              Column(
                children: [
                  for (var i = 0; i < 3; i++)
                    _historyRow(context, i < last3.length ? last3[i] : null, i),
                ],
              ),
              if (_history.isEmpty)
                Positioned.fill(
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        labourTimerEmptyHint,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: c.textSecondary),
                      ),
                    ),
                  ),
                ),
            ],
          ),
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
            duration: motionDuration(
                context, const Duration(milliseconds: 160)),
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
