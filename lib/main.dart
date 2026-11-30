import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:taref_gps/features/land_map/services/map_tile_cache.dart';

import 'features/land_map/ui/splash_page.dart';
import 'features/workspaces/workspace_context.dart';
import 'core/localization/app_localizations.dart';
import 'core/localization/locale_provider.dart';
import 'features/notifications/services/push_notification_service.dart';
import 'features/notifications/ui/notifications_page.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  await Hive.initFlutter();
  await Hive.openBox('landbox');
  await Hive.openBox('notification_preferences');
  try {
    await Firebase.initializeApp();
    await PushNotificationService.instance.initialize();
  } catch (error) {
    debugPrint('Firebase notifications are unavailable: $error');
  }
  WorkspaceContext.restore();
  await MapTileCache.init();
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    return MaterialApp(
      navigatorKey: notificationsNavigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Land Mapper',
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider),
      home: const SplashPage(),
      routes: {'/notifications': (_) => const NotificationsPage()},
    );
  }
}
