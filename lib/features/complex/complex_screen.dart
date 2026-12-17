import 'dart:math' as m;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/history.dart';
import '../../core/settings.dart';
import '../../math/ast.dart';
import '../../math/complex.dart';
import '../../math/evaluator.dart';
import '../../math/parser.dart';
import '../../math/printer.dart';
import '../../math/solver.dart' show formatComplexExact, formatComplex;
import '../../widgets/common.dart';

/// Nombres complexes : formes algébrique, trigonométrique, exponentielle,
/// conjugué, racines n-ièmes et plan d'Argand.
class ComplexScreen extends StatefulWidget {
  const ComplexScreen({super.key});

  @override
  State<ComplexScreen> createState() => _ComplexScreenState();
}

class _ComplexScreenState extends State<ComplexScreen> {
  /// Calcul de l'exemple à l'ouverture (sans l'ajouter à l'historique).
  bool _auto = false;

  final _z = TextEditingController(text: '(1 + i)^5 / (2 - i)');
  final _n = TextEditingController(text: '3');
  Complex? _val;
  List<Complex> _roots = const [];
  String? _error;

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

  @override
  void dispose() {
    _z.dispose();
    _n.dispose();
    super.dispose();
  }

  void _run() {
    final s = context.read<Settings>();
    setState(() {
      _error = null;
      try {
        final e = parse(_z.text);
        final z = evaluateComplex(e, MathContext(degrees: s.degrees)).cleaned(1e-12);
        if (!z.isFinite) throw const MathError('Résultat indéfini (division par 0 ?)', 'Undefined result (division by 0?)');
        _val = z;
        final n = int.tryParse(_n.text.trim()) ?? 0;
        _roots = n >= 2 && n <= 24 ? [for (final r in z.roots(n)) r.cleaned(1e-12)] : const [];
        if (!_auto) context.read<HistoryStore>().add('complex', _z.text, formatComplexExact(z));
      } on MathError catch (e) {
        _val = null;
        _error = e.message(s.fr);
      } catch (_) {
        _val = null;
        _error = s.fr ? 'Expression invalide' : 'Invalid expression';
      }
    });
  }

  String _angle(double t, bool deg) => deg ? '${formatNumber(t * 180 / m.pi, digits: 8)}°' : exactForm(t);

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final fr = s.fr;
    final z = _val;
    return ModuleScaffold(
      title: fr ? 'Nombres complexes' : 'Complex numbers',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: 'z',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _z,
                  style: const TextStyle(fontSize: 20),
                  decoration: InputDecoration(
                    labelText: fr ? 'Expression (i = unité imaginaire)' : 'Expression (i = imaginary unit)',
                    hintText: '3 + 4i, 2e^(iπ/3), sqrt(-4)',
                  ),
                  onSubmitted: (_) => _run(),
                ),
                const SizedBox(height: 12),
                ExampleChips(
                  examples: const ['3 + 4i', '(1 + i)^8', '2e^(iπ/3)', '(2 + 3i)(1 - i)', '1/(1 + i)', 'i^i', 'sqrt(-9)', 'ln(-1)'],
                  onPick: (e) {
                    _z.text = e;
                    _run();
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(width: 160, child: NumField(label: fr ? 'Racines n-ièmes, n =' : 'n-th roots, n =', controller: _n, onSubmitted: _run)),
                    FilledButton.icon(onPressed: _run, icon: const Icon(Icons.play_arrow_rounded), label: Text(fr ? 'Calculer' : 'Compute')),
                  ],
                ),
              ],
            ),
          ),
          if (_error != null) ErrorNote(_error!, hint: fr ? 'Écrivez i pour l\'unité imaginaire, ex. 2 - 3i.' : 'Write i for the imaginary unit, e.g. 2 - 3i.'),
          if (z != null) ...[
            SectionCard(
              title: fr ? 'Formes' : 'Forms',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ResultRow(label: fr ? 'Algébrique' : 'Algebraic', value: formatComplexExact(z), emphasize: true),
                  if (formatComplexExact(z) != formatComplex(z)) ResultRow(label: fr ? 'Décimale' : 'Decimal', value: formatComplex(z)),
                  ResultRow(label: 'Re(z)', value: exactForm(z.re)),
                  ResultRow(label: 'Im(z)', value: exactForm(z.im)),
                  ResultRow(label: '|z|', value: exactForm(z.abs)),
                  ResultRow(label: 'arg(z)', value: z.abs == 0 ? (fr ? 'non défini' : 'undefined') : _angle(z.arg, s.degrees)),
                  ResultRow(label: fr ? 'Conjugué z̄' : 'Conjugate z̄', value: formatComplexExact(z.conj)),
                  if (z.abs != 0) ...[
                    ResultRow(
                      label: fr ? 'Trigonométrique' : 'Trigonometric',
                      value: '${exactForm(z.abs)}(cos(${_angle(z.arg, s.degrees)}) + i·sin(${_angle(z.arg, s.degrees)}))',
                    ),
                    ResultRow(
                      label: fr ? 'Exponentielle' : 'Exponential',
                      value: '${exactForm(z.abs) == '1' ? '' : exactForm(z.abs)}e^(i·${exactForm(z.arg)})',
                    ),
                    ResultRow(label: '1/z', value: formatComplexExact((Complex.one / z).cleaned(1e-12))),
                  ],
                ],
              ),
            ),
            if (_roots.isNotEmpty)
              SectionCard(
                title: fr ? 'Racines ${_n.text}-ièmes de z' : '${_n.text}-th roots of z',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var k = 0; k < _roots.length; k++)
                      ResultRow(label: 'z${subscript('$k')}', value: formatComplexExact(_roots[k])),
                    Text(
                      fr
                          ? 'zₖ = |z|^(1/n)·e^(i(arg z + 2kπ)/n), k = 0…n−1'
                          : 'zₖ = |z|^(1/n)·e^(i(arg z + 2kπ)/n), k = 0…n−1',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            SectionCard(
              title: fr ? 'Plan complexe' : 'Complex plane',
              child: AspectRatio(
                aspectRatio: 1.3,
                child: CustomPaint(painter: _ArgandPainter(z, _roots, Theme.of(context))),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ArgandPainter extends CustomPainter {
  final Complex z;
  final List<Complex> roots;
  final ThemeData theme;
  _ArgandPainter(this.z, this.roots, this.theme);

  @override
  void paint(Canvas canvas, Size size) {
    final pts = [z, z.conj, ...roots];
    var r = pts.fold<double>(1, (a, p) => m.max(a, m.max(p.re.abs(), p.im.abs())));
    r *= 1.25;
    final s = m.min(size.width, size.height) / 2 / r;
    final c = Offset(size.width / 2, size.height / 2);
    Offset at(Complex p) => c + Offset(p.re * s, -p.im * s);
    final axis = Paint()
      ..color = theme.colorScheme.onSurfaceVariant
      ..strokeWidth = 1.2;
    final grid = Paint()..color = theme.colorScheme.outlineVariant;
    final step = _nice(r / 4);
    for (var k = -20; k <= 20; k++) {
      final v = k * step;
      if (v.abs() > r * 1.6) continue;
      canvas.drawLine(Offset(c.dx + v * s, 0), Offset(c.dx + v * s, size.height), grid);
      canvas.drawLine(Offset(0, c.dy - v * s), Offset(size.width, c.dy - v * s), grid);
    }
    canvas.drawLine(Offset(0, c.dy), Offset(size.width, c.dy), axis);
    canvas.drawLine(Offset(c.dx, 0), Offset(c.dx, size.height), axis);
    _text(canvas, 'Re', Offset(size.width - 22, c.dy + 4));
    _text(canvas, 'Im', Offset(c.dx + 6, 4));

    // cercle des racines
    if (roots.isNotEmpty) {
      final rr = roots.first.abs * s;
      canvas.drawCircle(c, rr, Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFF388C46).withValues(alpha: 0.5)
        ..strokeWidth = 1.2);
      final path = Path()..addPolygon([for (final p in roots) at(p)], true);
      canvas.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFF388C46)
        ..strokeWidth = 1.5);
      for (var k = 0; k < roots.length; k++) {
        canvas.drawCircle(at(roots[k]), 5, Paint()..color = const Color(0xFF388C46));
        _text(canvas, 'z${subscript('$k')}', at(roots[k]) + const Offset(6, -16));
      }
    }
    // vecteur z et conjugué
    final zc = const Color(0xFFD9473A);
    canvas.drawLine(c, at(z), Paint()
      ..color = zc
      ..strokeWidth = 2.5);
    canvas.drawCircle(at(z), 6, Paint()..color = zc);
    _text(canvas, 'z', at(z) + const Offset(8, -18), color: zc);
    if (!z.isReal) {
      canvas.drawCircle(at(z.conj), 5, Paint()..color = const Color(0xFF2D70B3));
      _text(canvas, 'z̄', at(z.conj) + const Offset(8, 2), color: const Color(0xFF2D70B3));
    }
    // angle
    if (z.abs > 0) {
      final rad = 28.0;
      canvas.drawArc(Rect.fromCircle(center: c, radius: rad), 0, -z.arg, false, Paint()
        ..style = PaintingStyle.stroke
        ..color = zc.withValues(alpha: 0.7)
        ..strokeWidth = 1.5);
    }
  }

  double _nice(double v) {
    final p = m.pow(10, (m.log(v) / m.ln10).floor()).toDouble();
    final f = v / p;
    return (f < 1.5 ? 1 : (f < 3.5 ? 2 : (f < 7.5 ? 5 : 10))) * p;
  }

  void _text(Canvas canvas, String s, Offset at, {Color? color}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: color ?? theme.colorScheme.onSurface, fontSize: 13, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  @override
  bool shouldRepaint(covariant _ArgandPainter old) => old.z != z || old.roots != roots || old.theme != theme;
}
