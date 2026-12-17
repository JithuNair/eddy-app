import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'core/theme/app_theme.dart';
import 'core/router.dart';
import 'core/providers/theme_provider.dart';
import 'features/anchors/services/nfc_coordinator.dart';
import 'features/reminders/services/notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: Brightness.dark,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  await Hive.initFlutter();
  await Hive.openBox('habits');
  await Hive.openBox('reminders');

  try {
    await NotificationService.instance.init();
  } catch (_) {}

  // Firebase — Analytics + Crashlytics
  await Firebase.initializeApp();
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(true);

  runApp(const ProviderScope(child: EddyApp()));
}

final _animationsDisabled = StreamProvider<bool>((ref) =>
    const EventChannel('com.kami.eddy/motion')
        .receiveBroadcastStream()
        .cast<bool>());

class EddyApp extends ConsumerStatefulWidget {
  const EddyApp({super.key});

  @override
  ConsumerState<EddyApp> createState() => _EddyAppState();
}

class _EddyAppState extends ConsumerState<EddyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(nfcCoordinatorProvider).start();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(nfcCoordinatorProvider).onResumed();
    } else if (state == AppLifecycleState.paused) {
      ref.read(nfcCoordinatorProvider).onPaused();
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);

    final disabled = MediaQuery.disableAnimationsOf(context) ||
        (defaultTargetPlatform == TargetPlatform.android &&
            ref.watch(_animationsDisabled).asData?.value == true);
    return MaterialApp.router(
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      themeAnimationDuration: disabled ? Duration.zero : kThemeAnimationDuration,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: disabled),
        child: child!,
      ),
      title: 'Eddy',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: appRouter,
      debugShowCheckedModeBanner: false,
    );
  }
}
