import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/theme/color_tokens.dart';
import '../../focus/models/sound_option.dart';
import '../../reminders/services/notification_service.dart';
import '../models/anchor.dart';
import '../models/anchor_action.dart';
import '../providers/anchors_provider.dart';
import '../services/nfc_coordinator.dart';
import '../services/nfc_tag_service.dart';

Future<void> showAnchorEditorSheet({
  required BuildContext context,
  Anchor? existing,
  String? prefilledTagKey,
  String? prefilledTagHint,
  String? prefilledOutcomeMessage,
  VoidCallback? onDelete,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final l10n = MaterialLocalizations.of(context);
  final route = ModalBottomSheetRoute<void>(
    builder: (_) => AnchorEditorSheet(
      existing: existing,
      prefilledTagKey: prefilledTagKey,
      prefilledTagHint: prefilledTagHint,
      prefilledOutcomeMessage: prefilledOutcomeMessage,
      onDelete: onDelete,
    ),
    capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
    isScrollControlled: true,
    useSafeArea: true,
    barrierLabel: l10n.scrimLabel,
    barrierOnTapHint: l10n.scrimOnTapHint(l10n.bottomSheetLabel),
    modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
  );
  await navigator.push(route);
}

class AnchorEditorSheet extends ConsumerStatefulWidget {
  final Anchor? existing;
  final String? prefilledTagKey;
  final String? prefilledTagHint;
  final String? prefilledOutcomeMessage;
  final VoidCallback? onDelete;

  const AnchorEditorSheet({
    super.key,
    this.existing,
    this.prefilledTagKey,
    this.prefilledTagHint,
    this.prefilledOutcomeMessage,
    this.onDelete,
  });

  @override
  ConsumerState<AnchorEditorSheet> createState() => _AnchorEditorSheetState();
}

class _AnchorEditorSheetState extends ConsumerState<AnchorEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final String _draftAnchorId;
  late final NfcCoordinator _coordinator;

  String _tagKey = '';
  String _tagHint = '';
  String? _writeOutcomeMessage;
  String? _pendingMoveFromId;
  ({String tagKey, String tagHint, String? message, Anchor conflict})?
      _duplicateConflict;

  bool _listeningForMainTag = false;
  late List<AnchorAction> _actions;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _coordinator = ref.read(nfcCoordinatorProvider);
    final e = widget.existing;
    _draftAnchorId =
        e?.id ?? DateTime.now().millisecondsSinceEpoch.toString();
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _tagKey = e?.tagKey ?? widget.prefilledTagKey ?? '';
    _tagHint = e?.tagHint ?? widget.prefilledTagHint ?? '';
    _writeOutcomeMessage = widget.prefilledOutcomeMessage;
    _actions = List<AnchorAction>.from(e?.actions ?? const []);
  }

  @override
  void dispose() {
    _coordinator.setOverrideListener(null);
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _startMainTagScan() async {
    setState(() {
      _listeningForMainTag = true;
      _duplicateConflict = null;
      _validationError = null;
    });
    final coordinator = ref.read(nfcCoordinatorProvider);
    await coordinator.ensureReaderSession();
    coordinator.setOverrideListener((tag) async {
      coordinator.setOverrideListener(null);
      if (!mounted) return;
      final notifier = ref.read(anchorsProvider.notifier);
      final salt = await notifier.getSalt();
      final outcome = await NfcPairingProcessor.pairTag(
        salt: salt,
        anchorId: _draftAnchorId,
        tag: tag,
        confirmReplace: _askReplaceExistingNdef,
      );
      if (!mounted) return;

      final conflict = notifier.findByTagKey(
        outcome.tagKey,
        excludeId: widget.existing?.id,
      );
      setState(() {
        _listeningForMainTag = false;
        if (conflict != null) {
          _duplicateConflict = (
            tagKey: outcome.tagKey,
            tagHint: outcome.tagHint,
            message: outcome.message,
            conflict: conflict,
          );
        } else {
          _duplicateConflict = null;
          _pendingMoveFromId = null;
          _tagKey = outcome.tagKey;
          _tagHint = outcome.tagHint;
          _writeOutcomeMessage = outcome.message;
        }
      });
    });
  }

  void _cancelMainTagScan() {
    ref.read(nfcCoordinatorProvider).setOverrideListener(null);
    setState(() => _listeningForMainTag = false);
  }

  Future<bool> _askReplaceExistingNdef() async {
    if (!mounted) return false;
    final res = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final c = dialogCtx.colors;
        return AlertDialog(
          backgroundColor: c.surface,
          title: Text(
            'This tag already has data. Replace it?',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: c.textPrimary,
            ),
          ),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.pop(dialogCtx, false),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: c.textSecondary,
              ),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogCtx, true),
              style: FilledButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: c.anchors,
                foregroundColor: c.onAnchors,
              ),
              child: const Text('Replace'),
            ),
          ],
        );
      },
    );
    return res ?? false;
  }

  Future<void> _openActionPicker() async {
    if (_actions.length >= Anchor.maxActions) return;
    final picked = await showModalBottomSheet<AnchorAction>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ActionPickerSheet(
        coordinator: ref.read(nfcCoordinatorProvider),
        anchorsNotifier: ref.read(anchorsProvider.notifier),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _actions.add(picked);
        _validationError = null;
      });
    }
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _tagKey.isEmpty || _actions.isEmpty) {
      setState(() {
        _validationError = 'Add a name, tag, and at least one action';
      });
      return;
    }

    final notifier = ref.read(anchorsProvider.notifier);
    if (_pendingMoveFromId != null) {
      await notifier.detachTagFrom(_pendingMoveFromId!);
    }

    final anchor = Anchor(
      id: _draftAnchorId,
      name: name,
      tagKey: _tagKey,
      tagHint: _tagHint,
      enabled: widget.existing?.enabled ?? true,
      actions: List<AnchorAction>.from(_actions),
      createdAtMs:
          widget.existing?.createdAtMs ?? DateTime.now().millisecondsSinceEpoch,
    );
    await notifier.save(anchor);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isEditing = widget.existing != null;

    return SafeArea(
      top: false,
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isEditing ? 'Edit anchor' : 'New anchor',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 16),

              // 1. Name field
              TextField(
                controller: _nameCtrl,
                autofocus: !isEditing && widget.prefilledTagKey == null,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(fontSize: 15, color: c.textPrimary),
                onChanged: (_) {
                  if (_validationError != null) {
                    setState(() => _validationError = null);
                  }
                },
                decoration: InputDecoration(
                  hintText: 'e.g. Morning desk',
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
                    borderSide: BorderSide(color: c.anchors),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(height: 16),

              // 2. One-time pairing step
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.border),
                ),
                child: _buildTagSection(c),
              ),

              if (_duplicateConflict != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.anchorsSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.anchorsText),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Already linked to "${_duplicateConflict!.conflict.name}"',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          TextButton(
                            onPressed: () =>
                                setState(() => _duplicateConflict = null),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              foregroundColor: c.textSecondary,
                            ),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () {
                              final d = _duplicateConflict!;
                              setState(() {
                                _pendingMoveFromId = d.conflict.id;
                                _tagKey = d.tagKey;
                                _tagHint = d.tagHint;
                                _writeOutcomeMessage = d.message;
                                _duplicateConflict = null;
                                _validationError = null;
                              });
                            },
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              backgroundColor: c.anchors,
                              foregroundColor: c.onAnchors,
                            ),
                            child: const Text('Move to this anchor'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 18),

              // 3. Action chain (1..5)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'ACTIONS (${_actions.length}/${Anchor.maxActions})',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: c.textMuted,
                      letterSpacing: 1,
                    ),
                  ),
                  if (_actions.length < Anchor.maxActions)
                    TextButton.icon(
                      onPressed: _openActionPicker,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: c.anchorsText,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add action'),
                    ),
                ],
              ),
              if (_actions.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Add 1 to 5 actions to run in order.',
                    style: TextStyle(fontSize: 13, color: c.textMuted),
                  ),
                )
              else
                Column(
                  children: List.generate(_actions.length, (i) {
                    final action = _actions[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: c.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.border),
                      ),
                      child: Row(
                        children: [
                          SvgPicture.asset(
                            action.iconAsset,
                            width: 20,
                            height: 20,
                            colorFilter: ColorFilter.mode(
                              c.anchorsText,
                              BlendMode.srcIn,
                            ),
                            excludeFromSemantics: true,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              action.summary,
                              style: TextStyle(
                                fontSize: 14,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () =>
                                setState(() => _actions.removeAt(i)),
                            tooltip: 'Remove ${action.summary}',
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            icon: Icon(
                              Icons.close_rounded,
                              color: c.textSecondary,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),

              if (_validationError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _validationError!,
                  style: TextStyle(fontSize: 13, color: c.destructiveText),
                ),
              ],

              const SizedBox(height: 16),

              // 4. Save & Delete
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _save,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 52),
                    backgroundColor: c.anchors,
                    foregroundColor: c.onAnchors,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Save anchor',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),

              if (isEditing && widget.onDelete != null) ...[
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onDelete!();
                  },
                  style: TextButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                    foregroundColor: c.destructiveText,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text(
                    'Delete anchor',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTagSection(ColorTokens c) {
    if (_listeningForMainTag) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SvgPicture.asset(
                'assets/icons/anchors/tap_tag.svg',
                width: 24,
                height: 24,
                colorFilter: ColorFilter.mode(c.anchorsText, BlendMode.srcIn),
                excludeFromSemantics: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Hold your phone to the tag',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: _cancelMainTagScan,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: c.textSecondary,
              ),
              child: const Text('Cancel'),
            ),
          ),
        ],
      );
    }

    if (_tagKey.isEmpty) {
      return Row(
        children: [
          SvgPicture.asset(
            'assets/icons/anchors/tap_tag.svg',
            width: 24,
            height: 24,
            colorFilter: ColorFilter.mode(c.textSecondary, BlendMode.srcIn),
            excludeFromSemantics: true,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'No tag linked yet',
              style: TextStyle(fontSize: 14, color: c.textSecondary),
            ),
          ),
          FilledButton(
            onPressed: _startMainTagScan,
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: c.anchors,
              foregroundColor: c.onAnchors,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Link a tag',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SvgPicture.asset(
              'assets/icons/anchors/tap_tag.svg',
              width: 22,
              height: 22,
              colorFilter: ColorFilter.mode(c.anchorsText, BlendMode.srcIn),
              excludeFromSemantics: true,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Tag linked (••••$_tagHint)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
            ),
            TextButton(
              onPressed: _startMainTagScan,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: c.anchorsText,
              ),
              child: const Text('Change tag'),
            ),
          ],
        ),
        if (_writeOutcomeMessage != null) ...[
          const SizedBox(height: 6),
          Text(
            _writeOutcomeMessage!,
            style: TextStyle(fontSize: 12, color: c.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _ActionPickerSheet extends StatefulWidget {
  final NfcCoordinator coordinator;
  final AnchorsNotifier anchorsNotifier;

  const _ActionPickerSheet({
    required this.coordinator,
    required this.anchorsNotifier,
  });

  @override
  State<_ActionPickerSheet> createState() => _ActionPickerSheetState();
}

class _ActionPickerSheetState extends State<_ActionPickerSheet> {
  AnchorActionType? _configuring;

  // Focus sound
  String _soundId = 'brown_noise';

  // Focus timer
  int _timerMinutes = 25;
  final _intentionCtrl = TextEditingController();

  // Fire reminder
  final _reminderTitleCtrl = TextEditingController();
  int _delayMinutes = 0;
  bool _loud = true;

  // Water nag
  bool _scanningConfirm = false;
  String _confirmTagKey = '';
  String _confirmTagHint = '';
  bool? _notificationsAllowed;

  @override
  void dispose() {
    widget.coordinator.setOverrideListener(null);
    _intentionCtrl.dispose();
    _reminderTitleCtrl.dispose();
    super.dispose();
  }

  Future<void> _startConfirmScan() async {
    setState(() => _scanningConfirm = true);
    await widget.coordinator.ensureReaderSession();
    widget.coordinator.setOverrideListener((tag) async {
      widget.coordinator.setOverrideListener(null);
      if (!mounted) return;
      final salt = await widget.anchorsNotifier.getSalt();
      final id = NfcPairingProcessor.identifyTag(salt: salt, tag: tag);
      if (!mounted) return;
      setState(() {
        _scanningConfirm = false;
        _confirmTagKey = id.tagKey;
        _confirmTagHint = id.tagHint;
      });
    });
  }

  Future<void> _selectType(AnchorActionType type) async {
    switch (type) {
      case AnchorActionType.dismissReminder:
      case AnchorActionType.snoozeReminder:
        Navigator.pop(context, AnchorAction(type: type));
        return;
      case AnchorActionType.waterNag:
        final allowed = await NotificationService.instance.notificationsEnabled();
        if (!mounted) return;
        setState(() {
          _notificationsAllowed = allowed;
          _configuring = type;
        });
        return;
      default:
        setState(() => _configuring = type);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
      top: false,
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: _configuring == null
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Add action',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final type in AnchorAction.availableTypes)
                      ListTile(
                        minTileHeight: 52,
                        contentPadding: EdgeInsets.zero,
                        leading: SvgPicture.asset(
                          AnchorAction(type: type).iconAsset,
                          width: 22,
                          height: 22,
                          colorFilter: ColorFilter.mode(
                            c.anchorsText,
                            BlendMode.srcIn,
                          ),
                          excludeFromSemantics: true,
                        ),
                        title: Text(
                          AnchorAction(type: type).label,
                          style: TextStyle(
                            fontSize: 15,
                            color: c.textPrimary,
                          ),
                        ),
                        onTap: () => _selectType(type),
                      ),
                  ],
                )
              : _buildConfigForm(c),
        ),
      ),
    );
  }

  Widget _buildConfigForm(ColorTokens c) {
    switch (_configuring!) {
      case AnchorActionType.startFocusSound:
        final options = [
          ...kBundledSounds.where((s) => s.source != SoundSource.none),
          streamSoundOption(''),
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Start Focus sound',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: options.map((opt) {
                final selected = _soundId == opt.id;
                return ChoiceChip(
                  label: Text(opt.label),
                  selected: selected,
                  onSelected: (_) => setState(() => _soundId = opt.id),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  AnchorAction(
                    type: AnchorActionType.startFocusSound,
                    params: {'soundId': _soundId},
                  ),
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: c.anchors,
                  foregroundColor: c.onAnchors,
                ),
                child: const Text('Add'),
              ),
            ),
          ],
        );

      case AnchorActionType.startFocusTimer:
        const durations = [5, 10, 15, 25, 45, 60];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Start Focus timer',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: durations.map((m) {
                return ChoiceChip(
                  label: Text('${m}m'),
                  selected: _timerMinutes == m,
                  onSelected: (_) => setState(() => _timerMinutes = m),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _intentionCtrl,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(color: c.textPrimary),
              decoration: InputDecoration(
                hintText: 'Intention (optional)',
                hintStyle: TextStyle(color: c.textMuted),
                filled: true,
                fillColor: c.surfaceElevated,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  AnchorAction(
                    type: AnchorActionType.startFocusTimer,
                    params: {
                      'durationMinutes': _timerMinutes,
                      'intention': _intentionCtrl.text.trim(),
                    },
                  ),
                ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: c.anchors,
                  foregroundColor: c.onAnchors,
                ),
                child: const Text('Add'),
              ),
            ),
          ],
        );

      case AnchorActionType.fireReminder:
        const delays = [0, 15, 30, 45, 60];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Fire a reminder',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reminderTitleCtrl,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(color: c.textPrimary),
              decoration: InputDecoration(
                hintText: 'Reminder title',
                hintStyle: TextStyle(color: c.textMuted),
                filled: true,
                fillColor: c.surfaceElevated,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: delays.map((d) {
                return ChoiceChip(
                  label: Text(d == 0 ? 'Now' : '${d}m'),
                  selected: _delayMinutes == d,
                  onSelected: (_) => setState(() => _delayMinutes = d),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Loud alarm',
                style: TextStyle(color: c.textPrimary),
              ),
              value: _loud,
              onChanged: (v) => setState(() => _loud = v),
              activeThumbColor: c.anchors,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  final title = _reminderTitleCtrl.text.trim();
                  Navigator.pop(
                    context,
                    AnchorAction(
                      type: AnchorActionType.fireReminder,
                      params: {
                        'title': title.isEmpty ? 'Eddy reminder' : title,
                        'delayMinutes': _delayMinutes,
                        'loud': _loud,
                      },
                    ),
                  );
                },
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: c.anchors,
                  foregroundColor: c.onAnchors,
                ),
                child: const Text('Add'),
              ),
            ),
          ],
        );

      case AnchorActionType.waterNag:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Water check-in nag',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Vibrates every 15s for up to 3 min until you tap your confirm tag.',
              style: TextStyle(fontSize: 13, color: c.textSecondary),
            ),
            if (_notificationsAllowed == false) ...[
              const SizedBox(height: 8),
              Text(
                'Notifications are off — vibration will still run and can be stopped in Eddy.',
                style: TextStyle(fontSize: 12, color: c.anchorsText),
              ),
            ],
            const SizedBox(height: 14),
            if (_scanningConfirm)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Hold your phone to the tag',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      widget.coordinator.setOverrideListener(null);
                      setState(() => _scanningConfirm = false);
                    },
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: const Text('Cancel'),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _confirmTagKey.isEmpty
                          ? 'No confirm tag linked'
                          : 'Confirm tag (••••$_confirmTagHint)',
                      style: TextStyle(
                        fontSize: 14,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: _startConfirmScan,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      backgroundColor: c.anchors,
                      foregroundColor: c.onAnchors,
                    ),
                    child: const Text('Scan confirm tag'),
                  ),
                ],
              ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _confirmTagKey.isEmpty
                    ? null
                    : () => Navigator.pop(
                          context,
                          AnchorAction(
                            type: AnchorActionType.waterNag,
                            params: {
                              'confirmTagKey': _confirmTagKey,
                              'confirmTagHint': _confirmTagHint,
                            },
                          ),
                        ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: c.anchors,
                  foregroundColor: c.onAnchors,
                ),
                child: const Text('Add'),
              ),
            ),
          ],
        );

      case AnchorActionType.dismissReminder:
      case AnchorActionType.snoozeReminder:
      case AnchorActionType.pauseSocialStub:
        return const SizedBox.shrink();
    }
  }
}
