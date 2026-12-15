import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../theme/color_tokens.dart';
import '../providers/theme_provider.dart';

class AppShell extends ConsumerWidget {
  final Widget child;

  const AppShell({super.key, required this.child});

  static const _tabs = [
    _Tab(
      label: 'Regulate',
      assetPath: 'assets/icons/nav/regulate.png',
      path: '/regulate',
    ),
    _Tab(
      label: 'Focus',
      assetPath: 'assets/icons/nav/focus.png',
      path: '/focus',
    ),
    _Tab(
      label: 'Momentum',
      assetPath: 'assets/icons/nav/momentum.png',
      path: '/momentum',
    ),
    _Tab(
      label: 'Reminders',
      icon: Icons.alarm_rounded,
      path: '/reminders',
    ),
    _Tab(
      label: 'Journal',
      assetPath: 'assets/icons/nav/journal.png',
      path: '/journal',
    ),
  ];

  static const _subRoutes = [
    '/regulate/sigh',
    '/regulate/box',
    '/regulate/grounding',
    '/regulate/labour',
    '/focus/session',
  ];

  int _indexFor(String loc) {
    if (loc.startsWith('/focus')) return 1;
    if (loc.startsWith('/momentum')) return 2;
    if (loc.startsWith('/reminders')) return 3;
    if (loc.startsWith('/journal')) return 4;
    return 0;
  }

  bool _showNav(String loc) =>
      !_subRoutes.any((r) => loc.startsWith(r));

  Color _activeColor(int index, ColorTokens c) {
    return [c.regulate, c.focus, c.momentum, c.reminders, c.journal][index];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loc = GoRouterState.of(context).uri.toString();
    final index = _indexFor(loc);
    final showNav = _showNav(loc);
    final c = context.colors;
    final activeColor = _activeColor(index, c);
    final isDark = ref.watch(themeModeProvider.notifier).isDark;

    return Stack(
      children: [
        Column(
          children: [
            Expanded(child: child),
            if (showNav)
              _NavBar(
                tabs: _tabs,
                activeIndex: index,
                activeColor: activeColor,
                colors: c,
                onTap: (path) => context.go(path),
              ),
          ],
        ),
        if (showNav && !loc.startsWith('/journal'))
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            right: 20,
            child: _ThemeToggle(isDark: isDark, onToggle: () {
              ref.read(themeModeProvider.notifier).toggle();
            }),
          ),
      ],
    );
  }
}

// ── Theme toggle ─────────────────────────────────────────────────────────────
//
// Dark mode  → shows the owl   (assets/icons/theme/dark_mode_owl.png)
// Light mode → shows the eagle (assets/icons/theme/light_mode_eagle.png)
//
// Tapping switches to the other mode.
class _ThemeToggle extends StatelessWidget {
  final bool isDark;
  final VoidCallback onToggle;

  const _ThemeToggle({required this.isDark, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final asset = isDark
        ? 'assets/icons/theme/dark_mode_owl.png'
        : 'assets/icons/theme/light_mode_eagle.png';

    return GestureDetector(
      onTap: onToggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: c.surface,
          shape: BoxShape.circle,
          border: Border.all(color: c.border),
        ),
        child: ClipOval(
          child: Image.asset(
            asset,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}

// ── Navigation bar ────────────────────────────────────────────────────────────
//
// Each tab uses a PNG icon from assets/icons/nav/.
// Selected tab: full opacity + tinted background pill.
// Unselected tab: 35% opacity so the icon colour doesn't compete.
class _NavBar extends StatelessWidget {
  final List<_Tab> tabs;
  final int activeIndex;
  final Color activeColor;
  final ColorTokens colors;
  final void Function(String) onTap;

  const _NavBar({
    required this.tabs,
    required this.activeIndex,
    required this.activeColor,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = colors;
    return Material(
      color: c.surface,
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.border, width: 0.5)),
        ),
        child: SafeArea(
          top: false,
          // Height follows the text scale (min 64dp) so large font sizes no
          // longer overflow the bar; label scaling is capped and each label
          // shrinks to fit its tab instead of wrapping.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.5,
            child: IntrinsicHeight(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: List.generate(
                    tabs.length,
                    (i) => Expanded(child: _item(tabs[i], i == activeIndex)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(_Tab tab, bool selected) {
    final c = colors;
    final labelColor = selected ? activeColor : c.textMuted;

    return InkWell(
      onTap: () => onTap(tab.path),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: selected
                    ? activeColor.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Opacity(
                opacity: selected ? 1.0 : 0.35,
                child: tab.assetPath != null
                    ? Image.asset(
                        tab.assetPath!,
                        width: 24,
                        height: 24,
                        fit: BoxFit.contain,
                      )
                    : Icon(
                        tab.icon,
                        size: 24,
                        color: selected ? activeColor : c.textSecondary,
                      ),
              ),
            ),
            const SizedBox(height: 2),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(
                color: labelColor,
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                letterSpacing: 0.2,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(tab.label, maxLines: 1, softWrap: false),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tab {
  final String label;

  /// Path to the nav icon PNG under assets/icons/nav/.
  /// Falls back to [icon] when null (no PNG asset yet).
  final String? assetPath;
  final IconData? icon;
  final String path;

  const _Tab({
    required this.label,
    this.assetPath,
    this.icon,
    required this.path,
  });
}
