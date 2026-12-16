// P0-7: Labour contraction timer rules and Hive persistence.
import 'dart:io';

import 'package:eddy/features/regulate/models/contraction.dart';
import 'package:eddy/features/regulate/services/contraction_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

Contraction con(DateTime start, int seconds) =>
    Contraction(start: start, duration: Duration(seconds: seconds));

void main() {
  final now = DateTime.utc(2026, 12, 16, 12);

  group('ContractionRules.normalize', () {
    test('empty log stays empty', () {
      final r = ContractionRules.normalize(ContractionLog.empty, now);
      expect(r.log.isEmpty, isTrue);
      expect(r.changed, isFalse);
    });

    test('keeps a session whose newest contraction is under 48h old', () {
      final log = ContractionLog(items: [
        con(now.subtract(const Duration(hours: 47)), 60),
        con(now.subtract(const Duration(hours: 60)), 50),
      ]);
      final r = ContractionRules.normalize(log, now);
      expect(r.staleCleared, isFalse);
      expect(r.log.items, hasLength(2));
    });

    test('clears the whole session when newest activity is over 48h old', () {
      final log = ContractionLog(items: [
        con(now.subtract(const Duration(hours: 49)), 60),
      ]);
      final r = ContractionRules.normalize(log, now);
      expect(r.staleCleared, isTrue);
      expect(r.droppedActive, isFalse, reason: 'stale reset shows no message');
      expect(r.log.isEmpty, isTrue);
    });

    test('a stale active start is cleared silently with the session', () {
      final log = ContractionLog(
          activeStart: now.subtract(const Duration(hours: 50)));
      final r = ContractionRules.normalize(log, now);
      expect(r.staleCleared, isTrue);
      expect(r.droppedActive, isFalse);
    });

    test('a recent active start keeps old items alive', () {
      final log = ContractionLog(
        items: [con(now.subtract(const Duration(hours: 60)), 40)],
        activeStart: now.subtract(const Duration(minutes: 5)),
      );
      final r = ContractionRules.normalize(log, now);
      expect(r.staleCleared, isFalse);
      expect(r.log.activeStart, log.activeStart);
    });

    test('resumes an active timing under 20 minutes old', () {
      final start = now.subtract(const Duration(seconds: 30));
      final r =
          ContractionRules.normalize(ContractionLog(activeStart: start), now);
      expect(r.log.activeStart, start);
      expect(r.droppedActive, isFalse);
      // Elapsed is computed from the saved start, so it includes the 30s away.
      expect(now.difference(r.log.activeStart!), const Duration(seconds: 30));
    });

    test('drops an active timing over 20 minutes old, not saved as an item', () {
      final log = ContractionLog(
        items: [con(now.subtract(const Duration(hours: 1)), 45)],
        activeStart: now.subtract(const Duration(minutes: 21)),
      );
      final r = ContractionRules.normalize(log, now);
      expect(r.droppedActive, isTrue);
      expect(r.log.activeStart, isNull);
      expect(r.log.items, hasLength(1));
    });

    test('caps at 500 items, dropping the oldest, newest first', () {
      final items = List.generate(
          520, (i) => con(now.subtract(Duration(minutes: i * 3)), 30));
      final r = ContractionRules.normalize(
          ContractionLog(items: items.reversed.toList()), now);
      expect(r.capped, isTrue);
      expect(r.log.items, hasLength(ContractionRules.maxItems));
      expect(r.log.items.first.start, items.first.start);
      expect(r.log.items.last.start, items[499].start);
    });
  });

  group('stats', () {
    test('prepend puts newest first and respects the cap', () {
      final items = List.generate(500, (i) => con(now, i));
      final next = ContractionRules.prepend(items, con(now, 999));
      expect(next, hasLength(500));
      expect(next.first.duration.inSeconds, 999);
    });

    test('average duration and start-to-start interval', () {
      final a = con(now.subtract(const Duration(minutes: 10)), 60);
      final b = con(now.subtract(const Duration(minutes: 4)), 40);
      expect(ContractionRules.averageDuration([b, a]),
          const Duration(seconds: 50));
      expect(ContractionRules.interval([b, a], null),
          const Duration(minutes: 6));
      // Includes the active start.
      expect(ContractionRules.interval([b, a], now),
          const Duration(minutes: 4));
      expect(ContractionRules.interval([a], null), isNull);
      expect(ContractionRules.averageDuration(const []), isNull);
    });
  });

  group('HiveContractionStore', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('eddy_labour_');
      Hive.init(dir.path);
    });

    tearDown(() async {
      await Hive.deleteFromDisk();
      await Hive.close();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('two contractions survive a restart with identical stats', () async {
      final store = HiveContractionStore();
      final t0 = DateTime.fromMillisecondsSinceEpoch(
          DateTime.now().millisecondsSinceEpoch - 10 * 60 * 1000,
          isUtc: true); // stored at ms precision
      await store.saveActive(t0);
      var items = ContractionRules.prepend(const [], con(t0, 55));
      await store.saveStopped(items);
      final t1 = t0.add(const Duration(minutes: 5));
      await store.saveActive(t1);
      items = ContractionRules.prepend(items, con(t1, 65));
      await store.saveStopped(items);
      final avgBefore = ContractionRules.averageDuration(items);
      final apartBefore = ContractionRules.interval(items, null);

      // "Kill" the app: close Hive and reopen with a fresh store.
      await Hive.close();
      Hive.init(dir.path);
      final reopened = HiveContractionStore();
      final r = await reopened.load(DateTime.now());
      expect(r.log.items, items);
      expect(r.log.activeStart, isNull);
      expect(ContractionRules.averageDuration(r.log.items), avgBefore);
      expect(ContractionRules.interval(r.log.items, null), apartBefore);
    });

    test('an active timing is resumed after reopening', () async {
      final start = DateTime.now().toUtc().subtract(const Duration(seconds: 30));
      await HiveContractionStore().saveActive(start);
      await Hive.close();
      Hive.init(dir.path);
      final r = await HiveContractionStore().load(DateTime.now());
      expect(r.log.activeStart!.millisecondsSinceEpoch,
          start.millisecondsSinceEpoch);
    });

    test('stale data is removed from disk; forgotten timing is dropped',
        () async {
      final store = HiveContractionStore();
      await store.saveStopped(
          [con(DateTime.now().subtract(const Duration(hours: 49)), 30)]);
      var r = await store.load(DateTime.now());
      expect(r.staleCleared, isTrue);
      expect(Hive.box(labourContractionsBox).isEmpty, isTrue);

      await store.saveActive(
          DateTime.now().subtract(const Duration(minutes: 25)));
      r = await store.load(DateTime.now());
      expect(r.droppedActive, isTrue);
      expect(Hive.box(labourContractionsBox).get('activeStart'), isNull);
    });

    test('clear empties the box', () async {
      final store = HiveContractionStore();
      await store.saveStopped([con(DateTime.now(), 30)]);
      await store.clear();
      final r = await store.load(DateTime.now());
      expect(r.log.isEmpty, isTrue);
    });

    test('malformed rows are skipped', () {
      final log = HiveContractionStore.decode([
        {'start': 1, 'durationMs': 1000},
        {'start': 'x'},
        42,
      ], 'nope');
      expect(log.items, hasLength(1));
      expect(log.activeStart, isNull);
    });
  });

  test('labour_contractions is not referenced outside the Labour feature', () {
    final hits = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => f.readAsStringSync().contains('labour_contractions'))
        .map((f) => f.path.replaceAll('\\', '/'))
        .toList();
    expect(hits, everyElement(contains('lib/features/regulate/')));
  });
}
