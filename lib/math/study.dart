/// Étude de fonction complète : domaine, parité, périodicité, limites,
/// asymptotes, dérivées, extremums, points d'inflexion, tableau de
/// variations et de signes.
library;

import 'dart:math' as m;

import 'ast.dart';
import 'derivative.dart';
import 'evaluator.dart';
import 'numeric.dart' as numeric;
import 'printer.dart';
import 'simplify.dart';
import 'solver.dart';

enum Parity { even, odd, none }

class CriticalPoint {
  final double x, y;
  final String kind; // 'max', 'min', 'flat'
  const CriticalPoint(this.x, this.y, this.kind);
}

class Asymptote {
  final String kind; // 'vertical', 'horizontal', 'oblique'
  final double a, b; // vertical : x = a ; horizontale : y = b ; oblique : y = ax + b
  final String side; // '+∞', '−∞', 'both' ou côté de la verticale
  const Asymptote(this.kind, this.a, this.b, this.side);

  String describe() {
    switch (kind) {
      case 'vertical':
        return 'x = ${exactForm(a)}';
      case 'horizontal':
        return 'y = ${exactForm(b)}${side == 'both' ? '' : ' (en $side)'}';
      default:
        final bs = b == 0 ? '' : (b > 0 ? ' + ${exactForm(b)}' : ' − ${exactForm(-b)}');
        final as = a == 1 ? 'x' : (a == -1 ? '−x' : '${exactForm(a)}x');
        return 'y = $as$bs${side == 'both' ? '' : ' (en $side)'}';
    }
  }
}

/// Une colonne du tableau de variations.
class VariationPoint {
  final double x;
  final double? y; // null : valeur interdite
  final String label; // limite affichée
  const VariationPoint(this.x, this.y, this.label);
}

class FunctionStudy {
  final Expr f;
  final Expr? d1, d2;
  final String domain;
  final List<(double, double)> domainIntervals;
  final List<double> excluded;
  final Parity parity;
  final double? period;
  final double? yIntercept;
  final List<double> roots;
  final List<CriticalPoint> extrema;
  final List<(double, double)> inflections;
  final List<Asymptote> asymptotes;
  final double limNegInf, limPosInf;
  final List<VariationPoint> table;
  final List<int> arrows; // +1 croissante, -1 décroissante, 0 constante
  final List<int> signs; // signe de f entre racines
  final List<double> signPoints;
  final double xMin, xMax;

  const FunctionStudy({
    required this.f,
    required this.d1,
    required this.d2,
    required this.domain,
    required this.domainIntervals,
    required this.excluded,
    required this.parity,
    required this.period,
    required this.yIntercept,
    required this.roots,
    required this.extrema,
    required this.inflections,
    required this.asymptotes,
    required this.limNegInf,
    required this.limPosInf,
    required this.table,
    required this.arrows,
    required this.signs,
    required this.signPoints,
    required this.xMin,
    required this.xMax,
  });
}

String formatLimit(double v) {
  if (v.isNaN) return '∄';
  if (v == double.infinity) return '+∞';
  if (v == double.negativeInfinity) return '−∞';
  return exactForm(v);
}

FunctionStudy studyFunction(Expr f,
    {MathContext ctx = const MathContext(), double xMin = -10, double xMax = 10}) {
  final fs = simplify(f);
  Expr? d1, d2;
  try {
    d1 = simplify(differentiate(fs, 'x'));
    d2 = simplify(differentiate(d1, 'x'));
  } catch (_) {}
  final fn = compile(fs, ctx);
  final env = Env();
  double F(double x) {
    env.x = x;
    return fn(env);
  }

  double Function(double)? dd1, dd2;
  if (d1 != null) {
    final c1 = compile(d1, ctx), e1 = Env();
    dd1 = (x) {
      e1.x = x;
      return c1(e1);
    };
  }
  if (d2 != null) {
    final c2 = compile(d2, ctx), e2 = Env();
    dd2 = (x) {
      e2.x = x;
      return c2(e2);
    };
  }
  dd1 ??= (x) => numeric.derivative(F, x);
  dd2 ??= (x) => numeric.derivative(F, x, order: 2);

  // ----- parité, période -----
  final rng = m.Random(3);
  var even = true, odd = true, tested = 0;
  for (var i = 0; i < 20; i++) {
    final x = (rng.nextDouble() * 2 - 1) * 8 + 0.1;
    final a = F(x), b = F(-x);
    if (!a.isFinite || !b.isFinite) {
      if (a.isFinite != b.isFinite) {
        even = false;
        odd = false;
      }
      continue;
    }
    tested++;
    final tol = 1e-9 * m.max(1, a.abs());
    if ((a - b).abs() > tol) even = false;
    if ((a + b).abs() > tol) odd = false;
  }
  final parity = tested < 3 ? Parity.none : (even ? Parity.even : (odd ? Parity.odd : Parity.none));
  final period = detectPeriod(F, degrees: ctx.degrees);

  var lo = xMin, hi = xMax;
  if (period != null) {
    lo = -period;
    hi = 2 * period;
  }

  // ----- domaine -----
  final excluded = <double>[];
  final domainIv = <(double, double)>[];
  {
    final ivs = solveInequality((x) => F(x).isFinite ? -1 : 1, '<');
    for (final iv in ivs) {
      if (iv.a == iv.b) continue;
      domainIv.add((iv.a, iv.b));
    }
    // points isolés exclus (pôles) : zéros des dénominateurs
    for (final den in _denominators(fs)) {
      try {
        final dc = compile(den, ctx), de = Env();
        final zs = numeric.findRoots((x) {
          de.x = x;
          return dc(de);
        }, lo, hi, samples: 4000);
        for (final z in zs) {
          final zz = exactSnap(z);
          if (!F(zz).isFinite && excluded.every((e) => (e - zz).abs() > 1e-9)) excluded.add(zz);
        }
      } catch (_) {}
    }
    excluded.sort();
  }
  String domain;
  if (domainIv.length == 1 && domainIv.first.$1.isInfinite && domainIv.first.$2.isInfinite) {
    domain = 'ℝ';
  } else if (domainIv.isEmpty) {
    domain = '∅';
  } else {
    domain = domainIv
        .map((iv) => Interval(iv.$1, iv.$2, F(iv.$1).isFinite, F(iv.$2).isFinite).format(true))
        .join(' ∪ ');
  }
  if (excluded.isNotEmpty) {
    if (period != null && excluded.length >= 2) {
      final first = excluded.where((e) => e >= 0).toList();
      if (first.isNotEmpty) {
        final gap = excluded.length > 1 ? excluded[1] - excluded[0] : period;
        domain = '$domain \\ {${exactForm(first.first)} + k${exactForm(gap)}, k ∈ ℤ}';
      }
    } else {
      domain = '$domain \\ {${excluded.map(exactForm).join(' ; ')}}';
    }
  }

  bool inDomain(double x) => F(x).isFinite;

  // ----- racines, extremums, inflexions -----
  final roots = [for (final r in numeric.findRoots(F, lo, hi, samples: 6000)) exactSnap(r)];
  final crit = <CriticalPoint>[];
  for (final c in numeric.findRoots(dd1, lo, hi, samples: 6000)) {
    final x = exactSnap(c);
    if (!inDomain(x)) continue;
    final h = 1e-4 * m.max(1, x.abs());
    final l = dd1(x - h), r = dd1(x + h);
    String kind;
    if (l > 0 && r < 0) {
      kind = 'max';
    } else if (l < 0 && r > 0) {
      kind = 'min';
    } else {
      kind = 'flat';
    }
    crit.add(CriticalPoint(x, _clean(F(x)), kind));
  }
  final infl = <(double, double)>[];
  for (final c in numeric.findRoots(dd2, lo, hi, samples: 6000)) {
    final x = exactSnap(c);
    if (!inDomain(x)) continue;
    final h = 1e-4 * m.max(1, x.abs());
    final l = dd2(x - h), r = dd2(x + h);
    if (l * r < 0) infl.add((x, _clean(F(x))));
  }

  // ----- limites et asymptotes -----
  final limNeg = numeric.limit(F, double.negativeInfinity);
  final limPos = numeric.limit(F, double.infinity);
  final asym = <Asymptote>[];
  for (final e in excluded) {
    final l = numeric.limit(F, e, side: -1), r = numeric.limit(F, e, side: 1);
    if (l.isInfinite || r.isInfinite) asym.add(Asymptote('vertical', e, 0, 'both'));
  }
  // bornes finies du domaine (ex. ln en 0⁺)
  for (final iv in domainIv) {
    for (final (b, side) in [(iv.$1, 1), (iv.$2, -1)]) {
      if (b.isInfinite) continue;
      final lim = numeric.limit(F, b, side: side);
      if (lim.isInfinite && asym.every((a) => a.kind != 'vertical' || (a.a - b).abs() > 1e-9)) {
        asym.add(Asymptote('vertical', exactSnap(b), 0, side > 0 ? '${exactForm(b)}⁺' : '${exactForm(b)}⁻'));
      }
    }
  }
  void horizontalOrOblique(double lim, double dir, String side) {
    if (lim.isFinite) {
      asym.add(Asymptote('horizontal', 0, exactSnap(lim), side));
    } else if (lim.isInfinite) {
      final a = numeric.limit((x) => F(x) / x, dir);
      if (a.isFinite && a.abs() > 1e-9) {
        final b = numeric.limit((x) => F(x) - a * x, dir);
        if (b.isFinite) asym.add(Asymptote('oblique', exactSnap(a), exactSnap(b), side));
      }
    }
  }

  if (domainIv.isNotEmpty && domainIv.first.$1.isInfinite) {
    horizontalOrOblique(limNeg, double.negativeInfinity, '−∞');
  }
  if (domainIv.isNotEmpty && domainIv.last.$2.isInfinite) {
    horizontalOrOblique(limPos, double.infinity, '+∞');
  }
  // fusion des asymptotes identiques des deux côtés
  final merged = <Asymptote>[];
  for (final a in asym) {
    final i = merged.indexWhere((o) => o.kind == a.kind && o.a == a.a && o.b == a.b);
    if (i >= 0 && a.kind != 'vertical') {
      merged[i] = Asymptote(a.kind, a.a, a.b, 'both');
    } else if (i < 0) {
      merged.add(a);
    }
  }

  // ----- tableau de variations -----
  final pts = <double>{};
  final tableLo = period != null ? 0.0 : (domainIv.isEmpty ? lo : domainIv.first.$1);
  final tableHi = period ?? (domainIv.isEmpty ? hi : domainIv.last.$2);
  pts.add(tableLo);
  pts.add(tableHi);
  for (final iv in domainIv) {
    if (iv.$1 >= tableLo && iv.$1 <= tableHi) pts.add(iv.$1);
    if (iv.$2 >= tableLo && iv.$2 <= tableHi) pts.add(iv.$2);
  }
  for (final e in excluded) {
    if (e > tableLo && e < tableHi) pts.add(e);
  }
  for (final c in crit) {
    if (c.kind != 'flat' && c.x > tableLo && c.x < tableHi) pts.add(c.x);
  }
  final sorted = pts.toList()..sort();
  final table = <VariationPoint>[];
  final arrows = <int>[];
  for (var i = 0; i < sorted.length; i++) {
    final x = sorted[i];
    double? y;
    String label;
    if (x.isInfinite) {
      final l = x > 0 ? limPos : limNeg;
      label = formatLimit(l);
      y = l.isFinite ? l : null;
    } else if (inDomain(x) && !excluded.contains(x)) {
      y = _clean(F(x));
      label = exactForm(y);
    } else {
      final l = numeric.limit(F, x, side: -1), r = numeric.limit(F, x, side: 1);
      final ls = i == 0 ? '' : formatLimit(l);
      final rs = i == sorted.length - 1 ? '' : formatLimit(r);
      label = [ls, rs].where((s) => s.isNotEmpty).join(' ‖ ');
      y = null;
    }
    table.add(VariationPoint(x, y, label));
    if (i < sorted.length - 1) {
      final next = sorted[i + 1];
      final a = x.isInfinite ? next - 1e3 * m.max(1, next.abs()) : x;
      final b = next.isInfinite ? x + 1e3 * m.max(1, x.abs()) : next;
      final mid = (a + b) / 2;
      final d = dd1(mid);
      arrows.add(d.isNaN ? 0 : (d > 1e-12 ? 1 : (d < -1e-12 ? -1 : 0)));
    }
  }

  // ----- tableau de signes -----
  final sp = <double>{...roots, ...excluded}.where((x) => x >= lo && x <= hi).toList()..sort();
  final bounds = [double.negativeInfinity, ...sp, double.infinity];
  final signs = <int>[];
  for (var i = 0; i < bounds.length - 1; i++) {
    final a = bounds[i].isInfinite ? (bounds[i + 1].isInfinite ? -1.0 : bounds[i + 1] - 1) : bounds[i];
    final b = bounds[i + 1].isInfinite ? a + 2 : bounds[i + 1];
    final y = F((a + b) / 2);
    signs.add(y.isNaN ? 0 : (y > 0 ? 1 : (y < 0 ? -1 : 0)));
  }

  final y0 = F(0);
  return FunctionStudy(
    f: fs,
    d1: d1,
    d2: d2,
    domain: domain,
    domainIntervals: domainIv,
    excluded: excluded,
    parity: parity,
    period: period,
    yIntercept: y0.isFinite ? _clean(y0) : null,
    roots: roots,
    extrema: crit,
    inflections: infl,
    asymptotes: merged,
    limNegInf: limNeg,
    limPosInf: limPos,
    table: table,
    arrows: arrows,
    signs: signs,
    signPoints: sp,
    xMin: lo,
    xMax: hi,
  );
}

double _clean(double v) {
  if (v.abs() < 1e-12) return 0;
  final r = v.roundToDouble();
  return (v - r).abs() < 1e-10 * m.max(1, v.abs()) ? r : v;
}

/// Dénominateurs (et arguments de tan/cot/sec/csc) susceptibles de s'annuler.
List<Expr> _denominators(Expr e) {
  final out = <Expr>[];
  void walk(Expr e) {
    switch (e) {
      case Bin(:final op, :final a, :final b):
        if (op == Op.div && b.dependsOn('x')) out.add(b);
        if (op == Op.pow && a.dependsOn('x')) {
          final n = b is Num ? b.value : (b is Neg && b.e is Num ? -(b.e as Num).value : null);
          if (n != null && n < 0) out.add(a);
        }
        walk(a);
        walk(b);
      case Neg(:final e):
        walk(e);
      case Call(:final name, :final args):
        if (name == 'tan' || name == 'sec') out.add(Call('cos', args));
        if (name == 'cot' || name == 'csc') out.add(Call('sin', args));
        if (name == 'ln' || name == 'log') {
          // ln(u) : u = 0 au bord du domaine, géré par les bornes
        }
        args.forEach(walk);
      default:
        break;
    }
  }

  walk(e);
  return out;
}
