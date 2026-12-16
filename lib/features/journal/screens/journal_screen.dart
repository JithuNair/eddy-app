import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/color_tokens.dart';
import '../../../core/providers/theme_provider.dart';
import '../models/journal_entry.dart';
import '../providers/journal_provider.dart';
import '../providers/journal_lock_provider.dart';
import '../providers/drive_backup_provider.dart';

class JournalScreen extends ConsumerWidget {
  const JournalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lockEnabled = ref.watch(journalLockEnabledProvider);
    final unlocked = ref.watch(journalUnlockedProvider);

    if (lockEnabled && !unlocked) {
      return _LockGate(
        onUnlock: () => ref.read(journalUnlockedProvider.notifier).authenticate(),
      );
    }

    return const _JournalContent();
  }
}

// ── Lock gate ──────────────────────────────────────────────────────────────────

class _LockGate extends StatelessWidget {
  final Future<bool> Function() onUnlock;
  const _LockGate({required this.onUnlock});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded, size: 56, color: c.journalText),
              const SizedBox(height: 20),
              Text('Journal is locked',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary)),
              const SizedBox(height: 8),
              Text('Use biometrics or PIN to open',
                  style: TextStyle(fontSize: 14, color: c.textMuted)),
              const SizedBox(height: 32),
              FilledButton.icon(
                onPressed: onUnlock,
                icon: const Icon(Icons.fingerprint_rounded),
                label: const Text('Unlock'),
                style: FilledButton.styleFrom(
                  backgroundColor: c.journal,
                  foregroundColor: c.onJournal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Main journal content ───────────────────────────────────────────────────────

class _JournalContent extends ConsumerStatefulWidget {
  const _JournalContent();

  @override
  ConsumerState<_JournalContent> createState() => _JournalContentState();
}

class _JournalContentState extends ConsumerState<_JournalContent> {
  @override
  void initState() {
    super.initState();
    // Kick off a silent restore check on first open.
    // If the box is non-empty (normal use), this is a no-op.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(restoreProvider.notifier).checkAndRestore();
    });
  }

  Future<void> _pickPastDate(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Choose a date to journal',
      builder: (context, child) {
        final c = context.colors;
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.dark(
              primary: c.journal,
              onPrimary: c.onJournal,
              surface: c.surface,
              onSurface: c.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && context.mounted) {
      context.push('/journal/day/${JournalEntry.dateKey(picked)}');
    }
  }

  /// Signed-out banner tap: sign in, then restore (empty journal) or back up.
  Future<void> _connectDrive() async {
    final ok = await ref.read(driveBackupProvider.notifier).signIn();
    if (!ok || !mounted) return;
    final currentEntries = ref.read(journalProvider);
    if (currentEntries.isEmpty) {
      // Journal is empty — check if there's a backup to restore
      ref.read(restoreProvider.notifier).restoreWithSignIn();
    } else {
      // Journal has data — back it up
      ref.read(driveBackupServiceProvider).backupAll(currentEntries);
      if (mounted) {
        final c = context.colors;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Drive backup active — your journal is safe.',
              style: TextStyle(color: c.textPrimary),
            ),
            backgroundColor: c.surface,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // When restore finishes, reload journalProvider from the newly-populated Hive box
    ref.listen<RestoreStatus>(restoreProvider, (prev, next) {
      if (next == RestoreStatus.done) {
        ref.invalidate(journalProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Journal restored from your Google Drive backup.',
              style: TextStyle(color: context.colors.textPrimary),
            ),
            backgroundColor: context.colors.surface,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    });

    final entries = ref.watch(journalProvider);
    final restoreStatus = ref.watch(restoreProvider);
    final driveStatus = ref.watch(driveBackupProvider);
    final banner = journalDriveBannerFor(
      journalEmpty: entries.isEmpty,
      drive: driveStatus,
      restore: restoreStatus,
    );
    final c = context.colors;
    final today = DateTime.now();
    final todayKey = JournalEntry.dateKey(today);
    final todayCount = entries
        .where((e) => JournalEntry.datePrefix(e.id) == todayKey)
        .length;
    final hasToday = todayCount > 0;

    // Group entries by day (YYYY-MM-DD) — each day is one card in the timeline
    final byDay = <String, List<JournalEntry>>{};
    for (final e in entries) {
      final dk = JournalEntry.datePrefix(e.id);
      byDay.putIfAbsent(dk, () => []).add(e);
    }
    // Sort entries within each day newest-first
    for (final list in byDay.values) {
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    // Sort days newest-first
    final sortedDays = byDay.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    // Group days by "Month YYYY"
    final grouped = <String, List<String>>{};
    for (final dk in sortedDays) {
      final d = DateTime.parse(dk);
      final mk = _monthKey(d);
      grouped.putIfAbsent(mk, () => []).add(dk);
    }
    final groupKeys = grouped.keys.toList();

    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // Header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                child: Row(
                  children: [
                    Image.asset('assets/icons/nav/journal.png',
                        width: 28, height: 28),
                    const SizedBox(width: 10),
                    Text('eddy',
                        style: TextStyle(
                            color: c.journalText,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3)),
                    const Spacer(),
                    _LockToggle(),
                    const SizedBox(width: 8),
                    _JournalThemeToggle(),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Journal',
                        style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                            height: 1.1)),
                    const SizedBox(height: 6),
                    Text('Your private space. No judgement.',
                        style: TextStyle(fontSize: 15, color: c.textSecondary)),
                  ],
                ),
              ),
            ),

            // Drive banner: at most one, chosen from the sign-in and
            // restore state (see journalDriveBannerFor).
            if (banner != JournalDriveBanner.none)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                  child: _DriveBanner(
                    kind: banner,
                    restoreStatus: restoreStatus,
                    journalEmpty: entries.isEmpty,
                    onConnect: _connectDrive,
                    onRestore: () => ref
                        .read(restoreProvider.notifier)
                        .restoreWithSignIn(),
                  ),
                ),
              ),

            // Today + Past date row
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
                child: _TodayAndPastRow(
                  today: _TodayCta(count: todayCount),
                  past: _PastDateButton(onTap: () => _pickPastDate(context)),
                ),
              ),
            ),

            // Empty state
            if (entries.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(40),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_stories_outlined,
                            size: 48, color: c.journal.withValues(alpha: 0.4)),
                        const SizedBox(height: 16),
                        Text(
                          'Your timeline starts here.',
                          style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Write today — or log a memory\nfrom any date in the past.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.textMuted, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              // Timeline grouped by month, one card per day
              for (final monthKey in groupKeys) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                    child: Row(
                      children: [
                        Container(
                          width: 4,
                          height: 16,
                          decoration: BoxDecoration(
                            color: c.journal,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(monthKey,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: c.journalText,
                                letterSpacing: 0.6)),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  sliver: SliverList.separated(
                    itemCount: grouped[monthKey]!.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final dk = grouped[monthKey]![i];
                      return _DayCard(
                        dateKey: dk,
                        entries: byDay[dk]!,
                      );
                    },
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ],
        ),
      ),
    );
  }

  String _monthKey(DateTime d) {
    const months = [
      '', 'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    return '${months[d.month]} ${d.year}';
  }
}

// ── Theme toggle (Journal-hosted) ─────────────────────────────────────────────

class _JournalThemeToggle extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = ref.watch(themeModeProvider.notifier).isDark;
    final asset = isDark
        ? 'assets/icons/theme/dark_mode_owl.png'
        : 'assets/icons/theme/light_mode_eagle.png';
    final c = context.colors;
    return GestureDetector(
      onTap: () => ref.read(themeModeProvider.notifier).toggle(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: c.surface,
          shape: BoxShape.circle,
          border: Border.all(color: c.border),
        ),
        child: ClipOval(
          child: Image.asset(asset, fit: BoxFit.cover),
        ),
      ),
    );
  }
}

// ── Lock toggle chip ───────────────────────────────────────────────────────────

class _LockToggle extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(journalLockEnabledProvider);
    final c = context.colors;
    return GestureDetector(
      onTap: () async {
        if (!enabled) {
          // Verify biometrics before enabling lock
          final ok =
              await ref.read(journalUnlockedProvider.notifier).authenticate();
          if (ok) {
            ref.read(journalLockEnabledProvider.notifier).setEnabled(true);
          }
        } else {
          ref.read(journalLockEnabledProvider.notifier).setEnabled(false);
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: enabled
              ? c.journal.withValues(alpha: 0.15)
              : c.surfaceElevated,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: enabled ? c.journal.withValues(alpha: 0.4) : c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
                enabled
                    ? Icons.lock_rounded
                    : Icons.lock_open_rounded,
                size: 14,
                color: enabled ? c.journal : c.textMuted),
            const SizedBox(width: 5),
            Text(enabled ? 'Locked' : 'Unlocked',
                style: TextStyle(
                    fontSize: 12,
                    color: enabled ? c.journal : c.textMuted,
                    fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}

// ── Drive banner ──────────────────────────────────────────────────────────────

/// Which single Drive banner the Journal list shows.
enum JournalDriveBanner { none, progress, restore, connect }

/// Picks at most one Drive banner for the Journal list (UI audit item 19).
///
/// - A restore check or restore in flight shows progress.
/// - Signed out shows one "connect" banner (sign in, then restore or back up).
/// - Signed in (or a stale token) with an empty journal offers a restore.
@visibleForTesting
JournalDriveBanner journalDriveBannerFor({
  required bool journalEmpty,
  required DriveSignInStatus drive,
  required RestoreStatus restore,
}) {
  if (restore == RestoreStatus.checking ||
      restore == RestoreStatus.restoring) {
    return JournalDriveBanner.progress;
  }
  if (drive == DriveSignInStatus.signedOut) return JournalDriveBanner.connect;
  if (journalEmpty &&
      (restore == RestoreStatus.needsAuth ||
          (drive == DriveSignInStatus.signedIn &&
              restore == RestoreStatus.idle))) {
    return JournalDriveBanner.restore;
  }
  return JournalDriveBanner.none;
}

class _DriveBanner extends StatelessWidget {
  final JournalDriveBanner kind;
  final RestoreStatus restoreStatus;
  final bool journalEmpty;
  final VoidCallback onConnect;
  final VoidCallback onRestore;

  const _DriveBanner({
    required this.kind,
    required this.restoreStatus,
    required this.journalEmpty,
    required this.onConnect,
    required this.onRestore,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final Widget leading;
    final String label;
    final Color fg;
    VoidCallback? onTap;
    switch (kind) {
      case JournalDriveBanner.progress:
        leading = SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: c.journal));
        label = restoreStatus == RestoreStatus.checking
            ? 'Looking for your backup…'
            : 'Restoring your journal…';
        fg = c.journalText;
      case JournalDriveBanner.restore:
        leading =
            Icon(Icons.cloud_download_outlined, size: 16, color: c.journalText);
        label = 'Restore from Drive backup';
        fg = c.journalText;
        onTap = onRestore;
      case JournalDriveBanner.connect:
        leading = Icon(Icons.cloud_off_rounded, size: 16, color: c.textMuted);
        label = journalEmpty
            ? 'Back up or restore with Google Drive'
            : 'Tap to enable Google Drive backup';
        fg = c.textSecondary;
        onTap = onConnect;
      case JournalDriveBanner.none:
        return const SizedBox.shrink();
    }

    final body = Container(
      key: const ValueKey('journal-drive-banner'),
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: kind == JournalDriveBanner.connect
            ? c.surfaceElevated
            : c.journal.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: kind == JournalDriveBanner.connect
                ? c.border
                : c.journal.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                  color: fg,
                  fontSize: 13,
                  fontWeight: kind == JournalDriveBanner.restore
                      ? FontWeight.w500
                      : FontWeight.w400),
            ),
          ),
          if (onTap != null)
            Icon(Icons.chevron_right_rounded, size: 16, color: fg),
        ],
      ),
    );

    if (onTap == null) {
      return Semantics(liveRegion: true, child: body);
    }
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: body,
      ),
    );
  }
}

// ── Today + Past date row ─────────────────────────────────────────────────────

/// Lays out the "today" CTA and the "Past date" tile with equal heights
/// (UI audit item 18). At large text sizes the side-by-side layout leaves the
/// CTA too narrow and words break mid-word, so the tiles stack instead.
class _TodayAndPastRow extends StatelessWidget {
  final Widget today;
  final Widget past;
  const _TodayAndPastRow({required this.today, required this.past});

  /// Text scale above which the two tiles stack vertically.
  static const double stackAboveScale = 1.3;

  @override
  Widget build(BuildContext context) {
    // Measure at the CTA's own body size: Android 14+ scales large text
    // non-linearly, so a big reference size would under-report 2x.
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    if (scale > stackAboveScale) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [today, const SizedBox(height: 10), past],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: today),
          const SizedBox(width: 10),
          past,
        ],
      ),
    );
  }
}

// ── Past date button ──────────────────────────────────────────────────────────

class _PastDateButton extends StatelessWidget {
  final VoidCallback onTap;
  const _PastDateButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      child: GestureDetector(
        key: const ValueKey('journal-past-date-tile'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: c.surfaceElevated,
            borderRadius: BorderRadius.circular(16),
            border: Border.fromBorderSide(c.tileBorderFor(c.journal)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.calendar_month_outlined,
                  color: c.journalText, size: 22),
              const SizedBox(height: 4),
              Text('Past date',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: c.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Today CTA ─────────────────────────────────────────────────────────────────

class _TodayCta extends StatelessWidget {
  final int count;
  const _TodayCta({required this.count});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final today = DateTime.now();
    final hasEntry = count > 0;
    return GestureDetector(
      key: const ValueKey('journal-today-cta'),
      behavior: HitTestBehavior.opaque,
      onTap: () => context.push('/journal/day/${JournalEntry.dateKey(today)}'),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: c.journalSubtle,
          borderRadius: BorderRadius.circular(16),
          border: Border.fromBorderSide(c.tileBorderFor(c.journal)),
        ),
        child: Row(
          children: [
            Icon(
              hasEntry ? Icons.edit_note_rounded : Icons.add_circle_outline_rounded,
              color: c.journalText,
              size: 26,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasEntry
                        ? 'Today · $count note${count == 1 ? '' : 's'}'
                        : 'Write today\'s entry',
                    style: TextStyle(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 15),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatToday(today),
                    style: TextStyle(color: c.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                color: c.journalText),
          ],
        ),
      ),
    );
  }

  String _formatToday(DateTime d) {
    const months = [
      '', 'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];
    const days = [
      '', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday',
      'Saturday', 'Sunday'
    ];
    return '${days[d.weekday]}, ${months[d.month]} ${d.day}';
  }
}

// ── Day card (timeline) ───────────────────────────────────────────────────────

class _DayCard extends StatelessWidget {
  final String dateKey;
  final List<JournalEntry> entries; // already sorted newest-first

  const _DayCard({required this.dateKey, required this.entries});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final date = DateTime.parse(dateKey);
    final count = entries.length;
    final top = entries.first;

    // Aggregate attachments across all notes for this day
    int totalPhotos = 0;
    int totalVoice = 0;
    bool hasMusic = false;
    for (final e in entries) {
      totalPhotos += e.photoPaths.length;
      totalVoice += e.voiceNotePaths.length;
      if (e.musicUrl != null) hasMusic = true;
    }

    return GestureDetector(
      onTap: () => context.push('/journal/day/$dateKey'),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Date + note count badge
            Row(
              children: [
                Text(_formatDate(date),
                    style: TextStyle(
                        fontSize: 12,
                        color: c.journalText,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4)),
                const Spacer(),
                if (count > 1)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.journal.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('$count notes',
                        style: TextStyle(
                            fontSize: 11,
                            color: c.journalText,
                            fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
            // Top note preview
            if (top.heading != null && top.heading!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(top.heading!,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
            if (top.body != null && top.body!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(top.body!,
                  style: TextStyle(
                      fontSize: 14, color: c.textSecondary, height: 1.4),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ],
            // Aggregated attachment chips
            if (totalPhotos > 0 || totalVoice > 0 || hasMusic) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  if (totalPhotos > 0)
                    _AttachChip(
                        icon: Icons.photo_library_outlined,
                        label:
                            '$totalPhotos photo${totalPhotos > 1 ? 's' : ''}',
                        color: c.journal),
                  if (totalVoice > 0)
                    _AttachChip(
                        icon: Icons.mic_none_rounded,
                        label:
                            '$totalVoice voice${totalVoice > 1 ? 's' : ''}',
                        color: c.journal),
                  if (hasMusic)
                    _AttachChip(
                        icon: Icons.music_note_rounded,
                        label: 'Music',
                        color: c.journal),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime d) {
    const months = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[d.month]} ${d.day}, ${d.year}';
  }
}

class _AttachChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  const _AttachChip(
      {required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: c.textFor(color)),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  color: c.textFor(color),
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
