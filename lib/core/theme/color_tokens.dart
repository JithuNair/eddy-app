import 'package:flutter/material.dart';

@immutable
class ColorTokens extends ThemeExtension<ColorTokens> {
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color darkOverlay;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color destructive;

  Color get destructiveText => surface.computeLuminance() > 0.5
      ? const Color(0xFFB3261E)
      : const Color(0xFFFFB4AB);

  final Color regulate;
  final Color regulateSubtle;
  final Color focus;
  final Color focusSubtle;
  final Color momentum;
  final Color momentumSubtle;
  final Color journal;
  final Color journalSubtle;
  final Color reminders;
  final Color remindersSubtle;
  final Color anchors;
  final Color anchorsSubtle;
  final Color mistBlue;

  // P0-1 contrast tokens. onX = ink on an accent fill; xText = accent used
  // as a foreground (text/icons) at full opacity.
  final Color onRegulate;
  final Color onFocus;
  final Color onMomentum;
  final Color onJournal;
  final Color onReminders;
  final Color onAnchors;
  final Color onLabour;
  final Color regulateText;
  final Color focusText;
  final Color momentumText;
  final Color journalText;
  final Color remindersText;
  final Color anchorsText;
  final Color labour;
  final Color labourSubtle;
  final Color labourAccent;
  final Color labourText;
  final Color focusTrack;

  const ColorTokens({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.darkOverlay,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.destructive,
    required this.regulate,
    required this.regulateSubtle,
    required this.focus,
    required this.focusSubtle,
    required this.momentum,
    required this.momentumSubtle,
    required this.journal,
    required this.journalSubtle,
    required this.reminders,
    required this.remindersSubtle,
    required this.anchors,
    required this.anchorsSubtle,
    required this.mistBlue,
    required this.onRegulate,
    required this.onFocus,
    required this.onMomentum,
    required this.onJournal,
    required this.onReminders,
    required this.onAnchors,
    required this.onLabour,
    required this.regulateText,
    required this.focusText,
    required this.momentumText,
    required this.journalText,
    required this.remindersText,
    required this.anchorsText,
    required this.labour,
    required this.labourSubtle,
    required this.labourAccent,
    required this.labourText,
    required this.focusTrack,
  });

  static const dark = ColorTokens(
    background: Color(0xFF0B1220),
    surface: Color(0xFF121B2E),
    surfaceElevated: Color(0xFF162238),
    darkOverlay: Color(0xFF08101C),
    border: Color(0xFF263A63),
    textPrimary: Color(0xFFEAF2FF),
    textSecondary: Color(0xFF9AA8C2),
    textMuted: Color(0xFF6F7D96),
    destructive: Color(0xFFFF9C9C),
    regulate: Color(0xFF6FD3C0),
    regulateSubtle: Color(0xFF0D2830),
    focus: Color(0xFFA89BFF),
    focusSubtle: Color(0xFF1A1535),
    momentum: Color(0xFFFF8F7A),
    momentumSubtle: Color(0xFF2D1510),
    journal: Color(0xFF85A8F5),
    journalSubtle: Color(0xFF101A35),
    reminders: Color(0xFFF5C877),
    remindersSubtle: Color(0xFF2B2110),
    anchors: Color(0xFF7EB6FF),
    anchorsSubtle: Color(0xFF10203A),
    mistBlue: Color(0xFF7EB6FF),
    onRegulate: Color(0xFF0B1220),
    onFocus: Color(0xFF0B1220),
    onMomentum: Color(0xFF0B1220),
    onJournal: Color(0xFF0B1220),
    onReminders: Color(0xFF0B1220),
    onAnchors: Color(0xFF0B1220),
    onLabour: Color(0xFF0B1220),
    regulateText: Color(0xFF6FD3C0),
    focusText: Color(0xFFA89BFF),
    momentumText: Color(0xFFFF8F7A),
    journalText: Color(0xFF85A8F5),
    remindersText: Color(0xFFF5C877),
    anchorsText: Color(0xFF7EB6FF),
    labour: Color(0xFFD4A8CF),
    labourSubtle: Color(0xFF261B2E),
    labourAccent: Color(0xFFE8B4C8),
    labourText: Color(0xFFE8B4C8),
    focusTrack: Color(0xFF3A3470),
  );

  static const light = ColorTokens(
    background: Color(0xFFF7FAFF),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFEEF4FF),
    darkOverlay: Color(0xFFDDE6F5),
    border: Color(0xFFDDE6F5),
    textPrimary: Color(0xFF162033),
    textSecondary: Color(0xFF4A5A78),
    textMuted: Color(0xFF6B778C),
    destructive: Color(0xFFB3261E),
    regulate: Color(0xFF3AAE9B),
    regulateSubtle: Color(0xFFE6F7F5),
    focus: Color(0xFF7D6DF2),
    focusSubtle: Color(0xFFEEE8FF),
    momentum: Color(0xFFF57D68),
    momentumSubtle: Color(0xFFFDECEA),
    journal: Color(0xFF5B82E8),
    journalSubtle: Color(0xFFEAEFFD),
    reminders: Color(0xFFD9A13B),
    remindersSubtle: Color(0xFFFBF3E0),
    anchors: Color(0xFF4F8DFF),
    anchorsSubtle: Color(0xFFE8F0FF),
    mistBlue: Color(0xFF4F8DFF),
    onRegulate: Color(0xFF0B1220),
    onFocus: Color(0xFF0B1220),
    onMomentum: Color(0xFF0B1220),
    onJournal: Color(0xFF0B1220),
    onReminders: Color(0xFF0B1220),
    onAnchors: Color(0xFF0B1220),
    onLabour: Color(0xFF0B1220),
    regulateText: Color(0xFF1C6F61),
    focusText: Color(0xFF5040C8),
    momentumText: Color(0xFFA63A28),
    journalText: Color(0xFF2F5BC8),
    remindersText: Color(0xFF7A530A),
    anchorsText: Color(0xFF2254B8),
    labour: Color(0xFFA678A0),
    labourSubtle: Color(0xFFF6EDF5),
    labourAccent: Color(0xFFC98BA8),
    labourText: Color(0xFF7E5079),
    focusTrack: Color(0xFFE6E1FD),
  );

  /// Ink for content drawn on top of an accent fill (P0-1 rule 1).
  /// Falls back to [onRegulate] for unknown colours.
  Color onFor(Color accent) {
    if (accent == regulate) return onRegulate;
    if (accent == focus) return onFocus;
    if (accent == momentum) return onMomentum;
    if (accent == journal) return onJournal;
    if (accent == reminders) return onReminders;
    if (accent == anchors) return onAnchors;
    if (accent == labour) return onLabour;
    return onRegulate;
  }

  /// Foreground (text/icon) version of an accent (P0-1 rule 2).
  /// Falls back to [textPrimary] for unknown colours.
  Color textFor(Color accent) {
    if (accent == regulate) return regulateText;
    if (accent == focus) return focusText;
    if (accent == momentum) return momentumText;
    if (accent == journal) return journalText;
    if (accent == reminders) return remindersText;
    if (accent == anchors) return anchorsText;
    if (accent == labour) return labourText;
    return textPrimary;
  }

  /// Width of the outline on paired action tiles.
  static const double tileBorderWidth = 1.0;

  /// Shared outline for sibling action tiles (for example the Journal
  /// "today" CTA and the "Past date" tile), so tiles that sit side by side
  /// never differ in border colour or weight.
  BorderSide tileBorderFor(Color accent) => BorderSide(
        color: accent.withValues(alpha: 0.45),
        width: tileBorderWidth,
      );

  @override
  ColorTokens copyWith({
    Color? background, Color? surface, Color? surfaceElevated,
    Color? darkOverlay, Color? border, Color? textPrimary,
    Color? textSecondary, Color? textMuted, Color? regulate,
    Color? destructive,
    Color? regulateSubtle, Color? focus, Color? focusSubtle,
    Color? momentum, Color? momentumSubtle,
    Color? journal, Color? journalSubtle,
    Color? reminders, Color? remindersSubtle, Color? anchors, Color? anchorsSubtle, Color? mistBlue,
    Color? onRegulate,
    Color? onFocus,
    Color? onMomentum,
    Color? onJournal,
    Color? onReminders,
    Color? onAnchors,
    Color? onLabour,
    Color? regulateText,
    Color? focusText,
    Color? momentumText,
    Color? journalText,
    Color? remindersText,
    Color? anchorsText,
    Color? labour,
    Color? labourSubtle,
    Color? labourAccent,
    Color? labourText,
    Color? focusTrack,
  }) {
    return ColorTokens(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      darkOverlay: darkOverlay ?? this.darkOverlay,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      destructive: destructive ?? this.destructive,
      regulate: regulate ?? this.regulate,
      regulateSubtle: regulateSubtle ?? this.regulateSubtle,
      focus: focus ?? this.focus,
      focusSubtle: focusSubtle ?? this.focusSubtle,
      momentum: momentum ?? this.momentum,
      momentumSubtle: momentumSubtle ?? this.momentumSubtle,
      journal: journal ?? this.journal,
      journalSubtle: journalSubtle ?? this.journalSubtle,
      reminders: reminders ?? this.reminders,
      remindersSubtle: remindersSubtle ?? this.remindersSubtle,
      anchors: anchors ?? this.anchors,
      anchorsSubtle: anchorsSubtle ?? this.anchorsSubtle,
      mistBlue: mistBlue ?? this.mistBlue,
      onRegulate: onRegulate ?? this.onRegulate,
      onFocus: onFocus ?? this.onFocus,
      onMomentum: onMomentum ?? this.onMomentum,
      onJournal: onJournal ?? this.onJournal,
      onReminders: onReminders ?? this.onReminders,
      onAnchors: onAnchors ?? this.onAnchors,
      onLabour: onLabour ?? this.onLabour,
      regulateText: regulateText ?? this.regulateText,
      focusText: focusText ?? this.focusText,
      momentumText: momentumText ?? this.momentumText,
      journalText: journalText ?? this.journalText,
      remindersText: remindersText ?? this.remindersText,
      anchorsText: anchorsText ?? this.anchorsText,
      labour: labour ?? this.labour,
      labourSubtle: labourSubtle ?? this.labourSubtle,
      labourAccent: labourAccent ?? this.labourAccent,
      labourText: labourText ?? this.labourText,
      focusTrack: focusTrack ?? this.focusTrack,
    );
  }

  @override
  ColorTokens lerp(ColorTokens? other, double t) {
    if (other == null) return this;
    return ColorTokens(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      darkOverlay: Color.lerp(darkOverlay, other.darkOverlay, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      destructive: Color.lerp(destructive, other.destructive, t)!,
      regulate: Color.lerp(regulate, other.regulate, t)!,
      regulateSubtle: Color.lerp(regulateSubtle, other.regulateSubtle, t)!,
      focus: Color.lerp(focus, other.focus, t)!,
      focusSubtle: Color.lerp(focusSubtle, other.focusSubtle, t)!,
      momentum: Color.lerp(momentum, other.momentum, t)!,
      momentumSubtle: Color.lerp(momentumSubtle, other.momentumSubtle, t)!,
      journal: Color.lerp(journal, other.journal, t)!,
      journalSubtle: Color.lerp(journalSubtle, other.journalSubtle, t)!,
      reminders: Color.lerp(reminders, other.reminders, t)!,
      remindersSubtle: Color.lerp(remindersSubtle, other.remindersSubtle, t)!,
      anchors: Color.lerp(anchors, other.anchors, t)!,
      anchorsSubtle: Color.lerp(anchorsSubtle, other.anchorsSubtle, t)!,
      mistBlue: Color.lerp(mistBlue, other.mistBlue, t)!,
      onRegulate: Color.lerp(onRegulate, other.onRegulate, t)!,
      onFocus: Color.lerp(onFocus, other.onFocus, t)!,
      onMomentum: Color.lerp(onMomentum, other.onMomentum, t)!,
      onJournal: Color.lerp(onJournal, other.onJournal, t)!,
      onReminders: Color.lerp(onReminders, other.onReminders, t)!,
      onAnchors: Color.lerp(onAnchors, other.onAnchors, t)!,
      onLabour: Color.lerp(onLabour, other.onLabour, t)!,
      regulateText: Color.lerp(regulateText, other.regulateText, t)!,
      focusText: Color.lerp(focusText, other.focusText, t)!,
      momentumText: Color.lerp(momentumText, other.momentumText, t)!,
      journalText: Color.lerp(journalText, other.journalText, t)!,
      remindersText: Color.lerp(remindersText, other.remindersText, t)!,
      anchorsText: Color.lerp(anchorsText, other.anchorsText, t)!,
      labour: Color.lerp(labour, other.labour, t)!,
      labourSubtle: Color.lerp(labourSubtle, other.labourSubtle, t)!,
      labourAccent: Color.lerp(labourAccent, other.labourAccent, t)!,
      labourText: Color.lerp(labourText, other.labourText, t)!,
      focusTrack: Color.lerp(focusTrack, other.focusTrack, t)!,
    );
  }
}

extension ColorTokensX on BuildContext {
  ColorTokens get colors => Theme.of(this).extension<ColorTokens>()!;
}
