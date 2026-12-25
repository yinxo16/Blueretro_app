import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/blueretro_provider.dart';
import 'providers/locale_provider.dart';
import 'screens/home_screen.dart';
import 'services/firmware_download_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HiZBlueApp());
}

class HiZBlueApp extends StatelessWidget {
  const HiZBlueApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF2979FF),
      brightness: Brightness.dark,
      surface: const Color(0xFF10141D),
    );

    return MultiProvider(
      providers: [
        ChangeNotifierProvider<LocaleProvider>(
          create: (_) => LocaleProvider(),
        ),
        ChangeNotifierProvider<FirmwareDownloadService>(
          create: (_) => FirmwareDownloadService()..syncFirmwares(),
        ),
        ChangeNotifierProvider<BlueRetroProvider>(
          create: (_) => BlueRetroProvider(),
        ),
      ],
      child: Consumer<LocaleProvider>(
        builder: (context, localeProvider, _) {
          return MaterialApp(
            title: 'HiZBlue',
            debugShowCheckedModeBanner: false,
            themeMode: ThemeMode.dark,
            theme: ThemeData(
              useMaterial3: true,
              colorScheme: colorScheme,
              scaffoldBackgroundColor: const Color(0xFF0C1018),
              cardTheme: CardThemeData(
                color: const Color(0xFF161C29),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
              ),
              appBarTheme: const AppBarTheme(
                backgroundColor: Color(0xFF0C1018),
                surfaceTintColor: Colors.transparent,
                elevation: 0,
              ),
            ),
            home: const HomeScreen(),
          );
        },
      ),
    );
  }
}
