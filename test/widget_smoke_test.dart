import 'package:calc_for_all/core/history.dart';
import 'package:calc_for_all/core/modules.dart';
import 'package:calc_for_all/core/settings.dart';
import 'package:calc_for_all/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<(Settings, HistoryStore)> _stores() async {
  SharedPreferences.setMockInitialValues({'onboarding_done': true});
  final s = Settings(), h = HistoryStore();
  await s.load();
  await h.load();
  await s.completeOnboarding();
  await s.setLocale(const Locale('fr'));
  return (s, h);
}

void main() {
  testWidgets('accueil : recherche et grille de modules', (tester) async {
    final (s, h) = await _stores();
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(CalcForAllApp(settings: s, history: h));
    await tester.pumpAndSettle();
    expect(find.text('Calculatrice'), findsWidgets);
    await tester.enterText(find.byType(SearchBar), 'matrice');
    await tester.pumpAndSettle();
    expect(find.text('Matrices'), findsWidgets);
    expect(find.text('Probabilités'), findsNothing);
  });

  for (final (w, h0) in const [(900.0, 1800.0), (360.0, 780.0)]) {
    for (final mod in kModules) {
      testWidgets(
        'le module ${mod.fr} s\'ouvre sans erreur (${w.toInt()} px)',
        (tester) async {
          final (s, h) = await _stores();
          tester.view.physicalSize = Size(w, h0);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(CalcForAllApp(settings: s, history: h));
          await tester.pumpAndSettle();
          final nav = tester.state<NavigatorState>(
            find.byType(Navigator).first,
          );
          nav.pushNamed(mod.route);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
          expect(tester.takeException(), isNull);
          expect(find.byType(Scaffold), findsWidgets);
        // l'exemple calculé à l'ouverture ne pollue pas l'historique
        expect(h.items, isEmpty);
        },
      );
    }
  }

  testWidgets('calculatrice : saisie et résultat exact', (tester) async {
    final (s, h) = await _stores();
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(CalcForAllApp(settings: s, history: h));
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .pushNamed(Routes.calculator, arguments: '1/3 + 1/4');
    await tester.pumpAndSettle();
    expect(find.textContaining('7/12'), findsWidgets);
  });
}
