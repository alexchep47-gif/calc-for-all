import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:provider/provider.dart';

import 'core/history.dart';
import 'core/modules.dart';
import 'core/settings.dart';
import 'core/theme.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) setUrlStrategy(const HashUrlStrategy());
  final settings = Settings();
  final history = HistoryStore();
  await Future.wait([settings.load(), history.load()]);
  runApp(CalcForAllApp(settings: settings, history: history));
}

class CalcForAllApp extends StatelessWidget {
  final Settings settings;
  final HistoryStore history;
  const CalcForAllApp({super.key, required this.settings, required this.history});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: history),
      ],
      child: Consumer<Settings>(
        builder: (context, s, _) {
          final routes = appRoutes();
          return MaterialApp(
            title: 'Calc for all',
            debugShowCheckedModeBanner: false,
            locale: s.locale,
            supportedLocales: const [Locale('fr'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light(),
            darkTheme: s.oled ? AppTheme.oled() : AppTheme.dark(),
            themeMode: s.oled ? ThemeMode.dark : s.themeMode,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(
                    s.fontScale * MediaQuery.textScalerOf(context).scale(1).clamp(0.8, 2.0)),
              ),
              child: child ?? const SizedBox.shrink(),
            ),
            home: const HomeScreen(),
            onGenerateRoute: (rs) {
              var name = rs.name ?? Routes.home;
              name = Routes.legacy[name] ?? name;
              if (name == Routes.home) return MaterialPageRoute(builder: (_) => const HomeScreen(), settings: rs);
              final b = routes[name];
              if (b == null) return MaterialPageRoute(builder: (_) => const HomeScreen(), settings: rs);
              return MaterialPageRoute(builder: b, settings: rs);
            },
          );
        },
      ),
    );
  }
}
