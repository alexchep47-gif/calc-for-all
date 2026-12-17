import 'dart:math' as m;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/settings.dart';
import '../../math/ast.dart';
import '../../math/evaluator.dart';
import '../../math/parser.dart';
import '../../math/printer.dart';
import '../../widgets/common.dart';

/// Suites : arithmétiques, géométriques, explicites u(n), récurrentes
/// u(n+1) = f(u(n)) avec diagramme en toile d'araignée.
class SequencesScreen extends StatefulWidget {
  const SequencesScreen({super.key});

  @override
  State<SequencesScreen> createState() => _SequencesScreenState();
}

class _SequencesScreenState extends State<SequencesScreen> {
  int _kind = 0; // 0 arithmétique, 1 géométrique, 2 explicite, 3 récurrente
  final _u0 = TextEditingController(text: '3');
  final _r = TextEditingController(text: '2');
  final _first = TextEditingController(text: '0');
  final _n = TextEditingController(text: '10');
  final _expr = TextEditingController(text: '(2n + 1)/(n + 3)');
  final _rec = TextEditingController(text: '0.5u + 2');

  @override
  void dispose() {
    for (final c in [_u0, _r, _first, _n, _expr, _rec]) {
      c.dispose();
    }
    super.dispose();
  }

  String _f(double v) => exactForm(v) == formatNumber(v) ? formatNumber(v, digits: 10) : '${exactForm(v)} ≈ ${formatNumber(v, digits: 8)}';

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final fr = s.fr;
    final theme = Theme.of(context);
    final n0 = int.tryParse(_first.text.trim()) ?? 0;
    final n = int.tryParse(_n.text.trim());
    String? error;
    final terms = <double>[];
    final steps = <String>[];
    double? un, sn;
    String? limitText, monotony;

    try {
      if (n == null || n < n0 || n - n0 > 100000) {
        throw MathError(fr ? 'Rang n invalide (n ≥ premier indice)' : 'Invalid rank n (n ≥ first index)', '');
      }
      final count = n - n0 + 1;
      switch (_kind) {
        case 0:
        case 1:
          final u0 = readNumber(_u0.text), r = readNumber(_r.text);
          if (u0 == null || r == null) throw MathError(fr ? 'Premier terme ou raison invalide' : 'Invalid first term or ratio', '');
          final idx = 'u${subscript('$n0')}';
          if (_kind == 0) {
            un = u0 + (n - n0) * r;
            sn = count * (u0 + un) / 2;
            steps.addAll([
              'u${subscript('n')} = $idx + (n − $n0)·r = ${exactForm(u0)} + (n − $n0)×${exactForm(r)}',
              'u${subscript('$n')} = ${exactForm(u0)} + ${n - n0}×${exactForm(r)} = ${exactForm(un)}',
              'S = (${fr ? 'nombre de termes' : 'number of terms'}) × (${fr ? 'premier + dernier' : 'first + last'}) / 2 = $count × (${exactForm(u0)} + ${exactForm(un)}) / 2 = ${exactForm(sn)}',
            ]);
            monotony = r > 0 ? (fr ? 'strictement croissante (r > 0)' : 'strictly increasing (r > 0)') : r < 0 ? (fr ? 'strictement décroissante (r < 0)' : 'strictly decreasing (r < 0)') : (fr ? 'constante' : 'constant');
            limitText = r > 0 ? '+∞' : (r < 0 ? '−∞' : exactForm(u0));
            for (var k = 0; k < m.min(count, 200); k++) {
              terms.add(u0 + k * r);
            }
          } else {
            un = u0 * m.pow(r, n - n0).toDouble();
            sn = r == 1 ? count * u0 : u0 * (1 - m.pow(r, count)) / (1 - r);
            steps.addAll([
              'u${subscript('n')} = $idx × q^(n − $n0) = ${exactForm(u0)} × ${exactForm(r)}^(n − $n0)',
              'u${subscript('$n')} = ${exactForm(u0)} × ${exactForm(r)}^${n - n0} = ${_f(un)}',
              r == 1
                  ? 'q = 1 : S = $count × ${exactForm(u0)}'
                  : 'S = ${fr ? 'premier' : 'first'} × (1 − q^${fr ? 'nb termes' : 'terms'})/(1 − q) = ${exactForm(u0)} × (1 − ${exactForm(r)}^$count)/(1 − ${exactForm(r)}) = ${_f(sn)}',
            ]);
            if (r.abs() < 1) {
              limitText = '0';
              steps.add(fr
                  ? '|q| < 1 : la suite converge vers 0 et la série vers ${exactForm(u0)}/(1 − ${exactForm(r)}) = ${_f(u0 / (1 - r))}'
                  : '|q| < 1: the sequence tends to 0 and the series to ${exactForm(u0)}/(1 − ${exactForm(r)}) = ${_f(u0 / (1 - r))}');
            } else if (r == 1) {
              limitText = exactForm(u0);
            } else if (r > 1) {
              limitText = u0 > 0 ? '+∞' : (u0 < 0 ? '−∞' : '0');
            } else {
              limitText = u0 == 0 ? '0' : (fr ? 'pas de limite (q ≤ −1)' : 'no limit (q ≤ −1)');
            }
            if (u0 == 0 || r == 1) {
              monotony = fr ? 'constante' : 'constant';
            } else if (r > 1) {
              monotony = u0 > 0 ? (fr ? 'croissante' : 'increasing') : (fr ? 'décroissante' : 'decreasing');
            } else if (r > 0) {
              monotony = u0 > 0 ? (fr ? 'décroissante' : 'decreasing') : (fr ? 'croissante' : 'increasing');
            } else {
              monotony = fr ? 'ni croissante ni décroissante (q < 0, signe alterné)' : 'not monotonic (q < 0, alternating sign)';
            }
            for (var k = 0; k < m.min(count, 200); k++) {
              terms.add(u0 * m.pow(r, k).toDouble());
            }
          }
        case 2:
          final e = parse(_expr.text);
          final f = compile(e, MathContext(degrees: s.degrees, variables: const {'n'}));
          final env = Env();
          double u(int k) {
            env.v['n'] = k.toDouble();
            return f(env);
          }
          var sum = 0.0;
          for (var k = n0; k <= n; k++) {
            final v = u(k);
            sum += v;
            if (terms.length < 200) terms.add(v);
          }
          un = u(n);
          sn = sum;
          final big = [for (final k in [1e4, 1e6, 1e8]) u(k.toInt())];
          if (big.every((v) => v.isFinite) && (big[2] - big[1]).abs() < 1e-5 * m.max(1, big[2].abs())) {
            limitText = exactForm(_round(big[2]));
          } else if (big.every((v) => v.isFinite) && big[2].abs() > big[1].abs() * 1.5 && big[1].abs() > big[0].abs()) {
            limitText = big[2] > 0 ? '+∞' : '−∞';
          } else {
            limitText = fr ? 'pas de limite détectée' : 'no limit detected';
          }
          steps.add('u${subscript('n')} = ${pretty(e)}');
        case 3:
          final e = parse(_rec.text.replaceAll(RegExp(r'u_?n|u\(n\)'), 'u'));
          final f = compile(e, MathContext(degrees: s.degrees, variables: const {'u', 'n'}));
          final env = Env();
          var u = readNumber(_u0.text);
          if (u == null) throw MathError(fr ? 'Premier terme invalide' : 'Invalid first term', '');
          var sum = 0.0;
          for (var k = n0; k <= n; k++) {
            if (terms.length < 200) terms.add(u!);
            sum += u!;
            if (k == n) break;
            env.v['u'] = u;
            env.v['n'] = k.toDouble();
            u = f(env);
            if (!u.isFinite) break;
          }
          un = u;
          sn = sum;
          // point fixe
          if (terms.length > 30) {
            final a = terms[terms.length - 1], b = terms[terms.length - 2];
            if ((a - b).abs() < 1e-9 * m.max(1, a.abs())) {
              limitText = '${exactForm(_round(a))} (${fr ? 'point fixe' : 'fixed point'} : ℓ = f(ℓ))';
            }
          }
          steps.add('u${subscript('n+1')} = ${pretty(e).replaceAll('u', 'u${subscript('n')}')}');
      }
    } on MathError catch (e) {
      error = e.fr.isNotEmpty && fr ? e.fr : (e.en.isNotEmpty ? e.en : e.fr);
    } catch (e) {
      error = fr ? 'Expression invalide' : 'Invalid expression';
    }

    final kinds = [fr ? 'Arithmétique' : 'Arithmetic', fr ? 'Géométrique' : 'Geometric', fr ? 'Explicite u(n)' : 'Explicit u(n)', fr ? 'Récurrente' : 'Recursive'];
    return ModuleScaffold(
      title: fr ? 'Suites' : 'Sequences',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<int>(
              segments: [for (var i = 0; i < kinds.length; i++) ButtonSegment(value: i, label: Text(kinds[i]))],
              selected: {_kind},
              onSelectionChanged: (v) => setState(() => _kind = v.first),
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: FieldGrid(
              minItemWidth: 140,
              children: [
                if (_kind <= 1 || _kind == 3)
                  NumField(label: fr ? 'Premier terme u${subscript(_first.text.trim().isEmpty ? '0' : _first.text.trim())}' : 'First term', controller: _u0, onChanged: (_) => setState(() {})),
                if (_kind <= 1) NumField(label: _kind == 0 ? (fr ? 'Raison r' : 'Common difference r') : (fr ? 'Raison q' : 'Common ratio q'), controller: _r, onChanged: (_) => setState(() {})),
                if (_kind == 2)
                  TextField(controller: _expr, decoration: const InputDecoration(labelText: 'u(n) ='), onChanged: (_) => setState(() {})),
                if (_kind == 3)
                  TextField(controller: _rec, decoration: InputDecoration(labelText: fr ? 'u(n+1) = f(u, n)' : 'u(n+1) = f(u, n)', hintText: '0.5u + 2'), onChanged: (_) => setState(() {})),
                NumField(label: fr ? 'Premier indice' : 'First index', controller: _first, onChanged: (_) => setState(() {})),
                NumField(label: fr ? 'Rang n' : 'Rank n', controller: _n, onChanged: (_) => setState(() {})),
              ],
            ),
          ),
          if (error != null) ErrorNote(error, hint: fr ? 'Utilisez n dans u(n), u dans la relation de récurrence.' : 'Use n in u(n), u in the recurrence.'),
          if (error == null && un != null) ...[
            SectionCard(
              title: fr ? 'Résultats' : 'Results',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ResultRow(label: 'u${subscript('$n')}', value: _f(un), emphasize: true),
                  ResultRow(label: fr ? 'Somme S (u${subscript('$n0')} à u${subscript('$n')})' : 'Sum S (u${subscript('$n0')} to u${subscript('$n')})', value: _f(sn!)),
                  if (monotony != null) ResultRow(label: fr ? 'Sens de variation' : 'Monotonicity', value: monotony),
                  if (limitText != null) ResultRow(label: fr ? 'Limite' : 'Limit', value: limitText),
                  StepsView(steps, initiallyExpanded: true),
                ],
              ),
            ),
            SectionCard(
              title: fr ? 'Représentation' : 'Plot',
              child: SizedBox(height: 220, child: CustomPaint(painter: _TermsPainter(terms, n0, theme))),
            ),
            SectionCard(
              title: fr ? 'Termes' : 'Terms',
              child: Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  for (var k = 0; k < m.min(terms.length, 60); k++)
                    Text('u${subscript('${n0 + k}')} = ${formatNumber(terms[k], digits: 6)}', style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  double _round(double v) {
    final r = (v * 1e8).roundToDouble() / 1e8;
    return r;
  }
}

class _TermsPainter extends CustomPainter {
  final List<double> t;
  final int n0;
  final ThemeData theme;
  _TermsPainter(this.t, this.n0, this.theme);

  @override
  void paint(Canvas c, Size s) {
    final vals = t.where((v) => v.isFinite).toList();
    if (vals.isEmpty) return;
    var lo = vals.reduce(m.min), hi = vals.reduce(m.max);
    if (lo > 0) lo = 0;
    if (hi < 0) hi = 0;
    if (hi == lo) hi = lo + 1;
    final pad = (hi - lo) * 0.08;
    lo -= pad;
    hi += pad;
    double x(int k) => 30 + k / m.max(1, t.length - 1) * (s.width - 44);
    double y(double v) => s.height - 18 - (v - lo) / (hi - lo) * (s.height - 30);
    final ink = theme.colorScheme.onSurfaceVariant;
    c.drawLine(Offset(30, y(0)), Offset(s.width, y(0)), Paint()..color = ink);
    c.drawLine(const Offset(30, 0), Offset(30, s.height - 18), Paint()..color = ink);
    for (var k = 0; k < t.length; k++) {
      if (!t[k].isFinite) continue;
      c.drawCircle(Offset(x(k), y(t[k])), t.length > 80 ? 2 : 3.5, Paint()..color = theme.colorScheme.primary);
    }
    void lbl(String sTxt, Offset o) {
      final tp = TextPainter(text: TextSpan(text: sTxt, style: TextStyle(color: ink, fontSize: 11)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, o);
    }

    lbl('$n0', Offset(x(0) - 4, s.height - 16));
    lbl('${n0 + t.length - 1}', Offset(x(t.length - 1) - 10, s.height - 16));
    lbl(formatNumber(hi - pad, digits: 4), const Offset(0, 0));
  }

  @override
  bool shouldRepaint(covariant _TermsPainter old) => true;
}
