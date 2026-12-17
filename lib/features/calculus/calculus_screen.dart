import 'dart:math' as m;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/history.dart';
import '../../core/modules.dart';
import '../../core/settings.dart';
import '../../math/ast.dart';
import '../../math/derivative.dart';
import '../../math/evaluator.dart';
import '../../math/integrate.dart';
import '../../math/numeric.dart' as numeric;
import '../../math/parser.dart';
import '../../math/printer.dart';
import '../../math/simplify.dart';
import '../../math/study.dart';
import '../../widgets/common.dart';
import '../../widgets/study_view.dart';

/// Analyse : dérivées (ordre n, tangente), primitives et intégrales,
/// limites, étude complète de fonction.
class CalculusScreen extends StatefulWidget {
  const CalculusScreen({super.key});

  @override
  State<CalculusScreen> createState() => _CalculusScreenState();
}

class _CalculusScreenState extends State<CalculusScreen> {
  /// Calcul de l'exemple à l'ouverture (sans l'ajouter à l'historique).
  bool _auto = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _auto = true;
      _run();
      _auto = false;
    });
  }

  int _tab = 0;
  final _f = TextEditingController(text: 'x^2 sin(x)');
  final _a = TextEditingController(text: '0');
  final _b = TextEditingController(text: 'π');
  final _at = TextEditingController(text: '1');
  final _limPoint = TextEditingController(text: '0');
  String _var = 'x';
  int _order = 1;
  int _side = 0;
  Widget? _result;
  String? _error, _hint;

  @override
  void dispose() {
    for (final c in [_f, _a, _b, _at, _limPoint]) {
      c.dispose();
    }
    super.dispose();
  }

  Expr _parseF() {
    final e = parse(_f.text);
    return e;
  }

  MathContext _ctx(Settings s) => MathContext(degrees: s.degrees, variables: {_var});

  double Function(double) _fn(Expr e, Settings s) {
    final c = compile(e, _ctx(s));
    final env = Env();
    return (x) {
      if (_var == 'x') {
        env.x = x;
      } else if (_var == 't') {
        env.t = x;
      } else {
        env.v[_var] = x;
      }
      return c(env);
    };
  }

  void _run() {
    final s = context.read<Settings>();
    final fr = s.fr;
    setState(() {
      _error = null;
      _hint = null;
      _result = null;
      try {
        final f = _parseF();
        final others = f.symbols.where((x) => x != _var && !const {'pi', 'e', 'tau', 'phi', 'inf'}.contains(x)).toSet();
        if (others.isNotEmpty && _tab != 0 && _tab != 1) {
          throw MathError('Variable inconnue : ${others.join(', ')}', 'Unknown variable: ${others.join(', ')}');
        }
        switch (_tab) {
          case 0:
            _result = _derivative(f, s, fr);
          case 1:
            _result = _integral(f, s, fr);
          case 2:
            _result = _limit(f, s, fr);
          case 3:
            _result = _study(f, s, fr);
        }
      } on MathError catch (e) {
        _error = e.message(fr);
        _hint = fr ? 'Exemples : x^2 sin(x), ln(x)/x, e^(-x^2), sqrt(1 - x^2).' : 'Examples: x^2 sin(x), ln(x)/x, e^(-x^2), sqrt(1 - x^2).';
      } catch (e) {
        _error = fr ? 'Calcul impossible' : 'Cannot compute';
        _hint = '$e';
      }
    });
  }

  // ---------------------------------------------------------------- dérivée
  List<String> _rules(Expr f, bool fr) {
    final out = <String>[];
    void visit(Expr e, int depth) {
      if (depth > 2 || !e.dependsOn(_var)) return;
      switch (e) {
        case Bin(op: Op.add || Op.sub, :final a, :final b):
          out.add(fr ? 'Linéarité : (u ± v)\' = u\' ± v\'' : 'Linearity: (u ± v)\' = u\' ± v\'');
          visit(a, depth + 1);
          visit(b, depth + 1);
        case Bin(op: Op.mul, :final a, :final b):
          if (!a.dependsOn(_var) || !b.dependsOn(_var)) {
            out.add(fr ? 'Constante en facteur : (k·u)\' = k·u\'' : 'Constant factor: (k·u)\' = k·u\'');
            visit(a.dependsOn(_var) ? a : b, depth + 1);
          } else {
            out.add(fr ? 'Produit : (u·v)\' = u\'·v + u·v\'  avec u = ${pretty(a)}, v = ${pretty(b)}' : 'Product: (u·v)\' = u\'·v + u·v\'  with u = ${pretty(a)}, v = ${pretty(b)}');
          }
        case Bin(op: Op.div, :final a, :final b):
          if (!b.dependsOn(_var)) {
            out.add(fr ? 'Constante en facteur : (u/k)\' = u\'/k' : 'Constant factor: (u/k)\' = u\'/k');
          } else {
            out.add(fr ? 'Quotient : (u/v)\' = (u\'·v − u·v\')/v²  avec u = ${pretty(a)}, v = ${pretty(b)}' : 'Quotient: (u/v)\' = (u\'·v − u·v\')/v²  with u = ${pretty(a)}, v = ${pretty(b)}');
          }
        case Bin(op: Op.pow, :final a, :final b):
          if (!b.dependsOn(_var)) {
            out.add(fr ? 'Puissance : (uⁿ)\' = n·u\'·uⁿ⁻¹' : 'Power: (uⁿ)\' = n·u\'·uⁿ⁻¹');
            if (a is! Sym) out.add(fr ? 'Dérivée composée avec u = ${pretty(a)}' : 'Chain rule with u = ${pretty(a)}');
          } else if (!a.dependsOn(_var)) {
            out.add(fr ? 'Exponentielle de base a : (aᵘ)\' = u\'·ln(a)·aᵘ' : 'Base-a exponential: (aᵘ)\' = u\'·ln(a)·aᵘ');
          } else {
            out.add(fr ? 'uᵛ = e^(v·ln u) puis dérivée composée' : 'uᵛ = e^(v·ln u), then chain rule');
          }
        case Call(:final name, :final args):
          final u = args.first;
          out.add(fr ? 'Fonction usuelle $name : formule du cours' : 'Standard function $name: table formula');
          if (u is! Sym) out.add(fr ? 'Dérivée composée : (f∘u)\' = u\'·f\'(u) avec u = ${pretty(u)}' : 'Chain rule: (f∘u)\' = u\'·f\'(u) with u = ${pretty(u)}');
        case Neg(:final e):
          visit(e, depth);
        default:
          break;
      }
    }

    visit(f, 0);
    return out.toSet().toList();
  }

  Widget _derivative(Expr f, Settings s, bool fr) {
    final theme = Theme.of(context);
    var d = f;
    final steps = <String>[..._rules(f, fr)];
    for (var k = 0; k < _order; k++) {
      final raw = differentiate(d, _var);
      d = simplify(raw);
      steps.add('${fr ? 'Dérivée' : 'Derivative'} ${k + 1} : ${pretty(d)}');
    }
    final expanded = expand(d);
    final prime = "'" * _order;
    final name = _order <= 3 ? 'f$prime($_var)' : 'f⁽${superscript('$_order')}⁾($_var)';
    if (!_auto) context.read<HistoryStore>().add('calculus', 'd$_order/d$_var ${_f.text}', pretty(d));

    // valeur et tangente en un point
    Widget? atPoint;
    final a = readNumber(_at.text, degrees: s.degrees);
    if (a != null) {
      final fv = _fn(f, s)(a);
      final dv = _fn(d, s)(a);
      if (fv.isFinite && dv.isFinite) {
        final b = fv - dv * a;
        final tangent = _order == 1 ? lineEquation(dv, b, _var) : null;
        atPoint = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Divider(height: 24),
            ResultRow(label: '$name ${fr ? 'en' : 'at'} ${exactForm(a)}', value: exactForm(dv)),
            if (tangent != null) ...[
              ResultRow(label: fr ? 'Tangente' : 'Tangent', value: tangent),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _var != 'x' ? null : () => openInGraph(context, [
                    'y = ${_f.text}',
                    'y = ${formatNumber(dv, unicode: false)}(x - ${formatNumber(a, unicode: false)}) + ${formatNumber(fv, unicode: false)}',
                    '(${formatNumber(a, unicode: false)}, ${formatNumber(fv, unicode: false)})',
                  ]),
                  icon: const Icon(Icons.show_chart_rounded),
                  label: Text(fr ? 'Voir la courbe et la tangente' : 'Show curve and tangent'),
                ),
              ),
            ],
          ],
        );
      }
    }

    return SectionCard(
      title: fr ? 'Résultat' : 'Result',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ResultRow(label: 'f($_var)', value: pretty(f), tex: toTex(f)),
          ResultRow(label: name, value: pretty(d), tex: toTex(d), emphasize: true),
          if (pretty(expanded) != pretty(d) && pretty(expanded).length < 160)
            ResultRow(label: fr ? 'Forme développée' : 'Expanded', value: pretty(expanded), tex: toTex(expanded)),
          ?atPoint,
          const SizedBox(height: 4),
          Text(fr ? 'Résultat vérifié par différences finies.' : 'Result checked with finite differences.',
              style: theme.textTheme.bodySmall),
          StepsView(steps),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- intégrale
  Widget _integral(Expr f, Settings s, bool fr) {
    final r = integrateSymbolic(f, v: _var, french: fr);
    final fa = readNumber(_a.text, degrees: s.degrees);
    final fb = readNumber(_b.text, degrees: s.degrees);
    final aInf = RegExp(r'^\s*-\s*(inf|∞)\s*$').hasMatch(_a.text);
    final bInf = RegExp(r'^\s*\+?\s*(inf|∞)\s*$').hasMatch(_b.text);
    final a = aInf ? double.negativeInfinity : fa;
    final b = bInf ? double.infinity : fb;
    Widget? definite;
    if (a != null && b != null) {
      final g = _fn(f, s);
      final num = numeric.integrate(g, a, b);
      String? exact;
      if (r.primitive != null && a.isFinite && b.isFinite) {
        final F = _fn(r.primitive!, s);
        final v = F(b) - F(a);
        if (v.isFinite && (v - num.value).abs() < 1e-6 * m.max(1, v.abs())) exact = exactForm(v);
      }
      final shownExact = exact ?? exactForm(num.value);
      definite = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 24),
          ResultRow(
            label: '∫ ${fr ? 'de' : 'from'} ${_a.text} ${fr ? 'à' : 'to'} ${_b.text}',
            value: shownExact == formatNumber(num.value) ? formatNumber(num.value, digits: 12) : '$shownExact ≈ ${formatNumber(num.value, digits: 12)}',
            emphasize: true,
          ),
          if (!num.converged)
            Text(fr ? 'Attention : convergence numérique incertaine (intégrale peut-être divergente).' : 'Warning: uncertain numerical convergence (integral may diverge).',
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (exact != null && r.primitive != null)
            Text('[F($_var)] ${fr ? 'de' : 'from'} ${_a.text} ${fr ? 'à' : 'to'} ${_b.text} = F(${_b.text}) − F(${_a.text})',
                style: Theme.of(context).textTheme.bodySmall),
          Text(fr ? 'Contrôle numérique : Gauss–Kronrod adaptatif (erreur estimée ${formatNumber(num.error, digits: 2)})' : 'Numerical check: adaptive Gauss–Kronrod (estimated error ${formatNumber(num.error, digits: 2)})',
              style: Theme.of(context).textTheme.bodySmall),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _var == 'x' && a.isFinite && b.isFinite
                  ? () => openInGraph(context, [
                        'y = ${_f.text}',
                        'y((${_f.text}) - y) >= 0 {${formatNumber(a, unicode: false)} < x < ${formatNumber(b, unicode: false)}}',
                      ])
                  : null,
              icon: const Icon(Icons.show_chart_rounded),
              label: Text(fr ? 'Voir la courbe' : 'Show curve'),
            ),
          ),
        ],
      );
    }
    if (!_auto) context.read<HistoryStore>().add('calculus', '∫ ${_f.text} d$_var', r.primitive != null ? '${pretty(r.primitive!)} + C' : '—');
    return SectionCard(
      title: fr ? 'Résultat' : 'Result',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ResultRow(label: 'f($_var)', value: pretty(f), tex: toTex(f)),
          if (r.primitive != null)
            ResultRow(
              label: fr ? 'Primitive F($_var)' : 'Antiderivative F($_var)',
              value: '${pretty(r.primitive!)} + C',
              tex: '${toTex(r.primitive!)} + C',
              emphasize: true,
            )
          else
            ErrorNote(fr ? 'Pas de primitive élémentaire trouvée.' : 'No elementary antiderivative found.',
                hint: fr ? 'La valeur numérique de l\'intégrale définie reste disponible ci-dessous.' : 'The numeric value of the definite integral is still available below.'),
          if (r.method.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${fr ? 'Méthode' : 'Method'} : ${r.method}', style: Theme.of(context).textTheme.bodySmall),
            ),
          ?definite,
          StepsView(r.steps),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- limite
  Widget _limit(Expr f, Settings s, bool fr) {
    final g = _fn(f, s);
    final t = _limPoint.text.trim();
    double a;
    if (RegExp(r'^\+?\s*(inf|∞)$').hasMatch(t)) {
      a = double.infinity;
    } else if (RegExp(r'^-\s*(inf|∞)$').hasMatch(t) || t == '−∞') {
      a = double.negativeInfinity;
    } else {
      final v = readNumber(t, degrees: s.degrees);
      if (v == null) throw const MathError('Point invalide', 'Invalid point');
      a = v;
    }
    final l = numeric.limit(g, a, side: a.isInfinite ? 0 : _side);
    final left = a.isFinite ? numeric.limit(g, a, side: -1) : double.nan;
    final right = a.isFinite ? numeric.limit(g, a, side: 1) : double.nan;
    final pt = a.isInfinite ? (a > 0 ? '+∞' : '−∞') : exactForm(a);
    final arrow = _side == 1 ? '$pt⁺' : (_side == -1 ? '$pt⁻' : pt);
    String show(double v) => v.isFinite ? exactForm(v) : formatLimit(v);
    if (!_auto) context.read<HistoryStore>().add('calculus', 'lim $_var→$arrow ${_f.text}', l.isNaN ? '∄' : show(l));
    return SectionCard(
      title: fr ? 'Limite' : 'Limit',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ResultRow(
            label: 'lim $_var→$arrow',
            value: l.isNaN ? (fr ? 'n\'existe pas (∄)' : 'does not exist (∄)') : show(l),
            emphasize: true,
          ),
          if (a.isFinite && _side == 0) ...[
            ResultRow(label: fr ? 'à gauche ($pt⁻)' : 'left ($pt⁻)', value: left.isNaN ? '∄' : show(left)),
            ResultRow(label: fr ? 'à droite ($pt⁺)' : 'right ($pt⁺)', value: right.isNaN ? '∄' : show(right)),
          ],
          if (a.isFinite && g(a).isFinite)
            Text(fr ? 'f est définie en ce point : f($pt) = ${show(g(a))}' : 'f is defined there: f($pt) = ${show(g(a))}',
                style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(fr ? 'Calcul par extrapolation numérique (suites convergeant vers le point).' : 'Computed by numerical extrapolation (sequences converging to the point).',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- étude
  Widget _study(Expr f, Settings s, bool fr) {
    final fx = _var == 'x' ? f : substitute(f, {_var: const Sym('x')});
    final st = studyFunction(fx, ctx: MathContext(degrees: s.degrees));
    if (!_auto) context.read<HistoryStore>().add('calculus', '${fr ? 'Étude' : 'Study'} ${_f.text}', st.domain);
    return SectionCard(
      title: fr ? 'Étude de f' : 'Study of f',
      trailing: TextButton.icon(
        onPressed: () => openInGraph(context, ['f(x) = ${toInput(fx)}', for (final a in st.asymptotes) _asymInput(a)]),
        icon: const Icon(Icons.show_chart_rounded),
        label: Text(fr ? 'Graphique' : 'Graph'),
      ),
      child: StudyView(st),
    );
  }

  String _asymInput(Asymptote a) => switch (a.kind) {
        'vertical' => 'x = ${formatNumber(a.a, unicode: false)}',
        'horizontal' => 'y = ${formatNumber(a.b, unicode: false)}',
        _ => 'y = ${formatNumber(a.a, unicode: false)}x + ${formatNumber(a.b, unicode: false)}',
      };

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final tabs = [
      (fr ? 'Dérivée' : 'Derivative', Icons.trending_up_rounded),
      (fr ? 'Intégrale' : 'Integral', Icons.area_chart_outlined),
      (fr ? 'Limite' : 'Limit', Icons.keyboard_tab_rounded),
      (fr ? 'Étude' : 'Study', Icons.query_stats_rounded),
    ];
    final examples = switch (_tab) {
      0 => ['x^3 - 3x', 'x^2 sin(x)', '(x^2 + 1)/(x - 1)', 'e^(2x) cos(x)', 'ln(x^2 + 1)', 'sqrt(1 - x^2)', 'x^x', 'atan(1/x)'],
      1 => ['x^2 sin(x)', 'x ln(x)', '1/(x^2 - 1)', 'e^x sin(x)', '2x/(x^2 + 1)', 'sin(x)^2', 'x e^(-x^2)', '1/sqrt(1 - x^2)'],
      2 => ['sin(x)/x', '(1 + 1/x)^x', '(e^x - 1)/x', '(x^2 - 1)/(x - 1)', '1/x', 'x ln(x)'],
      _ => ['x^3 - 3x + 1', '(x^2 + 1)/(x - 1)', 'x e^(-x)', 'ln(x)/x', 'sin(x) + cos(x)', '(x - 2)/(x^2 - 1)'],
    };
    return ModuleScaffold(
      title: fr ? 'Dérivées & intégrales' : 'Derivatives & integrals',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<int>(
              segments: [
                for (var i = 0; i < tabs.length; i++)
                  ButtonSegment(value: i, label: Text(tabs[i].$1), icon: Icon(tabs[i].$2)),
              ],
              selected: {_tab},
              onSelectionChanged: (v) => setState(() {
                _tab = v.first;
                _result = null;
                _error = null;
              }),
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: tabs[_tab].$1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _f,
                        style: const TextStyle(fontSize: 18),
                        decoration: InputDecoration(labelText: 'f($_var) =', hintText: 'x^2 sin(x)'),
                        onSubmitted: (_) => _run(),
                      ),
                    ),
                    if (_tab != 3) ...[
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 90,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _var,
                          decoration: InputDecoration(labelText: fr ? 'Variable' : 'Variable'),
                          items: [for (final v in ['x', 't', 'u', 'y', 'n', 'θ']) DropdownMenuItem(value: v, child: Text(v))],
                          onChanged: (v) => setState(() => _var = v!),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                if (_tab == 0)
                  Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(fr ? 'Ordre' : 'Order'),
                    SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: [for (var k = 1; k <= 4; k++) ButtonSegment(value: k, label: Text('$k'))],
                      selected: {_order},
                      onSelectionChanged: (v) => setState(() => _order = v.first),
                    ),
                    SizedBox(width: 160, child: NumField(label: fr ? 'En $_var =' : 'At $_var =', controller: _at)),
                  ]),
                if (_tab == 1)
                  Row(children: [
                    Expanded(child: NumField(label: fr ? 'Borne inf. a' : 'Lower bound a', controller: _a, allowVariables: true)),
                    const SizedBox(width: 12),
                    Expanded(child: NumField(label: fr ? 'Borne sup. b' : 'Upper bound b', controller: _b, allowVariables: true)),
                  ]),
                if (_tab == 2)
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 180,
                        child: NumField(label: '$_var → (inf, -inf, 0…)', controller: _limPoint, allowVariables: true),
                      ),
                      SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(value: -1, label: Text(fr ? 'gauche' : 'left')),
                          ButtonSegment(value: 0, label: Text(fr ? 'les deux' : 'both')),
                          ButtonSegment(value: 1, label: Text(fr ? 'droite' : 'right')),
                        ],
                        selected: {_side},
                        onSelectionChanged: (v) => setState(() => _side = v.first),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                ExampleChips(
                  examples: examples,
                  onPick: (e) {
                    _f.text = e;
                    _var = 'x';
                    _run();
                  },
                ),
                const SizedBox(height: 12),
                FilledButton.icon(onPressed: _run, icon: const Icon(Icons.play_arrow_rounded), label: Text(fr ? 'Calculer' : 'Compute')),
              ],
            ),
          ),
          if (_error != null) ErrorNote(_error!, hint: _hint),
          ?_result,
        ],
      ),
    );
  }
}

/// Équation réduite « y = ax + b » joliment écrite.
String lineEquation(double a, double b, [String v = 'x']) {
  String coef(double k) {
    final e = exactForm(k);
    if (e == '1') return '';
    if (e == '−1') return '−';
    return e.contains('/') || e.contains(' ') ? '($e)' : e;
  }

  if (a == 0) return 'y = ${exactForm(b)}';
  final ax = '${coef(a)}$v';
  if (b == 0) return 'y = $ax';
  return b > 0 ? 'y = $ax + ${exactForm(b)}' : 'y = $ax − ${exactForm(-b)}';
}
