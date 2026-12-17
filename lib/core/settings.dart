import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Préférences de l'application, persistées localement.
class Settings extends ChangeNotifier {
  SharedPreferences? _p;

  ThemeMode themeMode = ThemeMode.system;
  bool oled = false;
  double fontScale = 1.0;
  Locale locale = const Locale('fr');
  bool degrees = false;
  int digits = 10;
  bool exactResults = true;
  bool onboardingDone = false;
  bool haptics = true;
  Set<String> favorites = {};
  bool loaded = false;

  bool get fr => locale.languageCode == 'fr';
  String t(String fr, String en) => this.fr ? fr : en;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final p = _p!;
    final tm = p.getString('theme_mode');
    oled = tm == 'oled';
    themeMode = switch (tm) {
      'light' => ThemeMode.light,
      'dark' || 'oled' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    fontScale = p.getDouble('font_scale') ?? 1.0;
    final lc = p.getString('app_locale');
    if (lc != null) {
      locale = Locale(lc);
    } else {
      final sys = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
      locale = Locale(sys == 'en' ? 'en' : 'fr');
    }
    degrees = p.getBool('degrees') ?? false;
    digits = p.getInt('digits') ?? 10;
    exactResults = p.getBool('exact_results') ?? true;
    onboardingDone = p.getBool('onboarding_done') ?? false;
    haptics = p.getBool('haptics') ?? true;
    favorites = (p.getStringList('favorite_modules') ?? const []).toSet();
    loaded = true;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode m, {bool oledMode = false}) async {
    themeMode = m;
    oled = oledMode;
    notifyListeners();
    await _p?.setString('theme_mode', oledMode ? 'oled' : m.name);
  }

  Future<void> setFontScale(double v) async {
    fontScale = v.clamp(0.85, 1.4);
    notifyListeners();
    await _p?.setDouble('font_scale', fontScale);
  }

  Future<void> setLocale(Locale l) async {
    locale = l;
    notifyListeners();
    await _p?.setString('app_locale', l.languageCode);
  }

  Future<void> setDegrees(bool v) async {
    degrees = v;
    notifyListeners();
    await _p?.setBool('degrees', v);
  }

  Future<void> setDigits(int v) async {
    digits = v.clamp(4, 15);
    notifyListeners();
    await _p?.setInt('digits', digits);
  }

  Future<void> setExactResults(bool v) async {
    exactResults = v;
    notifyListeners();
    await _p?.setBool('exact_results', v);
  }

  Future<void> setHaptics(bool v) async {
    haptics = v;
    notifyListeners();
    await _p?.setBool('haptics', v);
  }

  Future<void> completeOnboarding() async {
    onboardingDone = true;
    notifyListeners();
    await _p?.setBool('onboarding_done', true);
  }

  Future<void> toggleFavorite(String route) async {
    if (!favorites.add(route)) favorites.remove(route);
    notifyListeners();
    await _p?.setStringList('favorite_modules', favorites.toList());
  }

  /// Stockage générique (état des modules : graphique, matrices…).
  String? getString(String k) => _p?.getString(k);
  Future<void> setString(String k, String v) async => _p?.setString(k, v);
}
