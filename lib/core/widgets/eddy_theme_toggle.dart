import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/theme_provider.dart';
import '../theme/color_tokens.dart';

/// Light/dark switch shown in each main screen's header.
///
/// A labelled pill (owl + "Dark", eagle + "Light") rather than a bare
/// round image, so it reads as a control and not as an avatar. It is at
/// least 48dp tall, scrolls with the header, and sits under modal scrims
/// like any other page content (it used to float above them from the shell).
class EddyThemeToggle extends ConsumerWidget {
  const EddyThemeToggle({super.key});

  static const toggleKey = ValueKey('eddy-theme-toggle');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The live theme, so the label never lags behind what is on screen.
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = context.colors;
    final asset = isDark
        ? 'assets/icons/theme/dark_mode_owl.png'
        : 'assets/icons/theme/light_mode_eagle.png';
    final label = isDark ? 'Dark' : 'Light';
    final action = isDark ? 'Switch to light mode' : 'Switch to dark mode';
    void toggle() => ref.read(themeModeProvider.notifier).toggle();

    return Semantics(
      button: true,
      label: 'Theme: $label',
      hint: action,
      // excludeSemantics drops the InkWell's action, so re-expose the tap.
      onTap: toggle,
      excludeSemantics: true,
      child: Tooltip(
        message: action,
        excludeFromSemantics: true,
        child: Material(
          key: toggleKey,
          color: c.surface,
          shape: StadiumBorder(side: BorderSide(color: c.border)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: toggle,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 14, 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(asset,
                        width: 28, height: 28, fit: BoxFit.contain),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
