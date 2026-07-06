import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/color_tokens.dart';
import '../../../core/widgets/eddy_scaffold.dart';
import '../../../core/widgets/eddy_header.dart';
import '../models/reminder.dart';
import '../providers/reminders_provider.dart';

class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final reminders = ref.watch(remindersProvider);

    return EddyScaffold(
      accentColor: c.reminders,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EddyHeader(
              title: 'Reminders',
              subtitle: 'Meds, water, whatever your brain won\'t hold onto.',
              accentColor: c.reminders,
            ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.04, end: 0),
            Expanded(
              child: reminders.isEmpty
                  ? _EmptyState(colors: c)
                  : ListView.separated(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
                      itemCount: reminders.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, i) => _ReminderCard(
                        reminder: reminders[i],
                        colors: c,
                        onToggle: () => ref
                            .read(remindersProvider.notifier)
                            .toggle(reminders[i].id),
                        onTap: () =>
                            _showEditor(context, ref, reminders[i]),
                        onDelete: () => ref
                            .read(remindersProvider.notifier)
                            .remove(reminders[i].id),
                      )
                          .animate()
                          .fadeIn(delay: (60 * i).ms, duration: 350.ms)
                          .slideY(begin: 0.04, end: 0),
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showEditor(context, ref, null),
        backgroundColor: c.reminders,
        foregroundColor: Colors.black87,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: const Icon(Icons.add_alarm_rounded),
      ),
    );
  }

  void _showEditor(BuildContext context, WidgetRef ref, Reminder? existing) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _ReminderEditor(existing: existing, ref: ref),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final ColorTokens colors;
  const _EmptyState({required this.colors});

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.alarm_rounded, size: 44, color: c.reminders.withValues(alpha: 0.5)),
          const SizedBox(height: 16),
          Text('No reminders yet',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text('Tap + to set your first one.',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: c.textMuted)),
        ],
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
          color: Colors.redAccent.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_outline_rounded,
            color: Colors.redAccent),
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
                reminder.loud ? Icons.alarm_rounded : Icons.notifications_none_rounded,
                color: active ? c.reminders : c.textMuted,
                size: 22,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(reminder.title,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(
                              color: active ? c.textPrimary : c.textMuted,
                            )),
                    const SizedBox(height: 2),
                    Text('${reminder.timeLabel} · ${reminder.daysLabel}',
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: c.textMuted)),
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

  const _ReminderEditor({required this.existing, required this.ref});

  @override
  State<_ReminderEditor> createState() => _ReminderEditorState();
}

class _ReminderEditorState extends State<_ReminderEditor> {
  late final TextEditingController _titleCtrl;
  late TimeOfDay _time;
  late Set<int> _weekdays;
  late bool _loud;

  static const _dayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _time = e != null
        ? TimeOfDay(hour: e.hour, minute: e.minute)
        : TimeOfDay.now();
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
    if (title.isEmpty) return;

    final notifier = widget.ref.read(remindersProvider.notifier);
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
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          24, 24, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.existing != null ? 'Edit reminder' : 'New reminder',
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
            decoration: InputDecoration(
              hintText: 'e.g. Take meds',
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
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          ),
          const SizedBox(height: 16),

          // Time picker row
          GestureDetector(
            onTap: _pickTime,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: c.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  Icon(Icons.schedule_rounded, color: c.reminders, size: 20),
                  const SizedBox(width: 12),
                  Text(_time.format(context),
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary)),
                  const Spacer(),
                  Text('Change',
                      style: TextStyle(fontSize: 13, color: c.reminders)),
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
                  color: c.textMuted,
                  letterSpacing: 1)),
          const SizedBox(height: 8),
          Row(
            children: List.generate(7, (i) {
              final day = i + 1;
              final selected = _weekdays.contains(day);
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => setState(() {
                    selected ? _weekdays.remove(day) : _weekdays.add(day);
                  }),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: selected ? c.remindersSubtle : c.surfaceElevated,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: selected ? c.reminders : c.border,
                          width: selected ? 1.2 : 0.8),
                    ),
                    child: Center(
                      child: Text(_dayLabels[i],
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: selected
                                  ? c.reminders
                                  : c.textMuted)),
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
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: c.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                Icon(_loud ? Icons.volume_up_rounded : Icons.volume_down_rounded,
                    color: _loud ? c.reminders : c.textMuted, size: 20),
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
                        style: TextStyle(fontSize: 11, color: c.textMuted),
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
            height: 52,
            child: FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                backgroundColor: c.reminders,
                foregroundColor: Colors.black87,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: Text(
                  widget.existing != null ? 'Save changes' : 'Set reminder',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}
