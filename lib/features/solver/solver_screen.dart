import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/history.dart';
import '../../core/modules.dart';
import '../../core/settings.dart';
import '../../math/ast.dart';
import '../../math/printer.dart';
import '../../math/solver.dart';
import '../../widgets/common.dart';

/// Résolution d'équations : saisie libre (polynômes exacts, équations
/// transcendantes, solutions générales trigonométriques) ou coefficients.
class SolverScreen extends StatefulWidget {
  /// Équation pré-remplie (ex. depuis l'OCR) ; résolue à l'ouverture.
  final String? initial;
  const SolverScreen({super.key, this.initial});

  @override
  State<SolverScreen> createState() => _SolverScreenState();
}

class _SolverScreenState extends State<SolverScreen> {
  /// Calcul de l'exemple à l'ouverture (sans l'ajouter à l'historique).
  bool _auto = false;

  final _eq = TextEditingController(text: 'x^2 - 5x + 6 = 0');
  int _degree = 3;
  List<TextEditingController> _coef = [];
  int _mode = 0;
  EquationSolution? _sol;
  PolySolution? _poly;
  MathError? _err;
  String? _errExtra;

  @override
  void initState() {
    super.initState();
    _setDegree(3, initial: const ['1', '-6', '11', '-6']);
    final init = widget.initial;
    final fromOcr = init != null && init.trim().isNotEmpty;
    if (fromOcr) _eq.text = init.contains('=') ? init : '$init = 0';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _auto = !fromOcr;
      _solveEquation();
      _auto = false;
    });
  }

  void _setDegree(int d, {List<String>? initial}) {
    final old = _coef.map((c) => c.text).toList();
    for (final c in _coef) {
      c.dispose();
    }
    _degree = d;
    _coef = List.generate(d + 1, (i) {
      final v = initial != null && i < initial.length ? initial[i] : (i < old.length ? old[i] : '0');
      return TextEditingController(text: v);
    });
  }

  @override
  void dispose() {
    _eq.dispose();
    for (final c in _coef) {
      c.dispose();
    }
    super.dispose();
  }

  void _solveEquation() {
    final s = context.read<Settings>();
    setState(() {
      _err = null;
      _errExtra = null;
      _poly = null;
      try {
        _sol = solveEquation(_eq.text, french: s.fr, degrees: s.degrees);
        final shown = _sol!.allReals
            ? 'ℝ'
            : (_sol!.general ?? (_sol!.display.isEmpty ? '∅' : _sol!.display.join(' ; ')));
        if (!_auto) context.read<HistoryStore>().add('solver', _eq.text, shown);
      } on MathError catch (e) {
        _sol = null;
        _err = e;
      } catch (e) {
        _sol = null;
        _err = const MathError('Équation invalide', 'Invalid equation');
      }
    });
  }

  void _solveCoefficients() {
    final fr = context.read<Settings>().fr;
    setState(() {
      _err = null;
      _errExtra = null;
      _sol = null;
      final cs = <double>[];
      for (var i = 0; i < _coef.length; i++) {
        final v = readNumber(_coef[i].text);
        if (v == null) {
          _err = const MathError('Coefficient invalide', 'Invalid coefficient');
          _errExtra = fr
              ? 'Vérifiez le coefficient de x^${_degree - i} (nombre, fraction 1/3 ou √2 acceptés).'
              : 'Check the coefficient of x^${_degree - i} (numbers, fractions 1/3 or √2 accepted).';
          _poly = null;
          return;
        }
        cs.add(v);
      }
      if (cs.first == 0) {
        _err = const MathError('Le coefficient dominant est nul', 'Leading coefficient is zero');
        _errExtra = fr ? 'Réduisez le degré ou saisissez un coefficient non nul pour x^$_degree.' : 'Lower the degree or enter a non-zero x^$_degree coefficient.';
        _poly = null;
        return;
      }
      _poly = solvePolynomial(cs.reversed.toList(), french: fr);
      context.read<HistoryStore>().add('solver', polyToString(cs.reversed.toList()), _poly!.roots.map((r) => r.exact).join(' ; '));
    });
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    return ModuleScaffold(
      title: fr ? 'Équations' : 'Equations',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<int>(
            segments: [
              ButtonSegment(value: 0, label: Text(fr ? 'Équation libre' : 'Any equation'), icon: const Icon(Icons.edit_outlined)),
              ButtonSegment(value: 1, label: Text(fr ? 'Polynôme degré n' : 'Degree-n polynomial'), icon: const Icon(Icons.functions)),
            ],
            selected: {_mode},
            onSelectionChanged: (v) => setState(() {
              _mode = v.first;
              _err = null;
            }),
          ),
          const SizedBox(height: 12),
          if (_mode == 0) _equationInput(fr) else _coefInput(fr),
          if (_err != null) ErrorNote(_err!.message(fr), hint: _errExtra ?? (fr ? 'Exemple : 2x^2 + 3x - 5 = 0, sin(x) = 1/2, e^x = 3x.' : 'Example: 2x^2 + 3x - 5 = 0, sin(x) = 1/2, e^x = 3x.')),
          if (_sol != null) _equationResult(fr),
          if (_poly != null) _polyResult(_poly!, fr),
        ],
      ),
    );
  }

  Widget _equationInput(bool fr) {
    return SectionCard(
      title: fr ? 'Équation en x' : 'Equation in x',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _eq,
            style: const TextStyle(fontSize: 20),
            decoration: InputDecoration(
              hintText: 'x^3 - 6x^2 + 11x - 6 = 0',
              suffixIcon: IconButton(
                tooltip: fr ? 'Effacer' : 'Clear',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => _eq.clear(),
              ),
            ),
            onSubmitted: (_) => _solveEquation(),
          ),
          const SizedBox(height: 12),
          ExampleChips(
            examples: const ['x^2 - 5x + 6 = 0', 'x^2 + x + 1 = 0', 'x^4 - 5x^2 + 4 = 0', '2x^3 - 3x^2 - 11x + 6 = 0', 'sin(x) = 1/2', 'e^x = 3x', 'ln(x) = 2', '|2x - 1| = 3'],
            onPick: (e) {
              _eq.text = e;
              _solveEquation();
            },
          ),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _solveEquation, icon: const Icon(Icons.check_rounded), label: Text(fr ? 'Résoudre' : 'Solve')),
        ],
      ),
    );
  }

  Widget _coefInput(bool fr) {
    return SectionCard(
      title: fr ? 'Coefficients' : 'Coefficients',
      trailing: DropdownButton<int>(
        value: _degree,
        items: [for (var d = 1; d <= 10; d++) DropdownMenuItem(value: d, child: Text('${fr ? 'Degré' : 'Degree'} $d'))],
        onChanged: (d) => setState(() => _setDegree(d!)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldGrid(
            minItemWidth: 110,
            children: [
              for (var i = 0; i <= _degree; i++)
                NumField(
                  label: _degree - i == 0 ? 'a₀' : '${'a${subscript('${_degree - i}')}'} (x${_degree - i == 1 ? '' : superscript('${_degree - i}')})',
                  controller: _coef[i],
                  onSubmitted: _solveCoefficients,
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _solveCoefficients, icon: const Icon(Icons.check_rounded), label: Text(fr ? 'Résoudre' : 'Solve')),
        ],
      ),
    );
  }

  Widget _equationResult(bool fr) {
    final s = _sol!;
    final theme = Theme.of(context);
    String? fExpr;
    try {
      final (l, r) = parseEquation(_eq.text);
      fExpr = toInput(sub(l, r));
    } catch (_) {}
    return SectionCard(
      title: fr ? 'Solutions' : 'Solutions',
      trailing: fExpr == null
          ? null
          : TextButton.icon(
              onPressed: () {
                final parts = _eq.text.split('=');
                openInGraph(context, parts.length == 2 ? ['y = ${parts[0]}', 'y = ${parts[1]}'] : ['y = $fExpr']);
              },
              icon: const Icon(Icons.show_chart_rounded),
              label: Text(fr ? 'Graphique' : 'Graph'),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.allReals)
            Text(fr ? 'Tout réel est solution : S = ℝ' : 'Every real number is a solution: S = ℝ', style: theme.textTheme.titleLarge)
          else if (s.general != null) ...[
            Text(fr ? 'Solution générale' : 'General solution', style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(child: SelectableText(s.general!, style: theme.textTheme.titleMedium)),
              CopyButton(text: s.general!),
            ]),
            const SizedBox(height: 8),
          ],
          if (!s.allReals && s.display.isEmpty && s.general == null)
            Text(fr ? 'Aucune solution réelle trouvée : S = ∅' : 'No real solution found: S = ∅', style: theme.textTheme.titleMedium),
          if (s.polynomial != null) ..._rootList(s.polynomial!, fr) else
            for (final d in s.display) Row(children: [Expanded(child: SelectableText(d, style: theme.textTheme.titleMedium)), CopyButton(text: d)]),
          const SizedBox(height: 8),
          StepsView(s.steps),
        ],
      ),
    );
  }

  List<Widget> _rootList(PolySolution p, bool fr) {
    final theme = Theme.of(context);
    final real = p.roots.where((r) => r.isReal).toList();
    final cplx = p.roots.where((r) => !r.isReal).toList();
    return [
      if (real.isNotEmpty) Text(fr ? 'Racines réelles' : 'Real roots', style: theme.textTheme.bodySmall),
      for (final r in real)
        ResultRow(
          label: 'x${real.length > 1 ? subscript('${real.indexOf(r) + 1}') : ''}',
          value: r.exact + (r.multiplicity > 1 ? (fr ? '  (multiplicité ${r.multiplicity})' : '  (multiplicity ${r.multiplicity})') : '') +
              (r.exact != formatNumber(r.value.re) ? '  ≈ ${formatNumber(r.value.re, digits: 8)}' : ''),
          emphasize: true,
        ),
      if (cplx.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(fr ? 'Racines complexes (dans ℂ)' : 'Complex roots (in ℂ)', style: theme.textTheme.bodySmall),
        for (final r in cplx) ResultRow(label: 'z', value: r.exact),
      ],
      if (real.isEmpty && cplx.isEmpty) Text(fr ? 'Aucune racine' : 'No root'),
    ];
  }

  Widget _polyResult(PolySolution p, bool fr) {
    final poly = polyToString(p.coeffs);
    return SectionCard(
      title: 'P(x) = $poly',
      trailing: IconButton(
        tooltip: fr ? 'Voir sur le graphique' : 'Show on graph',
        icon: const Icon(Icons.show_chart_rounded),
        onPressed: () => openInGraph(context, ['y = ${poly.replaceAll('−', '-').replaceAllMapped(RegExp('[⁰¹²³⁴⁵⁶⁷⁸⁹]+'), (m) => '^${_unsup(m[0]!)}')}']),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._rootList(p, fr),
          if (p.roots.isNotEmpty) ...[
            const SizedBox(height: 8),
            ResultRow(label: fr ? 'Forme factorisée' : 'Factored form', value: _factored(p)),
          ],
          StepsView(p.steps),
        ],
      ),
    );
  }

  String _unsup(String s) {
    const d = '⁰¹²³⁴⁵⁶⁷⁸⁹';
    return s.split('').map((c) => d.indexOf(c).toString()).join();
  }

  String _factored(PolySolution p) {
    final a = p.coeffs.last;
    final parts = <String>[];
    for (final r in p.roots) {
      String f;
      if (r.isReal) {
        final v = r.value.re;
        if (v == 0) {
          f = 'x';
        } else {
          f = v < 0 ? '(x + ${exactForm(-v)})' : '(x − ${exactForm(v)})';
        }
      } else {
        f = '(x − (${r.exact}))';
      }
      if (r.multiplicity > 1) f = '$f${superscript('${r.multiplicity}')}';
      parts.add(f);
    }
    final lead = a == 1 ? '' : (a == -1 ? '−' : exactForm(a));
    return '$lead${parts.join('')}';
  }
}
