import 'dart:math' as m;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/settings.dart';
import '../../math/ast.dart';
import '../../math/derivative.dart';
import '../../math/evaluator.dart';
import '../../math/exact.dart';
import '../../math/parser.dart';
import '../../math/printer.dart';
import '../../math/simplify.dart';
import '../../widgets/common.dart';
import '../../widgets/math_keyboard.dart';

enum ExKind { linear, quadratic, fractions, derivative, percent, gcd, system }

/// Un exercice généré : énoncé (TeX), correction et vérificateur.
class Exercise {
  final ExKind kind;
  final String promptFr, promptEn, tex;
  final String solution; // affichage de la réponse attendue
  final List<String> steps;
  final bool Function(String answer) check;
  Exercise(this.kind, this.promptFr, this.promptEn, this.tex, this.solution, this.steps, this.check);
}

/// Lit une liste de nombres « 2 ; -3 » ou « 2, -3 » ou « x = 2 ou x = -3 ».
List<double>? readAnswerList(String s) {
  final cleaned = s.replaceAll(RegExp(r'[a-zA-Z]\s*='), '').replaceAll(RegExp(r'\bou\b|\bor\b|\bet\b|\band\b'), ';');
  final parts = cleaned.split(RegExp(r'[;|]|,\s')).map((e) => e.trim()).where((e) => e.isNotEmpty);
  final out = <double>[];
  for (final p in parts) {
    final v = readNumber(p);
    if (v == null) return null;
    out.add(v);
  }
  return out;
}

bool _close(double a, double b) => (a - b).abs() <= 1e-6 * m.max(1, b.abs());

bool _sameSet(List<double> a, List<double> b) {
  if (a.length != b.length) return false;
  final x = [...a]..sort(), y = [...b]..sort();
  for (var i = 0; i < x.length; i++) {
    if (!_close(x[i], y[i])) return false;
  }
  return true;
}

/// Deux expressions en x sont-elles égales ? (test en plusieurs points)
bool sameFunction(Expr a, Expr b) {
  final Fn fa, fb;
  try {
    fa = compile(a);
    fb = compile(b);
  } on MathError {
    return false;
  }
  final rnd = m.Random(7);
  var tested = 0;
  for (var k = 0; k < 40 && tested < 8; k++) {
    final x = rnd.nextDouble() * 4 - 1.5;
    final va = fa(Env(x)), vb = fb(Env(x));
    if (!va.isFinite || !vb.isFinite) continue;
    tested++;
    if ((va - vb).abs() > 1e-6 * m.max(1, vb.abs())) return false;
  }
  return tested >= 3;
}

String _sgn(int v, {bool first = false}) => v < 0 ? (first ? '-${-v}' : '- ${-v}') : (first ? '$v' : '+ $v');

String _coefX(int a, String v, {bool first = false}) {
  if (a == 1) return first ? v : '+ $v';
  if (a == -1) return first ? '-$v' : '- $v';
  return '${_sgn(a, first: first)}$v';
}

class ExerciseGenerator {
  final m.Random rnd;
  final int level; // 1 facile, 2 moyen, 3 difficile
  ExerciseGenerator(this.level, [m.Random? r]) : rnd = r ?? m.Random();

  int _nz(int max) {
    var v = 0;
    while (v == 0) {
      v = rnd.nextInt(2 * max + 1) - max;
    }
    return v;
  }

  Exercise make(ExKind k) => switch (k) {
        ExKind.linear => _linear(),
        ExKind.quadratic => _quadratic(),
        ExKind.fractions => _fractions(),
        ExKind.derivative => _derivative(),
        ExKind.percent => _percent(),
        ExKind.gcd => _gcd(),
        ExKind.system => _system(),
      };

  Exercise _linear() {
    final r = 4 * level + 2;
    final a = _nz(r), b = _nz(r * 2), c = _nz(r), d = rnd.nextInt(2 * r + 1) - r;
    if (a == c) return _linear();
    // ax + b = cx + d  →  x = (d - b)/(a - c)
    final sol = Rational(BigInt.from(d - b), BigInt.from(a - c));
    final left = '${_coefX(a, 'x', first: true)} ${_sgn(b)}';
    final right = level == 1 ? '$d' : '${_coefX(c, 'x', first: true)} ${_sgn(d)}';
    final cc = level == 1 ? 0 : c;
    final sol2 = level == 1 ? Rational(BigInt.from(d - b), BigInt.from(a)) : sol;
    return Exercise(
      ExKind.linear,
      'Résoudre l\'équation',
      'Solve the equation',
      '$left = $right',
      'x = ${formatRational(sol2)}',
      [
        if (cc != 0) '${a - cc}x = ${d - b}' else '${a}x = ${d - b}',
        'x = ${formatRational(sol2)}',
      ],
      (s) {
        final v = readAnswerList(s);
        return v != null && v.length == 1 && _close(v.first, sol2.toDouble());
      },
    );
  }

  Exercise _quadratic() {
    final r = level == 1 ? 5 : 9;
    final x1 = rnd.nextInt(2 * r + 1) - r, x2 = rnd.nextInt(2 * r + 1) - r;
    final a = level == 3 ? _nz(3) : 1;
    final b = -a * (x1 + x2), c = a * x1 * x2;
    final tex = '${_coefX(a, 'x^2', first: true)} ${b == 0 ? '' : _coefX(b, 'x')} ${c == 0 ? '' : _sgn(c)} = 0'.replaceAll(RegExp(r'\s+'), ' ');
    final roots = x1 == x2 ? [x1.toDouble()] : [x1.toDouble(), x2.toDouble()];
    final delta = b * b - 4 * a * c;
    return Exercise(
      ExKind.quadratic,
      'Trouver toutes les solutions réelles (séparées par ;)',
      'Find all real solutions (separated by ;)',
      tex,
      roots.map((e) => formatNumber(e)).join(' ; '),
      [
        'Δ = b² − 4ac = $delta',
        if (delta == 0) 'Δ = 0 : x₀ = −b/(2a) = $x1' else 'x = (−b ± √Δ)/(2a) → $x1 ; $x2',
      ],
      (s) {
        final v = readAnswerList(s);
        if (v == null) return false;
        final uniq = <double>[];
        for (final x in v) {
          if (!uniq.any((u) => _close(u, x))) uniq.add(x);
        }
        return _sameSet(uniq, roots);
      },
    );
  }

  Exercise _fractions() {
    final r = 3 + 3 * level;
    final a = _nz(r), b = rnd.nextInt(r) + 2, c = _nz(r), d = rnd.nextInt(r) + 2;
    final op = rnd.nextInt(level == 1 ? 2 : 4);
    final ra = Rational(BigInt.from(a), BigInt.from(b)), rc = Rational(BigInt.from(c), BigInt.from(d));
    final (sym, res) = switch (op) {
      0 => ('+', ra + rc),
      1 => ('-', ra - rc),
      2 => (r'\times', ra * rc),
      _ => (r'\div', ra / rc),
    };
    String frac(int p, int q) => p < 0 ? '-\\frac{${-p}}{$q}' : '\\frac{$p}{$q}';
    final cTex = c < 0 ? '\\left(${frac(c, d)}\\right)' : frac(c, d);
    return Exercise(
      ExKind.fractions,
      'Calculer et donner le résultat sous forme irréductible',
      'Compute and simplify',
      '${frac(a, b)} $sym $cTex',
      formatRational(res),
      [if (op < 2) 'Dénominateur commun : ${b * d ~/ _gcdInt(b, d)}', '= ${formatRational(res)}'],
      (s) {
        final e = tryParse(s.trim());
        if (e == null) return false;
        final ex = evaluateExact(e);
        if (ex != null) return ex == res;
        final v = readNumber(s);
        return v != null && _close(v, res.toDouble());
      },
    );
  }

  Exercise _derivative() {
    final pool = <String>[
      if (level >= 1) ...['${_nz(5)}x^3 + ${rnd.nextInt(9) + 1}x^2 - ${rnd.nextInt(9) + 1}x + ${rnd.nextInt(9)}', '${rnd.nextInt(5) + 2}x^4 - ${rnd.nextInt(5) + 1}x', 'sqrt(x) + ${rnd.nextInt(5) + 1}x'],
      if (level >= 2) ...['x*exp(x)', 'ln(x^2 + ${rnd.nextInt(4) + 1})', 'sin(${rnd.nextInt(3) + 2}x)', '(${rnd.nextInt(3) + 1}x + 1)^${rnd.nextInt(3) + 3}', '1/(x + ${rnd.nextInt(4) + 1})'],
      if (level >= 3) ...['x^2*cos(x)', 'exp(x)/(x^2 + 1)', 'ln(x)/x', 'atan(${rnd.nextInt(3) + 2}x)', 'x*sqrt(x^2 + 1)'],
    ];
    final src = pool[rnd.nextInt(pool.length)].replaceAll('+ -', '- ');
    final f = parse(src);
    final d = simplify(differentiate(f));
    return Exercise(
      ExKind.derivative,
      'Calculer la dérivée f\'(x)',
      'Compute the derivative f\'(x)',
      'f(x) = ${toTex(f)}',
      'f\'(x) = ${pretty(d)}',
      ['f\'(x) = ${pretty(d)}'],
      (s) {
        final e = tryParse(s.replaceFirst(RegExp(r"^\s*(f'\(x\)|y')\s*="), ''));
        return e != null && sameFunction(e, d);
      },
    );
  }

  Exercise _percent() {
    final base = (rnd.nextInt(90) + 10) * (level == 1 ? 100 : 37);
    final p = [5, 10, 12, 15, 20, 25, 30, 40][rnd.nextInt(8)];
    final up = rnd.nextBool();
    final res = base * (1 + (up ? p : -p) / 100);
    return Exercise(
      ExKind.percent,
      up ? 'Un prix de $base FCFA augmente de $p %. Quel est le nouveau prix ?' : 'Un prix de $base FCFA baisse de $p %. Quel est le nouveau prix ?',
      up ? 'A price of $base increases by $p %. What is the new price?' : 'A price of $base decreases by $p %. What is the new price?',
      '',
      formatNumber(res),
      ['$base × ${formatNumber(1 + (up ? p : -p) / 100)} = ${formatNumber(res)}'],
      (s) {
        final v = readNumber(s.replaceAll(RegExp(r'[^0-9.,\-]'), '').replaceAll(',', '.'));
        return v != null && (v - res).abs() < 0.01;
      },
    );
  }

  Exercise _gcd() {
    final g = rnd.nextInt(12 * level) + 2;
    final a = g * (rnd.nextInt(20 * level) + 2), b = g * (rnd.nextInt(20 * level) + 2);
    final real = _gcdInt(a, b);
    final steps = <String>[];
    var x = m.max(a, b), y = m.min(a, b);
    while (y != 0) {
      steps.add('$x = ${x ~/ y} × $y + ${x % y}');
      final t = x % y;
      x = y;
      y = t;
    }
    return Exercise(
      ExKind.gcd,
      'Calculer le PGCD',
      'Compute the GCD',
      '\\mathrm{PGCD}($a\\,;\\,$b)',
      '$real',
      [...steps, 'PGCD = $real'],
      (s) => int.tryParse(s.trim()) == real,
    );
  }

  Exercise _system() {
    final r = 2 + 2 * level;
    final x = rnd.nextInt(2 * r + 1) - r, y = rnd.nextInt(2 * r + 1) - r;
    int a, b, c, d;
    do {
      a = _nz(5);
      b = _nz(5);
      c = _nz(5);
      d = _nz(5);
    } while (a * d - b * c == 0);
    final e = a * x + b * y, f = c * x + d * y;
    String line(int p, int q, int rhs) => '${_coefX(p, 'x', first: true)} ${_coefX(q, 'y')} = $rhs';
    return Exercise(
      ExKind.system,
      'Résoudre le système (répondre « x ; y »)',
      'Solve the system (answer "x ; y")',
      '\\begin{cases} ${line(a, b, e)} \\\\ ${line(c, d, f)} \\end{cases}',
      'x = $x ; y = $y',
      ['det = ${a * d - b * c}', 'x = ($e·$d − $b·$f)/det = $x', 'y = ($a·$f − $c·$e)/det = $y'],
      (s) {
        final v = readAnswerList(s);
        return v != null && v.length == 2 && _close(v[0], x.toDouble()) && _close(v[1], y.toDouble());
      },
    );
  }
}

int _gcdInt(int a, int b) {
  a = a.abs();
  b = b.abs();
  while (b != 0) {
    final t = a % b;
    a = b;
    b = t;
  }
  return a;
}

class ExercisesScreen extends StatefulWidget {
  const ExercisesScreen({super.key});

  @override
  State<ExercisesScreen> createState() => _ExercisesScreenState();
}

class _ExercisesScreenState extends State<ExercisesScreen> {
  ExKind _kind = ExKind.linear;
  int _level = 1;
  late Exercise _ex;
  final _answer = TextEditingController();
  bool? _correct;
  bool _revealed = false;
  int _score = 0, _total = 0, _streak = 0, _best = 0;
  bool _keyboard = false;

  @override
  void initState() {
    super.initState();
    _ex = ExerciseGenerator(_level).make(_kind);
    _best = int.tryParse(context.read<Settings>().getString('exercise_best_streak') ?? '') ?? 0;
  }

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  void _next() {
    setState(() {
      _ex = ExerciseGenerator(_level).make(_kind);
      _answer.clear();
      _correct = null;
      _revealed = false;
    });
  }

  void _check() {
    if (_answer.text.trim().isEmpty) return;
    final ok = _ex.check(_answer.text);
    setState(() {
      if (_correct != true && !_revealed) {
        _total++;
        if (ok) {
          _score++;
          _streak++;
          if (_streak > _best) {
            _best = _streak;
            context.read<Settings>().setString('exercise_best_streak', '$_best');
          }
        } else {
          _streak = 0;
        }
      }
      _correct = ok;
    });
  }

  String _kindName(ExKind k, bool fr) => switch (k) {
        ExKind.linear => fr ? 'Équations 1er degré' : 'Linear equations',
        ExKind.quadratic => fr ? 'Second degré' : 'Quadratics',
        ExKind.fractions => fr ? 'Fractions' : 'Fractions',
        ExKind.derivative => fr ? 'Dérivées' : 'Derivatives',
        ExKind.percent => fr ? 'Pourcentages' : 'Percentages',
        ExKind.gcd => fr ? 'PGCD' : 'GCD',
        ExKind.system => fr ? 'Systèmes' : 'Systems',
      };

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final scheme = Theme.of(context).colorScheme;
    return ModuleScaffold(
      title: fr ? 'Exercices' : 'Practice',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in ExKind.values)
              ChoiceChip(
                label: Text(_kindName(k, fr)),
                selected: _kind == k,
                onSelected: (_) {
                  _kind = k;
                  _next();
                },
              ),
          ]),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            segments: [
              ButtonSegment(value: 1, label: Text(fr ? 'Facile' : 'Easy')),
              ButtonSegment(value: 2, label: Text(fr ? 'Moyen' : 'Medium')),
              ButtonSegment(value: 3, label: Text(fr ? 'Difficile' : 'Hard')),
            ],
            selected: {_level},
            onSelectionChanged: (s) {
              _level = s.first;
              _next();
            },
          ),
          const SizedBox(height: 12),
          Row(children: [
            _Stat(label: fr ? 'Score' : 'Score', value: '$_score / $_total'),
            _Stat(label: fr ? 'Série' : 'Streak', value: '$_streak'),
            _Stat(label: fr ? 'Record' : 'Best', value: '$_best'),
          ]),
          SectionCard(
            title: fr ? _ex.promptFr : _ex.promptEn,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_ex.tex.isNotEmpty) Center(child: MathView(_ex.tex, fontSize: 24)),
                const SizedBox(height: 16),
                TextField(
                  controller: _answer,
                  readOnly: _keyboard,
                  showCursor: true,
                  decoration: InputDecoration(
                    labelText: fr ? 'Votre réponse' : 'Your answer',
                    hintText: _ex.kind == ExKind.derivative ? '3x^2 + 2x' : (fr ? 'ex. : 3/4 ou 2 ; -1' : 'e.g. 3/4 or 2 ; -1'),
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: fr ? 'Clavier mathématique' : 'Math keyboard',
                      icon: Icon(_keyboard ? Icons.keyboard : Icons.calculate_outlined),
                      onPressed: () => setState(() => _keyboard = !_keyboard),
                    ),
                  ),
                  onSubmitted: (_) => _check(),
                ),
                if (_keyboard) ...[
                  const SizedBox(height: 8),
                  MathKeyboard(controller: _answer, onSubmit: _check, onChanged: () => setState(() {})),
                ],
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(onPressed: _check, icon: const Icon(Icons.check), label: Text(fr ? 'Vérifier' : 'Check')),
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      if (!_revealed && _correct != true) {
                        _total++;
                        _streak = 0;
                      }
                      _revealed = true;
                    }),
                    icon: const Icon(Icons.visibility_outlined),
                    label: Text(fr ? 'Voir la correction' : 'Show solution'),
                  ),
                  TextButton.icon(onPressed: _next, icon: const Icon(Icons.skip_next), label: Text(fr ? 'Suivant' : 'Next')),
                ]),
                if (_correct != null) ...[
                  const SizedBox(height: 12),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeInOut,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (_correct! ? Colors.green : scheme.error).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(children: [
                      Icon(_correct! ? Icons.check_circle : Icons.cancel, color: _correct! ? Colors.green.shade700 : scheme.error),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_correct!
                            ? (fr ? 'Bravo, c\'est juste !' : 'Correct, well done!')
                            : (fr ? 'Pas tout à fait. Vérifiez vos calculs ou affichez la correction.' : 'Not quite. Check your work or show the solution.')),
                      ),
                    ]),
                  ),
                ],
                if (_revealed || _correct == true) ...[
                  const SizedBox(height: 12),
                  ResultRow(label: fr ? 'Réponse' : 'Answer', value: _ex.solution, emphasize: true),
                  StepsView(_ex.steps, initiallyExpanded: true),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(children: [
              Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ),
      );
}
