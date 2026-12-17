import 'package:flutter/material.dart';

import '../features/arithmetic/arithmetic_screen.dart';
import '../features/calculator/calculator_screen.dart';
import '../features/calculus/calculus_screen.dart';
import '../features/complex/complex_screen.dart';
import '../features/converter/converter_screen.dart';
import '../features/exercises/exercises_screen.dart';
import '../features/finance/finance_screen.dart';
import '../features/geometry/geometry_screen.dart';
import '../features/graph/graph_screen.dart';
import '../features/history/history_screen.dart';
import '../features/library/library_screen.dart';
import '../features/matrices/matrices_screen.dart';
import '../features/ocr/ocr_screen.dart';
import '../features/probability/probability_screen.dart';
import '../features/sequences/sequences_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/solver/solver_screen.dart';
import '../features/statistics/statistics_screen.dart';
import '../features/systems/systems_screen.dart';
import '../features/trigonometry/unit_circle_screen.dart';

enum ModuleGroup { essentials, algebra, analysis, data, tools }

class ModuleInfo {
  final String route;
  final String fr, en, descFr, descEn;
  final IconData icon;
  final ModuleGroup group;
  final WidgetBuilder builder;
  final String keywords;
  const ModuleInfo(this.route, this.fr, this.en, this.descFr, this.descEn, this.icon, this.group,
      this.builder, this.keywords);

  String title(bool french) => french ? fr : en;
  String desc(bool french) => french ? descFr : descEn;
}

String groupName(ModuleGroup g, bool fr) => switch (g) {
      ModuleGroup.essentials => fr ? 'Essentiels' : 'Essentials',
      ModuleGroup.algebra => fr ? 'Algèbre' : 'Algebra',
      ModuleGroup.analysis => fr ? 'Analyse' : 'Calculus',
      ModuleGroup.data => fr ? 'Données & probabilités' : 'Data & probability',
      ModuleGroup.tools => fr ? 'Outils' : 'Tools',
    };

class Routes {
  static const home = '/';
  static const calculator = '/calculator';
  static const graph = '/graph';
  static const solver = '/solver';
  static const systems = '/systems';
  static const calculus = '/calculus';
  static const matrices = '/matrices';
  static const complex = '/complex';
  static const statistics = '/statistics';
  static const probability = '/probability';
  static const converter = '/converter';
  static const arithmetic = '/arithmetic';
  static const sequences = '/sequences';
  static const geometry = '/geometry';
  static const unitCircle = '/unit-circle';
  static const exercises = '/exercises';
  static const library = '/library';
  static const finance = '/finance';
  static const ocr = '/ocr';
  static const history = '/history';
  static const settings = '/settings';
  // anciens noms de routes (liens et favoris des versions précédentes)
  static const legacy = {'/home': home, '/derivative': calculus};
}

final List<ModuleInfo> kModules = [
  ModuleInfo(Routes.calculator, 'Calculatrice', 'Calculator', 'Scientifique · fractions exactes · π, √',
      'Scientific · exact fractions · π, √', Icons.calculate_rounded, ModuleGroup.essentials,
      (_) => const CalculatorScreen(), 'calcul scientifique fraction racine puissance log calculator scientific'),
  ModuleInfo(Routes.graph, 'Grapheur', 'Graphing', 'Courbes, curseurs, inégalités, points clés',
      'Curves, sliders, inequalities, key points', Icons.show_chart_rounded, ModuleGroup.essentials,
      (_) => const GraphScreen(), 'graphique courbe fonction tracer plot graph polaire paramétrique implicite'),
  ModuleInfo(Routes.solver, 'Équations', 'Equations', 'Polynômes de degré n, équations quelconques',
      'Degree-n polynomials, any equation', Icons.functions_rounded, ModuleGroup.algebra,
      (_) => const SolverScreen(), 'équation solveur polynôme racine second degré discriminant solve'),
  ModuleInfo(Routes.systems, 'Systèmes & inéquations', 'Systems & inequalities',
      'Gauss exact, inéquations, lien au graphique', 'Exact Gauss, inequalities, graph link',
      Icons.account_tree_rounded, ModuleGroup.algebra, (_) => const SystemsScreen(),
      'système linéaire inéquation gauss pivot inequality'),
  ModuleInfo(Routes.matrices, 'Matrices', 'Matrices', 'Fractions exactes, FE/FER, inverse, valeurs propres',
      'Exact fractions, REF/RREF, inverse, eigenvalues', Icons.grid_on_rounded, ModuleGroup.algebra,
      (_) => const MatricesScreen(), 'matrice déterminant inverse rang échelonnée valeurs propres eigen matrix'),
  ModuleInfo(Routes.complex, 'Nombres complexes', 'Complex numbers', 'Formes algébrique, polaire, racines n-ièmes',
      'Algebraic, polar forms, n-th roots', Icons.blur_circular_rounded, ModuleGroup.algebra,
      (_) => const ComplexScreen(), 'complexe module argument exponentielle racine complex'),
  ModuleInfo(Routes.arithmetic, 'Arithmétique', 'Number theory', 'Premiers, PGCD/Bézout, bases, congruences',
      'Primes, GCD/Bézout, bases, congruences', Icons.tag_rounded, ModuleGroup.algebra,
      (_) => const ArithmeticScreen(), 'premier facteur pgcd ppcm bézout base binaire hexadécimal modulo prime gcd'),
  ModuleInfo(Routes.calculus, 'Dérivées & intégrales', 'Derivatives & integrals',
      'Calcul formel pas à pas, limites, étude', 'Step-by-step symbolic, limits, study',
      Icons.integration_instructions_rounded, ModuleGroup.analysis, (_) => const CalculusScreen(),
      'dérivée intégrale primitive limite étude fonction tangente derivative integral limit'),
  ModuleInfo(Routes.sequences, 'Suites', 'Sequences', 'Arithmétiques, géométriques, récurrentes',
      'Arithmetic, geometric, recursive', Icons.timeline_rounded, ModuleGroup.analysis,
      (_) => const SequencesScreen(), 'suite arithmétique géométrique récurrence somme sequence series'),
  ModuleInfo(Routes.unitCircle, 'Cercle trigonométrique', 'Unit circle', 'Angles remarquables interactifs',
      'Interactive special angles', Icons.radar_rounded, ModuleGroup.analysis,
      (_) => const UnitCircleScreen(), 'cercle trigonométrique sinus cosinus angle radian unit circle'),
  ModuleInfo(Routes.statistics, 'Statistiques', 'Statistics', 'Descriptives, classes, régressions, graphiques',
      'Descriptive, grouped, regressions, charts', Icons.bar_chart_rounded, ModuleGroup.data,
      (_) => const StatisticsScreen(), 'statistique moyenne médiane écart type quartile régression mayer statistics'),
  ModuleInfo(Routes.probability, 'Probabilités', 'Probability', '10 lois, calculs P(X ≤ k), quantiles',
      '10 distributions, P(X ≤ k), quantiles', Icons.casino_rounded, ModuleGroup.data,
      (_) => const ProbabilityScreen(), 'probabilité loi normale binomiale poisson student khi deux distribution'),
  ModuleInfo(Routes.finance, 'Finance', 'Finance', 'Intérêts, emprunts, épargne, TVA',
      'Interest, loans, savings, VAT', Icons.account_balance_rounded, ModuleGroup.data,
      (_) => const FinanceScreen(), 'finance intérêt composé emprunt mensualité épargne tva pourcentage loan'),
  ModuleInfo(Routes.converter, 'Convertisseur', 'Converter', 'Unités et devises (base FCFA)',
      'Units and currencies (XAF base)', Icons.swap_horiz_rounded, ModuleGroup.tools,
      (_) => const ConverterScreen(), 'conversion unité devise franc cfa euro dollar longueur masse converter'),
  ModuleInfo(Routes.geometry, 'Géométrie', 'Geometry', 'Aires, volumes, triangles, vecteurs',
      'Areas, volumes, triangles, vectors', Icons.change_history_rounded, ModuleGroup.tools,
      (_) => const GeometryScreen(), 'géométrie aire volume périmètre triangle pythagore vecteur geometry'),
  ModuleInfo(Routes.exercises, 'Exercices', 'Practice', 'Exercices générés avec correction',
      'Generated exercises with answers', Icons.school_rounded, ModuleGroup.tools,
      (_) => const ExercisesScreen(), 'exercice entraînement quiz practice'),
  ModuleInfo(Routes.library, 'Formulaire', 'Formulas', 'Formules et identités à copier',
      'Formulas and identities to copy', Icons.menu_book_rounded, ModuleGroup.tools,
      (_) => const LibraryScreen(), 'formule identité trigonométrie dérivée usuelle formula'),
  ModuleInfo(Routes.ocr, 'Scanner une formule', 'Scan a formula', 'Photo → expression (OCR)',
      'Photo → expression (OCR)', Icons.document_scanner_rounded, ModuleGroup.tools,
      (_) => const OcrScreen(), 'ocr photo scanner caméra reconnaissance scan camera'),
];

Map<String, WidgetBuilder> appRoutes() => {
      for (final m in kModules) m.route: m.builder,
      Routes.history: (_) => const HistoryScreen(),
      Routes.settings: (_) => const SettingsScreen(),
    };

/// Ouvre le grapheur avec des expressions.
void openInGraph(BuildContext context, List<String> exprs) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => GraphScreen(initial: exprs)));
}
