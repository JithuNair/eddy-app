import 'dart:convert';

class Reminder {
  final String id;
  final String title;
  final int hour;
  final int minute;

  /// ISO weekdays (1 = Monday … 7 = Sunday). Empty = every day.
  final List<int> weekdays;
  final bool enabled;

  /// true → alarm channel (alarm-stream volume, loud). false → gentle chime.
  final bool loud;

  const Reminder({
    required this.id,
    required this.title,
    required this.hour,
    required this.minute,
    this.weekdays = const [],
    this.enabled = true,
    this.loud = true,
  });

  bool get isDaily => weekdays.isEmpty;

  String get timeLabel {
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final ampm = hour < 12 ? 'AM' : 'PM';
    return '$h12:${minute.toString().padLeft(2, '0')} $ampm';
  }

  String get daysLabel {
    if (isDaily) return 'Every day';
    const names = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final sorted = List<int>.from(weekdays)..sort();
    return sorted.map((d) => names[d]).join(' · ');
  }

  Reminder copyWith({
    String? title,
    int? hour,
    int? minute,
    List<int>? weekdays,
    bool? enabled,
    bool? loud,
  }) {
    return Reminder(
      id: id,
      title: title ?? this.title,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      weekdays: weekdays ?? this.weekdays,
      enabled: enabled ?? this.enabled,
      loud: loud ?? this.loud,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'hour': hour,
        'minute': minute,
        'weekdays': weekdays,
        'enabled': enabled,
        'loud': loud,
      };

  factory Reminder.fromJson(Map<String, dynamic> json) => Reminder(
        id: json['id'] as String,
        title: json['title'] as String,
        hour: json['hour'] as int,
        minute: json['minute'] as int,
        weekdays: List<int>.from(json['weekdays'] as List? ?? []),
        enabled: json['enabled'] as bool? ?? true,
        loud: json['loud'] as bool? ?? true,
      );

  String toJsonString() => jsonEncode(toJson());

  factory Reminder.fromJsonString(String s) =>
      Reminder.fromJson(jsonDecode(s) as Map<String, dynamic>);
}
