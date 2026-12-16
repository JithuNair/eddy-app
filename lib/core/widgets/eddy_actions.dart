import 'package:flutter/material.dart';
import '../theme/color_tokens.dart';

class EddyExtendedFab extends StatelessWidget {
  final String label;
  final Color accent;
  final VoidCallback onPressed;
  const EddyExtendedFab(
      {super.key,
      required this.label,
      required this.accent,
      required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelLarge!.copyWith(
        fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0.1);
    final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context))
      ..layout();
    // Leave space for the icon, gap, padding and scaffold margins.
    final compact = painter.width + 100 > MediaQuery.sizeOf(context).width;
    painter.dispose();
    return Theme(
        data: theme.copyWith(
            floatingActionButtonTheme: theme.floatingActionButtonTheme.copyWith(
                extendedSizeConstraints:
                    const BoxConstraints(minWidth: 48, minHeight: 52))),
        child: FloatingActionButton.extended(
            tooltip: label,
            backgroundColor: accent,
            foregroundColor: context.colors.onFor(accent),
            shape: const StadiumBorder(),
            elevation: 0,
            highlightElevation: 0,
            extendedPadding:
                const EdgeInsetsDirectional.only(start: 18, end: 22),
            extendedIconLabelSpacing: 8,
            extendedTextStyle: style,
            icon: const Icon(Icons.add_rounded, size: 20),
            label: Text(compact ? label.split(' ').first : label,
                semanticsLabel: label, maxLines: 1),
            onPressed: onPressed));
  }
}

class EddyEmptyState extends StatelessWidget {
  final String section, title, hint;
  const EddyEmptyState(
      {super.key,
      required this.section,
      required this.title,
      required this.hint});
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/illustrations/${section}_empty_state.png',
                  width: 220, height: 165, excludeFromSemantics: true),
              const SizedBox(height: 16),
              Text(title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary)),
              const SizedBox(height: 8),
              Text(hint,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: c.textSecondary))
            ])));
  }
}
