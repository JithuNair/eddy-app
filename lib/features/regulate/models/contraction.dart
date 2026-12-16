import 'package:flutter/foundation.dart';

/// One timed contraction: when it started and how long it lasted.
/// Nothing else is stored (no notes, no intensity).
@immutable
class Contraction {
  final DateTime start;
  final Duration duration;

  const Contraction({required this.start, required this.duration});

  Map<String, int> toMap() => {
        'start': start.toUtc().millisecondsSinceEpoch,
        'durationMs': duration.inMilliseconds,
      };

  /// Returns null for malformed entries so one bad row never breaks loading.
  static Contraction? tryFromMap(Object? raw) {
    if (raw is! Map) return null;
    final start = raw['start'];
    final durationMs = raw['durationMs'];
    if (start is! int || durationMs is! int || durationMs < 0) return null;
    return Contraction(
      start: DateTime.fromMillisecondsSinceEpoch(start, isUtc: true),
      duration: Duration(milliseconds: durationMs),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Contraction &&
      other.start.isAtSameMomentAs(start) &&
      other.duration == duration;

  @override
  int get hashCode =>
      Object.hash(start.millisecondsSinceEpoch, duration.inMilliseconds);
}

/// The saved contraction session: history (newest first) and the timing
/// currently in progress, if any.
@immutable
class ContractionLog {
  final List<Contraction> items;
  final DateTime? activeStart;

  const ContractionLog({this.items = const [], this.activeStart});

  static const empty = ContractionLog();

  bool get isEmpty => items.isEmpty && activeStart == null;
}

/// Outcome of applying the load rules to a saved log.
@immutable
class ContractionLoadResult {
  final ContractionLog log;

  /// The whole session was older than [ContractionRules.staleAfter] and was
  /// cleared silently ("a new session").
  final bool staleCleared;

  /// An unfinished timing older than [ContractionRules.forgottenAfter] was
  /// dropped (not saved as a contraction). The UI shows a SnackBar.
  final bool droppedActive;

  /// Items were dropped to respect [ContractionRules.maxItems].
  final bool capped;

  const ContractionLoadResult({
    required this.log,
    this.staleCleared = false,
    this.droppedActive = false,
    this.capped = false,
  });

  bool get changed => staleCleared || droppedActive || capped;
}

/// Owner-approved rules for the Labour contraction timer (P0-7).
class ContractionRules {
  ContractionRules._();

  /// Saved data older than this is treated as a finished session.
  static const staleAfter = Duration(hours: 48);

  /// An active timing older than this is assumed forgotten.
  static const forgottenAfter = Duration(minutes: 20);

  /// Maximum saved contractions; oldest are dropped first.
  static const maxItems = 500;

  /// Applies the load rules in order: stale session → forgotten timing → cap.
  static ContractionLoadResult normalize(ContractionLog raw, DateTime now) {
    // 1. Stale session: newest activity (latest contraction start or the
    //    active start) more than 48h ago → start fresh, no message.
    DateTime? newest = raw.activeStart;
    for (final c in raw.items) {
      if (newest == null || c.start.isAfter(newest)) newest = c.start;
    }
    if (newest != null && now.difference(newest) > staleAfter) {
      return const ContractionLoadResult(
          log: ContractionLog.empty, staleCleared: true);
    }

    // 2. Forgotten timing: drop an active start older than 20 min.
    var active = raw.activeStart;
    var dropped = false;
    if (active != null && now.difference(active) > forgottenAfter) {
      active = null;
      dropped = true;
    }

    // 3. Newest first, capped at 500.
    final sorted = [...raw.items]..sort((a, b) => b.start.compareTo(a.start));
    final capped = sorted.length > maxItems;
    final items = capped ? sorted.sublist(0, maxItems) : sorted;

    return ContractionLoadResult(
      log: ContractionLog(items: List.unmodifiable(items), activeStart: active),
      droppedActive: dropped,
      capped: capped,
    );
  }

  /// Prepends a finished contraction and applies the cap.
  static List<Contraction> prepend(
      List<Contraction> items, Contraction contraction) {
    final next = [contraction, ...items];
    return List.unmodifiable(
        next.length > maxItems ? next.sublist(0, maxItems) : next);
  }

  /// Mean duration of all saved contractions, or null when there are none.
  static Duration? averageDuration(List<Contraction> items) {
    if (items.isEmpty) return null;
    final totalMs =
        items.fold<int>(0, (sum, c) => sum + c.duration.inMilliseconds);
    return Duration(milliseconds: totalMs ~/ items.length);
  }

  /// Start-to-start gap between the two most recent starts, including the
  /// active one. Null when there are fewer than two starts.
  static Duration? interval(List<Contraction> items, DateTime? activeStart) {
    final starts = [
      ...items.map((c) => c.start),
      if (activeStart != null) activeStart,
    ]..sort();
    if (starts.length < 2) return null;
    return starts.last.difference(starts[starts.length - 2]);
  }
}
