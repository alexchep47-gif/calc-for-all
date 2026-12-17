import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/history.dart';
import '../../core/settings.dart';
import '../../widgets/common.dart';
import '../onboarding/onboarding.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final fr = s.fr;
    final theme = Theme.of(context);
    String themeValue = s.oled ? 'oled' : s.themeMode.name;
    return ModuleScaffold(
      title: fr ? 'Réglages' : 'Settings',
      maxWidth: 720,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: fr ? 'Apparence' : 'Appearance',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(fr ? 'Thème' : 'Theme', style: theme.textTheme.bodySmall),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'system', label: Text(fr ? 'Auto' : 'Auto'), icon: const Icon(Icons.brightness_auto_outlined)),
                    ButtonSegment(value: 'light', label: Text(fr ? 'Clair' : 'Light'), icon: const Icon(Icons.light_mode_outlined)),
                    ButtonSegment(value: 'dark', label: Text(fr ? 'Sombre' : 'Dark'), icon: const Icon(Icons.dark_mode_outlined)),
                    const ButtonSegment(value: 'oled', label: Text('OLED'), icon: Icon(Icons.contrast_rounded)),
                  ],
                  selected: {themeValue},
                  onSelectionChanged: (v) {
                    final t = v.first;
                    if (t == 'oled') {
                      s.setThemeMode(ThemeMode.dark, oledMode: true);
                    } else {
                      s.setThemeMode(ThemeMode.values.byName(t));
                    }
                  },
                ),
                const SizedBox(height: 16),
                Text('${fr ? 'Taille du texte' : 'Text size'} : ${(s.fontScale * 100).round()} %',
                    style: theme.textTheme.bodySmall),
                Slider(
                  value: s.fontScale,
                  min: 0.85,
                  max: 1.4,
                  divisions: 11,
                  label: '${(s.fontScale * 100).round()} %',
                  onChanged: s.setFontScale,
                ),
                const SizedBox(height: 8),
                Text(fr ? 'Langue' : 'Language', style: theme.textTheme.bodySmall),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'fr', label: Text('Français')),
                    ButtonSegment(value: 'en', label: Text('English')),
                  ],
                  selected: {s.locale.languageCode},
                  onSelectionChanged: (v) => s.setLocale(Locale(v.first)),
                ),
              ],
            ),
          ),
          SectionCard(
            title: fr ? 'Calcul' : 'Calculation',
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(fr ? 'Angles en degrés' : 'Angles in degrees'),
                  subtitle: Text(fr ? 'Sinon en radians' : 'Otherwise radians'),
                  value: s.degrees,
                  onChanged: s.setDegrees,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(fr ? 'Résultats exacts par défaut' : 'Exact results by default'),
                  subtitle: Text(fr ? 'Fractions, racines et π plutôt que décimaux' : 'Fractions, roots and π instead of decimals'),
                  value: s.exactResults,
                  onChanged: s.setExactResults,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(fr ? 'Chiffres significatifs' : 'Significant digits'),
                  subtitle: Slider(
                    value: s.digits.toDouble(),
                    min: 4,
                    max: 15,
                    divisions: 11,
                    label: '${s.digits}',
                    onChanged: (v) => s.setDigits(v.round()),
                  ),
                  trailing: Text('${s.digits}', style: theme.textTheme.titleMedium),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(fr ? 'Retour haptique' : 'Haptic feedback'),
                  value: s.haptics,
                  onChanged: s.setHaptics,
                ),
              ],
            ),
          ),
          SectionCard(
            title: fr ? 'Données' : 'Data',
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.delete_sweep_outlined),
                  title: Text(fr ? 'Effacer l\'historique' : 'Clear history'),
                  onTap: () async {
                    final ok = await confirmDialog(context,
                        title: fr ? 'Effacer l\'historique ?' : 'Clear history?',
                        message: fr ? 'Cette action est définitive.' : 'This cannot be undone.',
                        confirm: fr ? 'Effacer' : 'Clear');
                    if (ok && context.mounted) await context.read<HistoryStore>().clear();
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.slideshow_outlined),
                  title: Text(fr ? 'Revoir la présentation' : 'Show the introduction again'),
                  onTap: () => showOnboarding(context),
                ),
              ],
            ),
          ),
          SectionCard(
            title: fr ? 'À propos' : 'About',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Calc for all 4.0.0', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  fr
                      ? 'Fonctionne hors ligne. Aucune donnée personnelle n\'est envoyée : historique et réglages restent sur l\'appareil. '
                          'Moteurs : analyseur et calcul formel maison, fractions exactes (rational), algèbre linéaire et fonctions spéciales (data), rendu TeX (flutter_math_fork).'
                      : 'Works offline. No personal data is sent: history and settings stay on the device. '
                          'Engines: in-house parser and CAS, exact fractions (rational), linear algebra and special functions (data), TeX rendering (flutter_math_fork).',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => showLicensePage(context: context, applicationName: 'Calc for all', applicationVersion: '4.0.0'),
                  icon: const Icon(Icons.description_outlined),
                  label: Text(fr ? 'Licences open source' : 'Open-source licenses'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
