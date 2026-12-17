import 'dart:math' as m;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/history.dart';
import '../../core/modules.dart';
import '../../core/settings.dart';
import '../../math/ast.dart';
import '../../math/evaluator.dart';
import '../../math/exact.dart';
import '../../math/linalg.dart';
import '../../math/parser.dart';
import '../../math/printer.dart';
import '../../math/simplify.dart';
import '../../math/solver.dart';
import '../../widgets/common.dart';
import '../../widgets/matrix_editor.dart';

/// Systèmes d'équations (exact par la méthode de Gauss, ou numérique s'ils
/// sont non linéaires) et inéquations à une ou deux inconnues.
class SystemsScreen extends StatefulWidget {
  const SystemsScreen({super.key});

  @override
  State<SystemsScreen> createState() => _SystemsScreenState();
}

class _SystemsScreenState extends State<SystemsScreen> {
  /// Calcul de l'exemple à l'ouverture (sans l'ajouter à l'historique).
  bool _auto = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _auto = true;
      _solveText();
      _auto = false;
    });
  }

  int _tab = 0;
  final _sys = TextEditingController(text: '2x + y - z = 8\n-3x - y + 2z = -11\n-2x + y + 2z = -3');
  final _ineq = TextEditingController(text: 'x^2 - 4x + 3 <= 0');
  final _matrixKey = GlobalKey<MatrixEditorState>();
  int _n = 3;
  bool _matrixMode = false;

  // résultats
  LinearSystemResult? _lin;
  List<String> _linNames = const [];
  List<List<double>>? _nonlin;
  List<String> _nonlinNames = const [];
  String? _ineqResult;
  List<String> _ineqSteps = const [];
  bool _ineq2d = false;
  String? _error, _hint;

  static const _varOrder = ['x', 'y', 'z', 't', 'u', 'v', 'w', 'a', 'b', 'c', 'd'];

  @override
  void dispose() {
    _sys.dispose();
    _ineq.dispose();
    super.dispose();
  }

  void _reset() {
    _lin = null;
    _nonlin = null;
    _ineqResult = null;
    _error = null;
    _hint = null;
    _ineq2d = false;
  }

  List<String> get _matrixNames => _varOrder.take(_n).toList();

  void _solveMatrix() {
    final fr = context.read<Settings>().fr;
    setState(() {
      _reset();
      final (mat, bad) = _matrixKey.currentState!.read();
      if (mat == null) {
        _error = fr ? 'Cellule invalide (ligne ${bad!.$1 + 1}, colonne ${bad.$2 + 1})' : 'Invalid cell (row ${bad!.$1 + 1}, column ${bad.$2 + 1})';
        _hint = fr ? 'Entrez un entier, un décimal ou une fraction (ex. -3/4).' : 'Enter an integer, decimal or fraction (e.g. -3/4).';
        return;
      }
      final a = RMatrix([for (final r in mat.a) r.sublist(0, _n)]);
      final b = [for (final r in mat.a) r[_n]];
      _linNames = _matrixNames;
      _lin = solveLinear(a, b, _linNames);
    });
  }

  void _solveText() {
    final fr = context.read<Settings>().fr;
    setState(() {
      _reset();
      final lines = _sys.text.split(RegExp(r'[\n;]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      if (lines.isEmpty) {
        _error = fr ? 'Aucune équation' : 'No equation';
        return;
      }
      try {
        final fs = <Expr>[];
        final vars = <String>{};
        for (final l in lines) {
          final (lhs, rhs) = parseEquation(l);
          final f = simplify(sub(lhs, rhs));
          fs.add(f);
          vars.addAll(f.symbols.where((s) => !const {'pi', 'e', 'tau', 'phi'}.contains(s)));
        }
        final names = [..._varOrder.where(vars.contains), ...vars.where((v) => !_varOrder.contains(v)).toList()..sort()];
        if (names.isEmpty) {
          _error = fr ? 'Aucune inconnue trouvée' : 'No unknown found';
          return;
        }
        final ctx = MathContext(variables: names.toSet());
        final compiled = [for (final f in fs) compile(f, ctx)];
        double eval(int k, List<double> x) {
          final env = Env();
          for (var i = 0; i < names.length; i++) {
            final n = names[i];
            if (n == 'x') {
              env.x = x[i];
            } else if (n == 'y') {
              env.y = x[i];
            } else if (n == 't') {
              env.t = x[i];
            } else {
              env.v[n] = x[i];
            }
          }
          return compiled[k](env);
        }

        // linéarité : f(X) = A·X + c, vérifiée en des points aléatoires
        final n = names.length;
        final zero = List<double>.filled(n, 0);
        final coefs = <List<double>>[];
        final consts = <double>[];
        var linear = true;
        final rng = m.Random(7);
        for (var k = 0; k < fs.length && linear; k++) {
          final c0 = eval(k, zero);
          final row = [
            for (var i = 0; i < n; i++) eval(k, [for (var j = 0; j < n; j++) j == i ? 1.0 : 0.0]) - c0
          ];
          if (!c0.isFinite || row.any((v) => !v.isFinite)) {
            linear = false;
            break;
          }
          for (var t = 0; t < 4; t++) {
            final p = [for (var i = 0; i < n; i++) rng.nextDouble() * 20 - 10];
            final pred = c0 + [for (var i = 0; i < n; i++) row[i] * p[i]].fold(0.0, (a, b) => a + b);
            final got = eval(k, p);
            if (!got.isFinite || (got - pred).abs() > 1e-7 * m.max(1, got.abs())) {
              linear = false;
              break;
            }
          }
          coefs.add(row);
          consts.add(c0);
        }
        if (linear) {
          _linNames = names;
          _lin = solveLinear(
            RMatrix([for (final r in coefs) [for (final v in r) _rat(v)]]),
            [for (final c in consts) _rat(-c)],
            names,
          );
          if (!_auto) context.read<HistoryStore>().add('systems', lines.join(' ; '), _linSummary(fr));
        } else {
          _nonlinNames = names;
          _nonlin = solveNonlinearSystem([for (var k = 0; k < fs.length; k++) (x) => eval(k, x)], names.length);
        }
      } on MathError catch (e) {
        _error = e.message(fr);
        _hint = fr ? 'Une équation par ligne, ex. « 2x + 3y = 7 ».' : 'One equation per line, e.g. “2x + 3y = 7”.';
      } catch (e) {
        _error = fr ? 'Système invalide' : 'Invalid system';
        _hint = fr ? 'Une équation par ligne, ex. « 2x + 3y = 7 ».' : 'One equation per line, e.g. “2x + 3y = 7”.';
      }
    });
  }

  Rational _rat(double v) {
    final r = niceRational(v);
    if (r != null) return Rational(BigInt.from(r.$1), BigInt.from(r.$2));
    return rationalFromDouble(v) ?? Rational.zero;
  }

  String _linSummary(bool fr) {
    final l = _lin!;
    return switch (l.kind) {
      SystemKind.unique => [for (var i = 0; i < _linNames.length; i++) '${_linNames[i]} = ${formatRational(l.solution![i])}'].join(' ; '),
      SystemKind.none => fr ? 'aucune solution' : 'no solution',
      SystemKind.infinite => l.parametric.join(' ; '),
    };
  }

  void _solveIneq() {
    final s = context.read<Settings>();
    final fr = s.fr;
    setState(() {
      _reset();
      final t = normalizeInput(_ineq.text);
      final mm = RegExp(r'^(.*?)(<=|>=|<|>)(.*)$').firstMatch(t);
      if (mm == null) {
        _error = fr ? 'Signe d\'inégalité manquant' : 'Missing inequality sign';
        _hint = fr ? 'Utilisez <, >, ≤ (<=) ou ≥ (>=).' : 'Use <, >, ≤ (<=) or ≥ (>=).';
        return;
      }
      try {
        final l = parse(mm[1]!), r = parse(mm[3]!);
        final f = simplify(sub(l, r));
        final syms = f.symbols.where((x) => !const {'pi', 'e', 'tau', 'phi'}.contains(x)).toSet();
        if (syms.contains('y')) {
          _ineq2d = true;
          _ineqResult = fr
              ? 'Inéquation à deux inconnues : la solution est une région du plan.'
              : 'Two-variable inequality: the solution is a region of the plane.';
          return;
        }
        final fn = compile(f, MathContext(degrees: s.degrees));
        final env = Env();
        final ivs = solveInequality((x) {
          env.x = x;
          return fn(env);
        }, mm[2]!);
        _ineqResult = 'S = ${formatIntervals(ivs, fr)}';
        _ineqSteps = [
          '${pretty(l)} ${_opSym(mm[2]!)} ${pretty(r)}',
          '⇔ ${pretty(f)} ${_opSym(mm[2]!)} 0',
          fr ? 'Étude du signe de ${pretty(f)} (zéros et valeurs interdites, puis test entre chaque borne)' : 'Sign study of ${pretty(f)} (zeros and forbidden values, then testing between bounds)',
        ];
        context.read<HistoryStore>().add('systems', _ineq.text, _ineqResult!);
      } on MathError catch (e) {
        _error = e.message(fr);
      }
    });
  }

  String _opSym(String op) => switch (op) { '<=' => '≤', '>=' => '≥', _ => op };

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    return ModuleScaffold(
      title: fr ? 'Systèmes & inéquations' : 'Systems & inequalities',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<int>(
            segments: [
              ButtonSegment(value: 0, label: Text(fr ? 'Systèmes' : 'Systems')),
              ButtonSegment(value: 1, label: Text(fr ? 'Inéquations' : 'Inequalities')),
            ],
            selected: {_tab},
            onSelectionChanged: (v) => setState(() {
              _tab = v.first;
              _reset();
            }),
          ),
          const SizedBox(height: 12),
          if (_tab == 0) ..._systemUi(fr) else ..._ineqUi(fr),
          if (_error != null) ErrorNote(_error!, hint: _hint),
        ],
      ),
    );
  }

  List<Widget> _systemUi(bool fr) {
    return [
      SectionCard(
        title: fr ? 'Saisie' : 'Input',
        trailing: TextButton.icon(
          onPressed: () => setState(() => _matrixMode = !_matrixMode),
          icon: Icon(_matrixMode ? Icons.notes_rounded : Icons.grid_on_rounded),
          label: Text(_matrixMode ? (fr ? 'Texte' : 'Text') : (fr ? 'Matrice' : 'Matrix')),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_matrixMode) ...[
              TextField(
                controller: _sys,
                maxLines: 6,
                minLines: 3,
                style: const TextStyle(fontSize: 18),
                decoration: InputDecoration(hintText: fr ? 'Une équation par ligne' : 'One equation per line'),
              ),
              const SizedBox(height: 12),
              ExampleChips(
                examples: const ['x + y = 10\nx - y = 2', '2x + y - z = 8\n-3x - y + 2z = -11\n-2x + y + 2z = -3', 'x + y + z = 1\n2x + 2y + 2z = 2', 'x^2 + y^2 = 25\nx + y = 7', 'y = x^2\ny = 2x + 3'],
                onPick: (e) {
                  _sys.text = e;
                  _solveText();
                },
              ),
            ] else ...[
              DimPicker(label: fr ? 'Inconnues' : 'Unknowns', value: _n, min: 2, max: 8, onChanged: (v) => setState(() => _n = v)),
              MatrixEditor(
                key: _matrixKey,
                rows: _n,
                cols: _n + 1,
                separatorBeforeCol: _n,
                columnLabels: [..._matrixNames, '='],
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _matrixMode ? _solveMatrix : _solveText,
              icon: const Icon(Icons.check_rounded),
              label: Text(fr ? 'Résoudre (Gauss exact)' : 'Solve (exact Gauss)'),
            ),
          ],
        ),
      ),
      if (_lin != null) _linResult(fr),
      if (_nonlin != null) _nonlinResult(fr),
    ];
  }

  Widget _linResult(bool fr) {
    final l = _lin!;
    final theme = Theme.of(context);
    final graphable = !_matrixMode && _linNames.length == 2 && _linNames.every((v) => v == 'x' || v == 'y');
    return SectionCard(
      title: switch (l.kind) {
        SystemKind.unique => fr ? 'Solution unique' : 'Unique solution',
        SystemKind.none => fr ? 'Système incompatible' : 'Inconsistent system',
        SystemKind.infinite => fr ? 'Infinité de solutions' : 'Infinitely many solutions',
      },
      trailing: graphable
          ? TextButton.icon(
              onPressed: () => openInGraph(context, _sys.text.split('\n').where((s) => s.trim().isNotEmpty).toList()),
              icon: const Icon(Icons.show_chart_rounded),
              label: Text(fr ? 'Graphique' : 'Graph'),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (l.kind == SystemKind.unique)
            for (var i = 0; i < _linNames.length; i++)
              ResultRow(
                label: _linNames[i],
                value: formatRational(l.solution![i]) +
                    (l.solution![i].isInteger ? '' : '  ≈ ${formatNumber(l.solution![i].toDouble(), digits: 8)}'),
                emphasize: true,
              ),
          if (l.kind == SystemKind.none)
            Text(fr ? 'Une ligne réduite donne 0 = c avec c ≠ 0 : S = ∅.' : 'A reduced row reads 0 = c with c ≠ 0: S = ∅.', style: theme.textTheme.bodyLarge),
          if (l.kind == SystemKind.infinite) for (final p in l.parametric) ResultRow(label: '', value: fr ? p : p.replaceAll('(libre)', '(free)')),
          const SizedBox(height: 8),
          Text(fr ? 'Matrice augmentée réduite (FER)' : 'Reduced augmented matrix (RREF)', style: theme.textTheme.bodySmall),
          const SizedBox(height: 6),
          MatrixDisplay(l.reduced, augmentedAt: _linNames.length),
          StepsView(l.steps),
        ],
      ),
    );
  }

  Widget _nonlinResult(bool fr) {
    final sols = _nonlin!;
    final graphable = _nonlinNames.length == 2 && _nonlinNames.every((v) => v == 'x' || v == 'y');
    return SectionCard(
      title: fr ? 'Système non linéaire' : 'Nonlinear system',
      trailing: graphable
          ? TextButton.icon(
              onPressed: () => openInGraph(context, _sys.text.split('\n').where((s) => s.trim().isNotEmpty).toList()),
              icon: const Icon(Icons.show_chart_rounded),
              label: Text(fr ? 'Graphique' : 'Graph'),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sols.isEmpty)
            Text(fr ? 'Aucune solution réelle trouvée.' : 'No real solution found.')
          else
            for (final s in sols)
              ResultRow(
                label: 'S${subscript('${sols.indexOf(s) + 1}')}',
                value: '(${[for (var i = 0; i < s.length; i++) '${_nonlinNames[i]} = ${exactForm(s[i])}'].join(' ; ')})',
              ),
          const SizedBox(height: 8),
          Text(
            fr
                ? 'Méthode de Newton multi-départs (${m.min(400, 400)} points initiaux) ; solutions arrondies à leur forme exacte lorsqu\'elle est détectée.'
                : 'Multi-start Newton method (400 initial points); solutions snapped to exact form when detected.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  List<Widget> _ineqUi(bool fr) {
    final theme = Theme.of(context);
    return [
      SectionCard(
        title: fr ? 'Inéquation' : 'Inequality',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _ineq,
              style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(hintText: '(x - 1)/(x + 2) > 0'),
              onSubmitted: (_) => _solveIneq(),
            ),
            const SizedBox(height: 12),
            ExampleChips(
              examples: const ['x^2 - 4x + 3 <= 0', '(x - 1)/(x + 2) > 0', '2x + 3 < 5x - 6', 'ln(x) < 1', '|x - 2| >= 3', 'y > x^2 - 2', 'x + 2y <= 4'],
              onPick: (e) {
                _ineq.text = e;
                _solveIneq();
              },
            ),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: _solveIneq, icon: const Icon(Icons.check_rounded), label: Text(fr ? 'Résoudre' : 'Solve')),
          ],
        ),
      ),
      if (_ineqResult != null)
        SectionCard(
          title: fr ? 'Résultat' : 'Result',
          trailing: TextButton.icon(
            onPressed: () => openInGraph(context, [_ineq.text]),
            icon: const Icon(Icons.show_chart_rounded),
            label: Text(fr ? 'Graphique' : 'Graph'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: SelectableText(_ineqResult!, style: _ineq2d ? theme.textTheme.bodyLarge : theme.textTheme.titleLarge)),
                if (!_ineq2d) CopyButton(text: _ineqResult!),
              ]),
              if (!_ineq2d) StepsView(_ineqSteps),
            ],
          ),
        ),
    ];
  }
}

