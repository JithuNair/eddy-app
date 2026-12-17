import 'anchor_action.dart';

class Anchor {
  static const int maxActions = 5;

  final String id;
  final String name;
  final String tagKey;
  final String tagHint;
  final bool enabled;
  final List<AnchorAction> actions;
  final int createdAtMs;

  const Anchor({
    required this.id,
    required this.name,
    required this.tagKey,
    required this.tagHint,
    this.enabled = true,
    required this.actions,
    required this.createdAtMs,
  });

  bool get hasTag => tagKey.isNotEmpty;

  String get actionsSummary {
    if (actions.isEmpty) return 'No actions';
    return actions.map((a) => a.summary).join(' · ');
  }

  Anchor copyWith({
    String? name,
    String? tagKey,
    String? tagHint,
    bool? enabled,
    List<AnchorAction>? actions,
  }) {
    return Anchor(
      id: id,
      name: name ?? this.name,
      tagKey: tagKey ?? this.tagKey,
      tagHint: tagHint ?? this.tagHint,
      enabled: enabled ?? this.enabled,
      actions: actions ?? this.actions,
      createdAtMs: createdAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'tagKey': tagKey,
        'tagHint': tagHint,
        'enabled': enabled,
        'actions': actions.map((a) => a.toJson()).toList(),
        'createdAtMs': createdAtMs,
      };

  factory Anchor.fromJson(Map<String, dynamic> json) {
    final rawActions = json['actions'] as List? ?? const [];
    return Anchor(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      tagKey: json['tagKey'] as String? ?? '',
      tagHint: json['tagHint'] as String? ?? '',
      enabled: json['enabled'] as bool? ?? true,
      actions: rawActions
          .whereType<Map>()
          .map((e) => AnchorAction.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      createdAtMs: json['createdAtMs'] as int? ?? 0,
    );
  }
}
