import 'package:flutter/material.dart';
import '../theme/color_tokens.dart';
import 'eddy_swirl_logo.dart';
import 'eddy_theme_toggle.dart';

/// Section header used on every main screen (Regulate / Focus / Momentum).
///
/// Structure:
///   EddyBrandMark  (swirl logo + "eddy" wordmark)   [actions] [theme toggle]
///   ──────────────
///   [title]        (displayLarge)
///   [subtitle]     (bodyLarge, textMuted)   — optional
///
/// The theme toggle lives in the header (not as a shell overlay), so it
/// scrolls with the content and sits under modal scrims. [actions] go before
/// it; the trailing group wraps onto a second line at large text sizes
/// instead of overflowing.
class EddyHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Color accentColor;
  final EdgeInsetsGeometry padding;

  /// Extra trailing controls shown before the theme toggle.
  final List<Widget> actions;

  /// Drill-in screens hide the toggle (it belongs to the main tabs).
  final bool showThemeToggle;

  const EddyHeader({
    super.key,
    required this.title,
    required this.accentColor,
    this.subtitle,
    this.actions = const [],
    this.showThemeToggle = true,
    this.padding = const EdgeInsets.fromLTRB(24, 36, 24, 0),
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Brand mark: founder-approved PNG logo + "eddy" wordmark
              EddyBrandMark(accentColor: accentColor, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...actions,
                    if (showThemeToggle) const EddyThemeToggle(),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          // Screen title
          Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.displayLarge),
          ),

          // Optional subtitle / section tagline
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              style: Theme.of(context)
                  .textTheme
                  .bodyLarge
                  ?.copyWith(color: c.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}
