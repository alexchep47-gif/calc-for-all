import 'dart:math' as m;

import 'package:flutter/material.dart';

import '../../math/distributions.dart';
import '../../math/printer.dart';
import '../../math/special.dart' as sp;
import '../../widgets/common.dart';

class _Law {
  final String id, fr, en;
  final List<(String, String, String)> params; // (clé, libellé, défaut)
  final bool discrete;
  const _Law(this.id, this.fr, this.en, this.params, this.discrete);
}

const _laws = [
  _Law('normal', 'Normale N(μ, σ)', 'Normal N(μ, σ)', [('mu', 'μ', '0'), ('sigma', 'σ', '1')], false),
  _Law('binomial', 'Binomiale B(n, p)', 'Binomial B(n, p)', [('n', 'n', '10'), ('p', 'p', '0.5')], true),
  _Law('poisson', 'Poisson P(λ)', 'Poisson P(λ)', [('lambda', 'λ', '3')], true),
  _Law('geometric', 'Géométrique G(p)', 'Geometric G(p)', [('p', 'p', '0.2')], true),
  _Law('hyper', 'Hypergéométrique H(N, K, n)', 'Hypergeometric H(N, K, n)', [('N', 'N', '50'), ('K', 'K', '10'), ('n', 'n', '5')], true),
  _Law('uniform', 'Uniforme U([a, b])', 'Uniform U([a, b])', [('a', 'a', '0'), ('b', 'b', '1')], false),
  _Law('exponential', 'Exponentielle E(λ)', 'Exponential E(λ)', [('lambda', 'λ', '1')], false),
  _Law('student', 'Student T(ν)', 'Student T(ν)', [('nu', 'ν', '10')], false),
  _Law('chi2', 'Khi-deux χ²(k)', 'Chi-squared χ²(k)', [('k', 'k', '4')], false),
  _Law('fisher', 'Fisher F(d₁, d₂)', 'Fisher F(d₁, d₂)', [('d1', 'd₁', '5'), ('d2', 'd₂', '10')], false),
];

/// Probabilités : 10 lois usuelles, P(X ≤ x), P(X ≥ x), P(X = k),
/// P(a ≤ X ≤ b), quantiles, graphique ; dénombrement.
class ProbabilityScreen extends StatefulWidget {
  const ProbabilityScreen({super.key});

  @override
  State<ProbabilityScreen> createState() => _ProbabilityScreenState();
}

class _ProbabilityScreenState extends State<ProbabilityScreen> {
  _Law _law = _laws.first;
  final Map<String, TextEditingController> _p = {};
  final _a = TextEditingController(text: '-1');
  final _b = TextEditingController(text: '1');
  final _q = TextEditingController(text: '0.95');
  final _n = TextEditingController(text: '10');
  final _k = TextEditingController(text: '3');
  int _query = 2; // 0: ≤ b, 1: ≥ a, 2: a ≤ X ≤ b, 3: = a
  String? _error;

  @override
  void initState() {
    super.initState();
    _setLaw(_law);
  }

  void _setLaw(_Law l) {
    for (final c in _p.values) {
      c.dispose();
    }
    _p.clear();
    _law = l;
    for (final (k, _, d) in l.params) {
      _p[k] = TextEditingController(text: d);
    }
    if (l.discrete) {
      _a.text = '2';
      _b.text = '5';
      if (_query == 2) _query = 3;
    } else {
      _a.text = l.id == 'normal' || l.id == 'student' ? '-1' : '0';
      _b.text = l.id == 'normal' || l.id == 'student' ? '1' : '2';
      if (_query == 3) _query = 2;
    }
  }

  @override
  void dispose() {
    for (final c in [..._p.values, _a, _b, _q, _n, _k]) {
      c.dispose();
    }
    super.dispose();
  }

  Distribution? _dist(bool fr) {
    double? g(String k) => readNumber(_p[k]!.text);
    String bad(String l) => fr ? 'Paramètre $l invalide' : 'Invalid parameter $l';
    _error = null;
    try {
      switch (_law.id) {
        case 'normal':
          final mu = g('mu'), s = g('sigma');
          if (mu == null) throw bad('μ');
          if (s == null || s <= 0) throw fr ? 'σ doit être strictement positif' : 'σ must be positive';
          return NormalDist(mu, s);
        case 'binomial':
          final n = g('n'), p = g('p');
          if (n == null || n < 0 || n != n.roundToDouble() || n > 1e6) throw fr ? 'n doit être un entier naturel' : 'n must be a natural number';
          if (p == null || p < 0 || p > 1) throw fr ? 'p doit être entre 0 et 1' : 'p must be between 0 and 1';
          return BinomialDist(n.toInt(), p);
        case 'poisson':
          final l = g('lambda');
          if (l == null || l <= 0) throw fr ? 'λ doit être strictement positif' : 'λ must be positive';
          return PoissonDist(l);
        case 'geometric':
          final p = g('p');
          if (p == null || p <= 0 || p > 1) throw fr ? 'p doit être dans ]0 ; 1]' : 'p must be in (0, 1]';
          return GeometricDist(p);
        case 'hyper':
          final nn = g('N'), kk = g('K'), n = g('n');
          if (nn == null || kk == null || n == null || nn < 1 || kk < 0 || n < 0 || kk > nn || n > nn) {
            throw fr ? 'Il faut 0 ≤ K ≤ N et 0 ≤ n ≤ N (entiers)' : 'Need 0 ≤ K ≤ N and 0 ≤ n ≤ N (integers)';
          }
          return HypergeometricDist(nn.toInt(), kk.toInt(), n.toInt());
        case 'uniform':
          final a = g('a'), b = g('b');
          if (a == null || b == null || b <= a) throw fr ? 'Il faut a < b' : 'Need a < b';
          return UniformDist(a, b);
        case 'exponential':
          final l = g('lambda');
          if (l == null || l <= 0) throw fr ? 'λ doit être strictement positif' : 'λ must be positive';
          return ExponentialDist(l);
        case 'student':
          final nu = g('nu');
          if (nu == null || nu <= 0) throw fr ? 'ν doit être strictement positif' : 'ν must be positive';
          return StudentDist(nu);
        case 'chi2':
          final k = g('k');
          if (k == null || k <= 0) throw fr ? 'k doit être strictement positif' : 'k must be positive';
          return ChiSquaredDist(k);
        case 'fisher':
          final d1 = g('d1'), d2 = g('d2');
          if (d1 == null || d2 == null || d1 <= 0 || d2 <= 0) throw fr ? 'd₁ et d₂ doivent être strictement positifs' : 'd₁ and d₂ must be positive';
          return FisherDist(d1, d2);
      }
    } on String catch (e) {
      _error = e;
    }
    return null;
  }

  String _p4(double v) => v.isNaN ? '—' : formatNumber(v, digits: 8);

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final theme = Theme.of(context);
    final d = _dist(fr);
    final a = readNumber(_a.text), b = readNumber(_b.text);
    double? prob;
    String? probLabel;
    (double, double)? shade;
    if (d != null) {
      switch (_query) {
        case 0:
          if (b != null) {
            prob = d.cdf(b);
            probLabel = 'P(X ≤ ${_p4(b)})';
            shade = (double.negativeInfinity, b);
          }
        case 1:
          if (a != null) {
            prob = d.discrete ? 1 - d.cdf(a.ceilToDouble() - 1) : 1 - d.cdf(a);
            probLabel = 'P(X ≥ ${_p4(a)})';
            shade = (a, double.infinity);
          }
        case 2:
          if (a != null && b != null) {
            prob = b < a ? 0 : d.between(a, b);
            probLabel = 'P(${_p4(a)} ≤ X ≤ ${_p4(b)})';
            shade = (a, b);
          }
        case 3:
          if (a != null) {
            prob = d.discrete ? d.pdf(a) : 0;
            probLabel = 'P(X = ${_p4(a)})';
            shade = (a, a);
          }
      }
    }
    final q = readNumber(_q.text);
    final quant = d != null && q != null && q > 0 && q < 1 ? d.inv(q) : null;

    return ModuleScaffold(
      title: fr ? 'Probabilités' : 'Probability',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: fr ? 'Loi' : 'Distribution',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _law.id,
                  items: [for (final l in _laws) DropdownMenuItem(value: l.id, child: Text(fr ? l.fr : l.en))],
                  onChanged: (v) => setState(() => _setLaw(_laws.firstWhere((l) => l.id == v))),
                ),
                const SizedBox(height: 12),
                FieldGrid(
                  minItemWidth: 120,
                  children: [
                    for (final (k, l, _) in _law.params)
                      NumField(key: ValueKey('${_law.id}$k'), label: l, controller: _p[k]!, onChanged: (_) => setState(() {})),
                  ],
                ),
              ],
            ),
          ),
          if (_error != null) ErrorNote(_error!),
          if (d != null) ...[
            SectionCard(
              title: fr ? 'Calcul de probabilité' : 'Probability',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (i, l) in [(0, 'P(X ≤ b)'), (1, 'P(X ≥ a)'), (2, 'P(a ≤ X ≤ b)'), if (d.discrete) (3, 'P(X = a)')])
                        ChoiceChip(label: Text(l), selected: _query == i, onSelected: (_) => setState(() => _query = i)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FieldGrid(children: [
                    if (_query != 0) NumField(label: 'a', controller: _a, onChanged: (_) => setState(() {})),
                    if (_query == 0 || _query == 2) NumField(label: 'b', controller: _b, onChanged: (_) => setState(() {})),
                  ]),
                  const SizedBox(height: 12),
                  if (prob != null) ResultRow(label: probLabel!, value: _p4(prob), emphasize: true),
                  SizedBox(height: 220, child: CustomPaint(painter: _DistPainter(d, shade, theme))),
                ],
              ),
            ),
            SectionCard(
              title: fr ? 'Caractéristiques & quantile' : 'Moments & quantile',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ResultRow(label: fr ? 'Espérance E(X)' : 'Mean E(X)', value: _p4(d.mean)),
                  ResultRow(label: 'V(X)', value: _p4(d.variance)),
                  ResultRow(label: 'σ(X)', value: _p4(d.sd)),
                  const SizedBox(height: 8),
                  Row(children: [
                    SizedBox(width: 140, child: NumField(label: fr ? 'Probabilité p' : 'Probability p', controller: _q, onChanged: (_) => setState(() {}))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: quant == null
                          ? Text(fr ? 'p doit être dans ]0 ; 1[' : 'p must be in (0, 1)')
                          : ResultRow(label: fr ? 'Quantile x tel que P(X ≤ x) = p' : 'Quantile: P(X ≤ x) = p', value: _p4(quant)),
                    ),
                  ]),
                ],
              ),
            ),
          ],
          _combinatorics(fr),
        ],
      ),
    );
  }

  Widget _combinatorics(bool fr) {
    final n = readNumber(_n.text), k = readNumber(_k.text);
    String r(double Function() f) {
      try {
        final v = f();
        return v.isFinite ? formatNumber(v, digits: 15) : '—';
      } catch (_) {
        return '—';
      }
    }

    final ok = n != null && k != null && n >= 0 && k >= 0 && n == n.roundToDouble() && k == k.roundToDouble();
    return SectionCard(
      title: fr ? 'Dénombrement' : 'Counting',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldGrid(children: [
            NumField(label: 'n', controller: _n, onChanged: (_) => setState(() {})),
            NumField(label: 'k', controller: _k, onChanged: (_) => setState(() {})),
          ]),
          const SizedBox(height: 8),
          if (!ok)
            Text(fr ? 'n et k doivent être des entiers naturels.' : 'n and k must be natural numbers.')
          else ...[
            ResultRow(label: fr ? 'Combinaisons C(n, k)' : 'Combinations C(n, k)', value: k > n ? '0' : r(() => sp.nCr(n, k))),
            ResultRow(label: fr ? 'Arrangements A(n, k)' : 'Permutations P(n, k)', value: k > n ? '0' : r(() => sp.nPr(n, k))),
            ResultRow(label: 'n!', value: r(() => sp.factorial(n))),
            ResultRow(label: fr ? 'k-listes nᵏ' : 'k-tuples nᵏ', value: r(() => m.pow(n, k).toDouble())),
            ResultRow(label: fr ? 'Combinaisons avec répétition' : 'Multisets', value: r(() => sp.nCr(n + k - 1, k))),
          ],
        ],
      ),
    );
  }

}

class _DistPainter extends CustomPainter {
  final Distribution d;
  final (double, double)? shade;
  final ThemeData theme;
  _DistPainter(this.d, this.shade, this.theme);

  @override
  void paint(Canvas c, Size s) {
    final ink = theme.colorScheme.onSurfaceVariant;
    final acc = theme.colorScheme.primary;
    double lo, hi;
    if (d.discrete) {
      lo = d.support.$1;
      hi = d.support.$2.isFinite ? d.support.$2 : d.inv(0.999);
      if (hi - lo > 80) {
        lo = m.max(lo, (d.mean - 4 * d.sd).floorToDouble());
        hi = (d.mean + 4 * d.sd).ceilToDouble();
      }
    } else {
      lo = d.support.$1.isFinite ? d.support.$1 : d.inv(0.0005);
      hi = d.support.$2.isFinite ? d.support.$2 : d.inv(0.9995);
      final pad = (hi - lo) * 0.05;
      lo -= pad;
      hi += pad;
    }
    if (!(hi > lo)) hi = lo + 1;
    double x(double v) => 12 + (v - lo) / (hi - lo) * (s.width - 24);
    final base = s.height - 22;
    var maxY = 0.0;
    if (d.discrete) {
      for (var k = lo; k <= hi; k++) {
        maxY = m.max(maxY, d.pdf(k));
      }
    } else {
      for (var i = 0; i <= 300; i++) {
        final v = d.pdf(lo + (hi - lo) * i / 300);
        if (v.isFinite) maxY = m.max(maxY, v);
      }
      maxY = m.min(maxY, 50);
    }
    if (maxY <= 0) return;
    double y(double v) => base - (v / maxY).clamp(0, 1.05) * (base - 12);
    c.drawLine(Offset(0, base), Offset(s.width, base), Paint()..color = ink);
    bool inShade(double v) => shade != null && v >= shade!.$1 - 1e-9 && v <= shade!.$2 + 1e-9;
    if (d.discrete) {
      final w = m.max(2.0, m.min(20.0, (s.width - 24) / (hi - lo + 1) * 0.6));
      for (var k = lo; k <= hi; k++) {
        c.drawLine(Offset(x(k), base), Offset(x(k), y(d.pdf(k))), Paint()
          ..color = inShade(k) ? acc : ink.withValues(alpha: 0.35)
          ..strokeWidth = w);
      }
    } else {
      final path = Path();
      final fill = Path();
      var started = false;
      for (var i = 0; i <= 400; i++) {
        final v = lo + (hi - lo) * i / 400;
        final p = d.pdf(v);
        final pt = Offset(x(v), y(p.isFinite ? p : maxY));
        if (!started) {
          path.moveTo(pt.dx, pt.dy);
          started = true;
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      if (shade != null) {
        final a = m.max(lo, shade!.$1), b = m.min(hi, shade!.$2);
        if (b > a) {
          fill.moveTo(x(a), base);
          for (var i = 0; i <= 200; i++) {
            final v = a + (b - a) * i / 200;
            final p = d.pdf(v);
            fill.lineTo(x(v), y(p.isFinite ? p : maxY));
          }
          fill.lineTo(x(b), base);
          fill.close();
          c.drawPath(fill, Paint()..color = acc.withValues(alpha: 0.3));
        }
      }
      c.drawPath(path, Paint()
        ..color = acc
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2);
    }
    void label(double v) {
      final tp = TextPainter(text: TextSpan(text: formatNumber(v, digits: 4), style: TextStyle(color: ink, fontSize: 11)), textDirection: TextDirection.ltr)..layout();
      tp.paint(c, Offset(x(v) - tp.width / 2, base + 4));
    }

    label(lo.isFinite ? (d.discrete ? lo : lo + (hi - lo) * 0.05) : 0);
    label(d.mean.isFinite && d.mean >= lo && d.mean <= hi ? d.mean : (lo + hi) / 2);
    label(d.discrete ? hi : hi - (hi - lo) * 0.05);
  }

  @override
  bool shouldRepaint(covariant _DistPainter old) => true;
}
