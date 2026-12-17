import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'motion/reduce_motion.dart';
import '../features/regulate/screens/regulate_screen.dart';
import '../features/regulate/screens/physiological_sigh_screen.dart';
import '../features/regulate/screens/box_breathing_screen.dart';
import '../features/regulate/screens/grounding_screen.dart';
import '../features/regulate/screens/labour_breathing_screen.dart';
import '../features/reminders/screens/reminders_screen.dart';
import '../features/focus/screens/focus_screen.dart';
import '../features/focus/screens/focus_timer_screen.dart';
import '../features/momentum/screens/momentum_screen.dart';
import '../features/momentum/screens/momentum_tracker_screen.dart';
import '../features/journal/screens/journal_screen.dart';
import '../features/journal/screens/journal_day_screen.dart';
import '../features/journal/screens/journal_entry_screen.dart';
import '../features/journal/screens/journal_view_screen.dart';
import '../features/anchors/screens/anchors_screen.dart';
import 'widgets/app_shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/regulate',
  routes: [
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: [
        GoRoute(
          path: '/regulate',
          pageBuilder: (context, state) => _fade(const RegulateScreen()),
          routes: [
            GoRoute(
              path: 'sigh',
              pageBuilder: (context, state) =>
                  _slide(const PhysiologicalSighScreen()),
            ),
            GoRoute(
              path: 'box',
              pageBuilder: (context, state) =>
                  _slide(const BoxBreathingScreen()),
            ),
            GoRoute(
              path: 'grounding',
              pageBuilder: (context, state) =>
                  _slide(const GroundingScreen()),
            ),
            GoRoute(
              path: 'labour',
              pageBuilder: (context, state) =>
                  _slide(const LabourBreathingScreen()),
            ),
          ],
        ),
        GoRoute(
          path: '/focus',
          pageBuilder: (context, state) => _fade(const FocusScreen()),
          routes: [
            GoRoute(
              path: 'session',
              pageBuilder: (context, state) =>
                  _slide(const FocusTimerScreen()),
            ),
          ],
        ),
        GoRoute(
          path: '/momentum',
          pageBuilder: (context, state) => _fade(const MomentumScreen()),
          routes: [
            GoRoute(
              path: 'tracker',
              pageBuilder: (context, state) =>
                  _slide(const MomentumTrackerScreen()),
            ),
          ],
        ),
        GoRoute(
          path: '/reminders',
          pageBuilder: (context, state) => _fade(const RemindersScreen()),
        ),
        GoRoute(
          path: '/journal',
          pageBuilder: (context, state) => _fade(const JournalScreen()),
        ),
        GoRoute(
          path: '/anchors',
          pageBuilder: (context, state) => _fade(const AnchorsScreen()),
        ),
      ],
    ),
    // Journal sub-routes (outside shell so they are full-screen)
    GoRoute(
      path: '/journal/day/:dateKey',
      pageBuilder: (context, state) => _slide(
          JournalDayScreen(dateKey: state.pathParameters['dateKey']!)),
    ),
    GoRoute(
      path: '/journal/entry/:entryId',
      pageBuilder: (context, state) => _slide(
          JournalEntryScreen(entryId: state.pathParameters['entryId']!)),
    ),
    GoRoute(
      path: '/journal/view/:entryId',
      pageBuilder: (context, state) => _slide(
          JournalViewScreen(entryId: state.pathParameters['entryId']!)),
    ),
  ],
);

CustomTransitionPage<void> _fade(Widget child) {
  return CustomTransitionPage(
    child: child,
    transitionsBuilder: (context, animation, _, child) =>
        reduceMotionOf(context)
            ? child
            : FadeTransition(opacity: animation, child: child),
    transitionDuration: const Duration(milliseconds: 180),
  );
}

CustomTransitionPage<void> _slide(Widget child) {
  return CustomTransitionPage(
    child: child,
    transitionsBuilder: (context, animation, _, child) => SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 0.04),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
      child: FadeTransition(opacity: animation, child: child),
    ),
    transitionDuration: const Duration(milliseconds: 280),
  );
}
