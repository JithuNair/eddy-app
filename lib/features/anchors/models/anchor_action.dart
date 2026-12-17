import '../../focus/models/sound_option.dart';

/// Tier 2 feature flag: hides "Pause social apps" completely while false.
const bool kEnableAnchorAppPause = false;

class FeatureFlags {
  static const bool anchorAppPause = kEnableAnchorAppPause;
}

enum AnchorActionType {
  dismissReminder,
  snoozeReminder,
  startFocusSound,
  startFocusTimer,
  fireReminder,
  waterNag,
  // TODO(anchors-tier2): hand off to Android Digital Wellbeing Focus Mode / DND via documented Intent
  pauseSocialStub,
}

/// A single step executed sequentially when an Anchor NFC tag is tapped.
class AnchorAction {
  final AnchorActionType type;
  final Map<String, dynamic> params;

  const AnchorAction({
    required this.type,
    this.params = const {},
  });

  static const List<AnchorActionType> tier1Types = [
    AnchorActionType.dismissReminder,
    AnchorActionType.snoozeReminder,
    AnchorActionType.startFocusSound,
    AnchorActionType.startFocusTimer,
    AnchorActionType.fireReminder,
    AnchorActionType.waterNag,
  ];

  static List<AnchorActionType> get availableTypes => [
        ...tier1Types,
        if (kEnableAnchorAppPause) AnchorActionType.pauseSocialStub,
      ];

  String get label => switch (type) {
        AnchorActionType.dismissReminder => 'Cancel Eddy reminder',
        AnchorActionType.snoozeReminder => 'Snooze Eddy reminder (10m)',
        AnchorActionType.startFocusSound => 'Start Focus sound',
        AnchorActionType.startFocusTimer => 'Start Focus timer',
        AnchorActionType.fireReminder => 'Fire a reminder',
        AnchorActionType.waterNag => 'Water check-in nag',
        AnchorActionType.pauseSocialStub => 'Pause social apps',
      };

  String get iconAsset => switch (type) {
        AnchorActionType.dismissReminder =>
          'assets/icons/anchors/alarm_cancel.svg',
        AnchorActionType.snoozeReminder =>
          'assets/icons/anchors/alarm_snooze.svg',
        AnchorActionType.startFocusSound =>
          'assets/icons/anchors/focus_sound.svg',
        AnchorActionType.startFocusTimer => 'assets/icons/anchors/timer.svg',
        AnchorActionType.fireReminder => 'assets/icons/anchors/reminder.svg',
        AnchorActionType.waterNag => 'assets/icons/anchors/water_cup.svg',
        AnchorActionType.pauseSocialStub => 'assets/icons/anchors/tap_tag.svg',
      };

  String get summary {
    switch (type) {
      case AnchorActionType.dismissReminder:
        return 'Cancel reminder';
      case AnchorActionType.snoozeReminder:
        return 'Snooze 10m';
      case AnchorActionType.startFocusSound:
        final soundId = params['soundId'] as String? ?? 'brown_noise';
        if (soundId == 'stream') return 'Music Stream';
        final match = kBundledSounds.where((s) => s.id == soundId);
        return match.isNotEmpty ? match.first.label : 'Brown Noise';
      case AnchorActionType.startFocusTimer:
        final mins = params['durationMinutes'] as int? ?? 25;
        final intention = (params['intention'] as String? ?? '').trim();
        return intention.isEmpty ? '${mins}m timer' : '${mins}m timer · $intention';
      case AnchorActionType.fireReminder:
        final title = (params['title'] as String? ?? 'Reminder').trim();
        final delay = params['delayMinutes'] as int? ?? 0;
        return delay == 0 ? title : '$title (${delay}m)';
      case AnchorActionType.waterNag:
        final hint = params['confirmTagHint'] as String? ?? '';
        return hint.isNotEmpty ? 'Water check-in (••••$hint)' : 'Water check-in';
      case AnchorActionType.pauseSocialStub:
        return 'Pause social apps';
    }
  }

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'params': Map<String, dynamic>.from(params),
      };

  factory AnchorAction.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String? ?? '';
    final type = AnchorActionType.values.firstWhere(
      (t) => t.name == typeName,
      orElse: () => AnchorActionType.dismissReminder,
    );
    final rawParams = json['params'];
    final params = rawParams is Map
        ? Map<String, dynamic>.from(rawParams)
        : const <String, dynamic>{};
    return AnchorAction(type: type, params: params);
  }
}
