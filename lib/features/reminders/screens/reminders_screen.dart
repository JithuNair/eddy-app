import '../../../core/widgets/eddy_actions.dart';
import 'package:flutter/material.dart';
import '../../../core/motion/reduce_motion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/color_tokens.dart';
import '../../../core/widgets/eddy_scaffold.dart';
import '../../../core/widgets/eddy_header.dart';
import '../models/reminder.dart';
import '../providers/reminder_permission_provider.dart';
import '../providers/reminders_provider.dart';

class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen>
    with WidgetsBindingObserver {
  /// Banner states already reported this tab visit (analytics: once each).
  final Set<ReminderBanner> _reported = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The screen is rebuilt each time the tab is opened (ShellRoute), so
    // this re-checks on every visit, not only the first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(reminderPermissionProvider.notifier).refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from Settings while this tab is visible.
    if (state == AppLifecycleState.resumed) {
      ref.read(reminderPermissionProvider.notifier).refresh();
    }
  }

  void _reportShown(ReminderBanner banner) {
    if (banner == ReminderBanner.none || !_reported.add(banner)) return;
    ref.read(reminderAnalyticsProvider)(
        'reminders_permission_banner_shown', {'state': banner.analyticsState});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduceMotion = reduceMotionOf(context);
    final reminders = ref.watch(remindersProvider);
    final permission = ref.watch(reminderPermissionProvider).valueOrNull;
    // No banner while the first check is running (don't flash one).
    final banner = permission?.bannerFor(
          hasEnabledReminder: reminders.any((r) => r.enabled),
          now: ref.read(reminderClockProvider)(),
        ) ??
        ReminderBanner.none;
    _reportShown(banner);
    final compact = banner != ReminderBanner.none &&
        MediaQuery.textScalerOf(context).scale(14) > 21;

    return EddyScaffold(
      accentColor: c.reminders,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: CustomScrollView(
                physics: const BouncingScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: EddyHeader(
                      padding: EdgeInsets.fromLTRB(24, compact ? 8 : 36, 24, 0),
                      title: 'Reminders',
                      subtitle:
                          'Meds, water, whatever your brain won\'t hold onto.',
                      accentColor: c.reminders,
                    ).enter(reduceMotion, 0),
                  ),
                  if (banner != ReminderBanner.none)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding:
                            EdgeInsets.fromLTRB(24, compact ? 8 : 16, 24, 0),
                        child: ReminderPermissionBanner(
                          banner: banner,
                          onPrimary: () {
                            final n =
                                ref.read(reminderPermissionProvider.notifier);
                            banner == ReminderBanner.notificationsOff
                                ? n.turnOnNotifications()
                                : n.allowExact();
                          },
                          onDismiss: banner == ReminderBanner.exactOff
                              ? () => ref
                                  .read(reminderPermissionProvider.notifier)
                                  .dismissExact()
                              : null,
                        ),
                      ),
                    ),
                  if (reminders.isEmpty)
                    const SliverFillRemaining(
                        hasScrollBody: false,
                        child: EddyEmptyState(
                            section: 'reminders',
                            title: 'No reminders yet',
                            hint: 'Tap + to set your first one.'))
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(24, compact ? 8 : 24, 24, 8),
                      sliver: SliverList.separated(
                        itemCount: reminders.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, i) => _ReminderCard(
                          reminder: reminders[i],
                          colors: c,
                          onToggle: () => ref
                              .read(remindersProvider.notifier)
                              .toggle(reminders[i].id),
                          onTap: () => _showEditor(context, reminders[i]),
                          onDelete: () => _delete(reminders[i]),
                        ).enter(reduceMotion, 60 * i, durationMs: 350),
                      ),
                    ),
                ],
              ),
            ),
            // Reserve the button's actual height outside the scroll viewport.
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: EddyExtendedFab(
                  label: 'Add reminder',
                  onPressed: () => _showEditor(context, null),
                  accent: c.reminders,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(Reminder deleted) async {
    final notifier = ref.read(remindersProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final c = context.colors;
    notifier.remove(deleted.id);
    messenger.clearSnackBars();
    final bar = messenger.showSnackBar(SnackBar(
      persist: false,
      duration: const Duration(seconds: 5),
      backgroundColor: c.surfaceElevated,
      content: Text('Deleted "${deleted.title}"',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: c.textPrimary)),
      action: SnackBarAction(
        label: 'Undo',
        textColor: c.remindersText,
        onPressed: () => notifier.restore(deleted),
      ),
    ));
    if (await bar.closed != SnackBarClosedReason.action && notifier.mounted) {
      notifier.commitBackup(deleted.id);
    }
  }

  Future<void> _showEditor(BuildContext context, Reminder? existing) async {
    // Same route showModalBottomSheet builds, kept so we can await
    // `route.completed`, which resolves only after the exit animation.
    // showModalBottomSheet's future resolves when the pop *starts*: if the
    // banner is inserted then, the page is still behind the sheet's modal
    // barrier (semantics blocked) and the list's semantics node keeps its
    // old position after the barrier goes (QC F1).
    //
    // Root navigator (= showModalBottomSheet(useRootNavigator: true)) so the
    // scrim covers the nav bar too. No backgroundColor is pinned here: the
    // sheet takes the surface from the live bottomSheetTheme, and the editor
    // reads context.colors on every build, so a light/dark switch while the
    // sheet is open repaints both background and text (the title used to go
    // invisible: new-theme ink on the old-theme surface).
    final navigator = Navigator.of(context, rootNavigator: true);
    final l10n = MaterialLocalizations.of(context);
    final route = ModalBottomSheetRoute<bool>(
      builder: (_) => _ReminderEditor(
          existing: existing, ref: ref, onDelete: () => _delete(existing!)),
      capturedThemes:
          InheritedTheme.capture(from: context, to: navigator.context),
      isScrollControlled: true,
      useSafeArea: true,
      barrierLabel: l10n.scrimLabel,
      barrierOnTapHint: l10n.scrimOnTapHint(l10n.bottomSheetLabel),
      modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    );
    navigator.push(route);
    final savedEnabled = await route.completed;
    if (savedEnabled == null || !mounted) return;
    // Right after the sheet closes: maybe ask for notifications, re-check.
    await ref
        .read(reminderPermissionProvider.notifier)
        .onReminderSaved(enabled: savedEnabled);
  }
}

/// Permission banner under the Reminders header (P0-9 §2).
class ReminderPermissionBanner extends StatelessWidget {
  final ReminderBanner banner;
  final VoidCallback onPrimary;
  final VoidCallback? onDismiss;

  const ReminderPermissionBanner({
    super.key,
    required this.banner,
    required this.onPrimary,
    this.onDismiss,
  });

  static const notificationsOffTitle = 'Notifications are off for Eddy';
  static const notificationsOffBody =
      'Your reminders won\'t appear until you turn them on.';
  static const exactOffTitle = 'Reminders might arrive late';
  static const exactOffBody =
      'Allow "Alarms & reminders" so Eddy can ring on time.';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final notifOff = banner == ReminderBanner.notificationsOff;
    final title = notifOff ? notificationsOffTitle : exactOffTitle;
    final body = notifOff ? notificationsOffBody : exactOffBody;

    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: c.remindersSubtle,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.remindersText, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  notifOff
                      ? Icons.notifications_off_outlined
                      : Icons.schedule_rounded,
                  color: c.remindersText,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary)),
                      const SizedBox(height: 4),
                      Text(body,
                          style:
                              TextStyle(fontSize: 13, color: c.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (onDismiss != null)
                  TextButton(
                    onPressed: onDismiss,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: c.textSecondary,
                    ),
                    child: const Text('Not now'),
                  ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: onPrimary,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    backgroundColor: c.reminders,
                    foregroundColor: c.onReminders,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(notifOff ? 'Turn on' : 'Allow',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  final Reminder reminder;
  final ColorTokens colors;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _ReminderCard({
    required this.reminder,
    required this.colors,
    required this.onToggle,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c = colors;
    final active = reminder.enabled;

    return Dismissible(
      key: ValueKey(reminder.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: c.destructive.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(Icons.delete_outline_rounded, color: c.destructive),
      ),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: active
                  ? c.reminders.withValues(alpha: 0.35)
                  : c.border.withValues(alpha: 0.6),
              width: 0.8,
            ),
          ),
          child: Row(
            children: [
              Icon(
                reminder.loud
                    ? Icons.alarm_rounded
                    : Icons.notifications_none_rounded,
                color: active ? c.remindersText : c.textMuted,
                size: 22,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(reminder.title,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: active ? c.textPrimary : c.textMuted,
                                )),
                    const SizedBox(height: 2),
                    Text('${reminder.timeLabel} · ${reminder.daysLabel}',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: c.textSecondary)),
                  ],
                ),
              ),
              Switch(
                value: active,
                onChanged: (_) => onToggle(),
                activeColor: c.reminders,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Add/edit bottom sheet ──────────────────────────────────────────────────────

class _ReminderEditor extends StatefulWidget {
  final Reminder? existing;
  final WidgetRef ref;
  final VoidCallback onDelete;

  const _ReminderEditor(
      {required this.existing, required this.ref, required this.onDelete});

  @override
  State<_ReminderEditor> createState() => _ReminderEditorState();
}

class _ReminderEditorState extends State<_ReminderEditor> {
  late final TextEditingController _titleCtrl;
  late TimeOfDay _time;
  late Set<int> _weekdays;
  late bool _loud;

  /// Set when Save is tapped with an empty name; cleared on typing.
  String? _titleError;

  static const _dayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _time =
        e != null ? TimeOfDay(hour: e.hour, minute: e.minute) : TimeOfDay.now();
    _weekdays = Set<int>.of(e?.weekdays ?? const []);
    _loud = e?.loud ?? true;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  void _save() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _titleError = 'Give the reminder a name first.');
      return;
    }

    final notifier = widget.ref.read(remindersProvider.notifier);
    final enabled = widget.existing?.enabled ?? true;
    if (widget.existing != null) {
      notifier.update(widget.existing!.copyWith(
        title: title,
        hour: _time.hour,
        minute: _time.minute,
        weekdays: _weekdays.toList(),
        loud: _loud,
      ));
    } else {
      notifier.add(Reminder(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        title: title,
        hour: _time.hour,
        minute: _time.minute,
        weekdays: _weekdays.toList(),
        loud: _loud,
      ));
    }
    Navigator.pop(context, enabled);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
        top: false,
        child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: SingleChildScrollView(
              // Keep all seven 48dp weekday targets on one row at 360dp.
              padding: EdgeInsets.symmetric(
                vertical: 24,
                horizontal: MediaQuery.sizeOf(context).width < 384 ? 12 : 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      widget.existing != null
                          ? 'Edit reminder'
                          : 'New reminder',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary)),
                  const SizedBox(height: 18),

                  TextField(
                    controller: _titleCtrl,
                    autofocus: widget.existing == null,
                    textCapitalization: TextCapitalization.sentences,
                    style: TextStyle(fontSize: 15, color: c.textPrimary),
                    onChanged: (_) {
                      if (_titleError != null) {
                        setState(() => _titleError = null);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'e.g. Take meds',
                      errorText: _titleError,
                      errorMaxLines: 3,
                      // Theme error red (#FF6B6B) is under 4.5:1 on the light surface.
                      errorStyle: TextStyle(fontSize: 13, color: c.destructive),
                      errorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: c.destructive),
                      ),
                      focusedErrorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            BorderSide(color: c.destructive, width: 1.5),
                      ),
                      hintStyle: TextStyle(color: c.textMuted),
                      filled: true,
                      fillColor: c.surfaceElevated,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: c.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: c.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: c.reminders),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Time picker row
                  GestureDetector(
                    onTap: _pickTime,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: c.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.border),
                      ),
                      child: Wrap(
                        spacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Icon(Icons.schedule_rounded,
                              color: c.remindersText, size: 20),
                          Text(_time.format(context),
                              style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  color: c.textPrimary)),
                          Text('Change',
                              style: TextStyle(
                                  fontSize: 13, color: c.remindersText)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Weekday selector — empty selection means every day
                  Text('REPEAT',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: c.textSecondary,
                          letterSpacing: 1)),
                  const SizedBox(height: 8),
                  Wrap(
                    runSpacing: 6,
                    children: List.generate(7, (i) {
                      final day = i + 1;
                      final selected = _weekdays.contains(day);
                      return Semantics(
                        button: true,
                        toggled: selected,
                        label: const [
                          'Monday',
                          'Tuesday',
                          'Wednesday',
                          'Thursday',
                          'Friday',
                          'Saturday',
                          'Sunday'
                        ][i],
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() {
                            selected
                                ? _weekdays.remove(day)
                                : _weekdays.add(day);
                          }),
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: selected
                                  ? c.remindersSubtle
                                  : c.surfaceElevated,
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: selected ? c.reminders : c.border,
                                  width: selected ? 1.2 : 0.8),
                            ),
                            child: Center(
                              child: Text(_dayLabels[i],
                                  semanticsLabel: '',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                      color: selected
                                          ? c.remindersText
                                          : c.textSecondary)),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 4),
                  Text(_weekdays.isEmpty ? 'Rings every day' : '',
                      style: TextStyle(fontSize: 11, color: c.textMuted)),
                  const SizedBox(height: 12),

                  // Loud alarm toggle — alarm volume vs gentle chime.
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    decoration: BoxDecoration(
                      color: c.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                            _loud
                                ? Icons.volume_up_rounded
                                : Icons.volume_down_rounded,
                            color: _loud ? c.remindersText : c.textMuted,
                            size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Loud alarm',
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: c.textPrimary)),
                              Text(
                                _loud
                                    ? 'Rings at alarm volume. Vibrates if silenced.'
                                    : 'Gentle chime. Still vibrates if silenced.',
                                style:
                                    TextStyle(fontSize: 11, color: c.textMuted),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _loud,
                          onChanged: (v) => setState(() => _loud = v),
                          activeColor: c.reminders,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _save,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 52),
                        backgroundColor: c.reminders,
                        foregroundColor: c.onReminders,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text(
                          widget.existing != null
                              ? 'Save changes'
                              : 'Set reminder',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                  if (widget.existing != null) ...[
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onDelete();
                      },
                      style: TextButton.styleFrom(
                        minimumSize: const Size(double.infinity, 48),
                        foregroundColor: c.destructive,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Delete reminder',
                          textAlign: TextAlign.center),
                    ),
                  ],
                ],
              ),
            )));
  }
}
