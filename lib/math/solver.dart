/// Résolution d'équations et d'inéquations.
///  * polynômes : formes exactes (degré 1, 2, racines rationnelles, Cardan
///    via déflation), racines complexes numériques sinon (valeurs propres
///    de la matrice compagnon par `data`, puis polissage de Newton) ;
///  * équations quelconques : recherche numérique à toutes les échelles,
///    solutions générales pour les équations périodiques ;
///  * inéquations : intervalles exacts quand c'est possible.
library;

import 'dart:math' as m;

import 'package:data/polynomial.dart' as dp;
import 'package:data/type.dart' as dt;

import 'ast.dart';
import 'complex.dart';
import 'evaluator.dart';
import 'numeric.dart' as numeric;
import 'parser.dart';
import 'printer.dart';
import 'simplify.dart';

class PolyRoot {
  final Complex value;
  final String exact;
  final int multiplicity;
  const PolyRoot(this.value, this.exact, [this.multiplicity = 1]);
  bool get isReal => value.im.abs() < 1e-9;
}

class PolySolution {
  final List<double> coeffs; // a0 … an
  final List<PolyRoot> roots;
  final List<String> steps;
  const PolySolution(this.coeffs, this.roots, this.steps);
  int get degree => coeffs.length - 1;
  List<PolyRoot> get realRoots => roots.where((r) => r.isReal).toList();
}

String polyToString(List<double> c, [String v = 'x']) {
  Expr? e;
  for (var i = c.length - 1; i >= 0; i--) {
    if (c[i] == 0) continue;
    Expr term = i == 0
        ? Num(c[i].abs())
        : (i == 1 ? Sym(v) : Bin(Op.pow, Sym(v), Num(i.toDouble())));
    if (i > 0 && c[i].abs() != 1) term = Bin(Op.mul, Num(c[i].abs()), term);
    if (e == null) {
      e = c[i] < 0 ? Neg(term) : term;
    } else {
      e = Bin(c[i] < 0 ? Op.sub : Op.add, e, term);
    }
  }
  return pretty(e ?? const Num(0));
}

Complex _hornerC(List<double> c, Complex z) {
  var r = Complex.zero;
  for (var i = c.length - 1; i >= 0; i--) {
    r = r * z + Complex(c[i]);
  }
  return r;
}

/// Résout a0 + a1 x + … + an xⁿ = 0.
PolySolution solvePolynomial(List<double> coeffs, {bool french = true}) {
  var c = [...coeffs];
  while (c.length > 1 && c.last.abs() < 1e-14) {
    c.removeLast();
  }
  final steps = <String>[];
  final n = c.length - 1;
  String t(String fr, String en) => french ? fr : en;
  steps.add('P(x) = ${polyToString(c)} = 0');
  if (n <= 0) {
    steps.add(c[0] == 0
        ? t('0 = 0 : tout réel est solution.', '0 = 0: every real number is a solution.')
        : t('Équation impossible.', 'No solution.'));
    return PolySolution(c, const [], steps);
  }
  final roots = <PolyRoot>[];

  // racine nulle : x^k en facteur
  var k0 = 0;
  while (c.length > 1 && c[0] == 0) {
    c = c.sublist(1);
    k0++;
  }
  if (k0 > 0) {
    roots.add(PolyRoot(Complex.zero, '0', k0));
    steps.add(t('x${k0 > 1 ? superscript('$k0') : ''} est en facteur : 0 est racine'
        '${k0 > 1 ? ' (multiplicité $k0)' : ''}.',
        'x${k0 > 1 ? superscript('$k0') : ''} is a factor: 0 is a root.'));
  }

  // racines rationnelles (coefficients entiers)
  final ints = _toIntegerCoeffs(c);
  if (ints != null && c.length > 3) {
    final found = <(int, int)>[];
    var poly = ints;
    var changed = true;
    while (changed && poly.length > 3) {
      changed = false;
      for (final (p, q) in _rationalCandidates(poly.first, poly.last)) {
        if (_evalRational(poly, p, q) == BigInt.zero) {
          found.add((p, q));
          poly = _deflateRational(poly, p, q);
          changed = true;
          break;
        }
      }
    }
    if (found.isNotEmpty) {
      steps.add(t('Racines rationnelles (théorème des racines rationnelles) : ',
              'Rational roots (rational root theorem): ') +
          found.map((r) => _fracStr(r.$1, r.$2)).join(' ; '));
      for (final (p, q) in found) {
        roots.add(PolyRoot(Complex(p / q), _fracStr(p, q)));
      }
      c = [for (final v in poly) v.toDouble()];
      steps.add('${t('Après factorisation : ', 'After factoring: ')}${polyToString(c)} = 0');
    }
  }

  final d = c.length - 1;
  if (d == 1) {
    final r = -c[0] / c[1];
    steps.add('x = −(${formatNumber(c[0])})/${formatNumber(c[1])} = ${exactForm(r)}');
    roots.add(PolyRoot(Complex(r), exactForm(r)));
  } else if (d == 2) {
    roots.addAll(_quadratic(c[2], c[1], c[0], steps, french));
  } else if (d >= 3) {
    steps.add(t(
        'Degré $d : racines numériques (matrice compagnon + Newton).',
        'Degree $d: numerical roots (companion matrix + Newton).'));
    for (final z in _numericRoots(c)) {
      final zc = z.cleaned(1e-9);
      roots.add(PolyRoot(zc, _complexExact(zc)));
    }
  }

  // regroupement des racines multiples
  final merged = <PolyRoot>[];
  for (final r in roots) {
    final i = merged.indexWhere((o) => (o.value - r.value).abs < 1e-7);
    if (i >= 0) {
      final o = merged[i];
      merged[i] = PolyRoot(o.value, o.exact, o.multiplicity + r.multiplicity);
    } else {
      merged.add(r);
    }
  }
  merged.sort((a, b) {
    if (a.isReal != b.isReal) return a.isReal ? -1 : 1;
    final c1 = a.value.re.compareTo(b.value.re);
    return c1 != 0 ? c1 : a.value.im.compareTo(b.value.im);
  });
  return PolySolution(coeffs, merged, steps);
}

List<PolyRoot> _quadratic(double a, double b, double c, List<String> steps, bool fr) {
  final delta = b * b - 4 * a * c;
  final dStr = exactForm(delta);
  steps.add('Δ = b² − 4ac = (${formatNumber(b)})² − 4×(${formatNumber(a)})×(${formatNumber(c)}) = $dStr');
  if (delta.abs() < 1e-13 * m.max(1, b * b)) {
    final r = -b / (2 * a);
    steps.add(fr
        ? 'Δ = 0 : une racine double x₀ = −b/(2a) = ${exactForm(r)}'
        : 'Δ = 0: one double root x₀ = −b/(2a) = ${exactForm(r)}');
    return [PolyRoot(Complex(r), exactForm(r), 2)];
  }
  final sq = m.sqrt(delta.abs());
  final ex = _quadExact(a, b, delta);
  if (delta > 0) {
    // formule stable numériquement
    final q = -0.5 * (b + (b >= 0 ? sq : -sq));
    final x1 = q / a, x2 = c / q;
    final lo = m.min(x1, x2), hi = m.max(x1, x2);
    steps.add(fr
        ? 'Δ > 0 : deux racines réelles x = (−b ± √Δ)/(2a)'
        : 'Δ > 0: two real roots x = (−b ± √Δ)/(2a)');
    steps.add('x₁ = ${ex?.$1 ?? exactForm(lo)} ≈ ${formatNumber(lo)}');
    steps.add('x₂ = ${ex?.$2 ?? exactForm(hi)} ≈ ${formatNumber(hi)}');
    return [
      PolyRoot(Complex(lo), ex?.$1 ?? exactForm(lo)),
      PolyRoot(Complex(hi), ex?.$2 ?? exactForm(hi)),
    ];
  }
  final re = -b / (2 * a), im = sq / (2 * a).abs();
  steps.add(fr
      ? 'Δ < 0 : pas de racine réelle ; deux racines complexes conjuguées x = (−b ± i√(−Δ))/(2a)'
      : 'Δ < 0: no real root; two complex conjugate roots x = (−b ± i√(−Δ))/(2a)');
  final z1 = Complex(re, -im), z2 = Complex(re, im);
  steps.add('z₁ = ${ex?.$1 ?? _complexExact(z1)}');
  steps.add('z₂ = ${ex?.$2 ?? _complexExact(z2)}');
  return [
    PolyRoot(z1, ex?.$1 ?? _complexExact(z1)),
    PolyRoot(z2, ex?.$2 ?? _complexExact(z2)),
  ];
}

/// Forme exacte (−b ± k√r)/(2a) simplifiée, coefficients entiers seulement.
(String, String)? _quadExact(double a, double b, double delta) {
  bool isInt(double v) => v == v.roundToDouble() && v.abs() < 1e9;
  if (!isInt(a) || !isInt(b) || !isInt(delta)) {
    // coefficients rationnels : on multiplie par le dénominateur commun
    final ra = niceRational(a), rb = niceRational(b);
    if (ra == null || rb == null) return null;
    final l = _lcm(ra.$2, rb.$2);
    if (l == 1 || l > 1000) return null;
    final c = (b * b - delta) / (4 * a);
    final rc = niceRational(c);
    if (rc == null) return null;
    final l2 = _lcm(l, rc.$2);
    if (l2 > 1000) return null;
    return _quadExact(a * l2, b * l2, delta * l2 * l2);
  }
  final ai = a.toInt(), bi = b.toInt(), di = delta.toInt();
  final neg = di < 0;
  var k = 1, r = di.abs();
  for (var d = 2; d * d <= r; d++) {
    while (r % (d * d) == 0) {
      r ~/= d * d;
      k *= d;
    }
  }
  var den = 2 * ai;
  var p = -bi;
  var q = k;
  var g = _gcd(_gcd(p.abs(), q), den.abs());
  if (g == 0) g = 1;
  p ~/= g;
  q ~/= g;
  den ~/= g;
  if (den < 0) {
    den = -den;
    p = -p;
  }
  final i = neg ? 'i' : '';
  if (r == 1 && !neg) {
    // racines rationnelles
    final x1 = (p - q) / den, x2 = (p + q) / den;
    return (exactForm(m.min(x1, x2)), exactForm(m.max(x1, x2)));
  }
  final rad = r == 1 ? '' : '√$r';
  var term = '${q == 1 ? '' : '$q'}$i$rad';
  if (term.isEmpty) term = '1';
  String one(String sign) {
    final numer = p == 0 ? (sign == '−' ? '−$term' : term) : '$p $sign $term';
    final n2 = numer.replaceAll('-', '−');
    if (den == 1) return n2;
    return p == 0 ? '$n2/$den' : '($n2)/$den';
  }

  return (one('−'), one('+'));
}

int _gcd(int a, int b) {
  while (b != 0) {
    final t = a % b;
    a = b;
    b = t;
  }
  return a.abs();
}

int _lcm(int a, int b) => a ~/ _gcd(a, b) * b;

String _complexExact(Complex z) {
  if (z.im.abs() < 1e-9) return exactForm(z.re);
  final re = z.re.abs() < 1e-12 ? '' : exactForm(z.re);
  final imAbs = z.im.abs();
  final ims = (imAbs - 1).abs() < 1e-12 ? 'i' : '${exactForm(imAbs)}i';
  if (re.isEmpty) return z.im < 0 ? '−$ims' : ims;
  return '$re ${z.im < 0 ? '−' : '+'} $ims';
}

String formatComplex(Complex z, {int digits = 10}) {
  final c = z.cleaned(1e-12);
  if (c.isNaN) return 'indéfini';
  if (c.im == 0) return formatNumber(c.re, digits: digits);
  final ims = c.im.abs() == 1 ? 'i' : '${formatNumber(c.im.abs(), digits: digits)}i';
  if (c.re == 0) return c.im < 0 ? '−$ims' : ims;
  return '${formatNumber(c.re, digits: digits)} ${c.im < 0 ? '−' : '+'} $ims';
}

String formatComplexExact(Complex z) => _complexExact(z.cleaned(1e-12));

List<Complex> _numericRoots(List<double> c) {
  final p = dp.Polynomial<double>.fromList(dt.DataType.float, c);
  final raw = p.roots;
  final out = <Complex>[];
  for (final r in raw) {
    var z = Complex(r.real.toDouble(), r.imaginary.toDouble());
    // polissage de Newton dans ℂ
    for (var i = 0; i < 50; i++) {
      final fz = _hornerC(c, z);
      final dc = [for (var k = 1; k < c.length; k++) c[k] * k];
      final dfz = _hornerC(dc, z);
      if (dfz.abs == 0) break;
      final step = fz / dfz;
      z = z - step;
      if (step.abs < 1e-15 * m.max(1, z.abs)) break;
    }
    out.add(z);
  }
  return out;
}

List<int>? _toIntegerCoeffs(List<double> c) {
  var l = 1;
  for (final v in c) {
    final r = niceRational(v);
    if (r == null) return null;
    l = _lcm(l, r.$2);
    if (l > 100000) return null;
  }
  final out = [for (final v in c) (v * l).round()];
  if (out.any((v) => v.abs() > 1e12)) return null;
  return out;
}

Iterable<(int, int)> _rationalCandidates(int a0, int an) sync* {
  List<int> divisors(int n) {
    n = n.abs();
    if (n == 0) return [1];
    final d = <int>[];
    for (var i = 1; i * i <= n && i < 100000; i++) {
      if (n % i == 0) {
        d.add(i);
        if (i != n ~/ i) d.add(n ~/ i);
      }
    }
    return d..sort();
  }

  final ps = divisors(a0), qs = divisors(an);
  final seen = <String>{};
  for (final q in qs) {
    for (final p in ps) {
      final g = _gcd(p, q);
      final pp = p ~/ g, qq = q ~/ g;
      for (final s in [pp, -pp]) {
        if (seen.add('$s/$qq')) yield (s, qq);
      }
    }
  }
}

/// q^n · P(p/q) (entier exact).
BigInt _evalRational(List<int> c, int p, int q) {
  final n = c.length - 1;
  var s = BigInt.zero;
  for (var i = 0; i <= n; i++) {
    s += BigInt.from(c[i]) * BigInt.from(p).pow(i) * BigInt.from(q).pow(n - i);
  }
  return s;
}

/// Division exacte par (q x − p).
List<int> _deflateRational(List<int> c, int p, int q) {
  final n = c.length - 1;
  final out = List<int>.filled(n, 0);
  var carry = 0;
  for (var i = n; i >= 1; i--) {
    final v = c[i] + carry;
    out[i - 1] = v ~/ q;
    carry = out[i - 1] * p;
  }
  return out;
}

String _fracStr(int p, int q) => q == 1 ? '$p'.replaceAll('-', '−') : '${p < 0 ? '−' : ''}${p.abs()}/$q';

// ===========================================================================
// Équations quelconques
// ===========================================================================

class EquationSolution {
  final List<double> roots;
  final List<String> display;
  final String? general;
  final PolySolution? polynomial;
  final List<String> steps;
  final bool allReals;
  const EquationSolution({
    this.roots = const [],
    this.display = const [],
    this.general,
    this.polynomial,
    this.steps = const [],
    this.allReals = false,
  });
}

/// Sépare « a = b » (ou « a » sous-entendu « = 0 »).
(Expr, Expr) parseEquation(String input) {
  final parts = input.split('=');
  if (parts.length > 2) {
    throw const MathError('Un seul signe = attendu', 'A single = sign expected');
  }
  final lhs = parse(parts[0]);
  final rhs = parts.length == 2 ? parse(parts[1]) : const Num(0);
  return (lhs, rhs);
}

EquationSolution solveEquation(String input,
    {String v = 'x', bool french = true, bool degrees = false, Map<String, double> params = const {}}) {
  final (lhs, rhs) = parseEquation(input);
  final f = simplify(sub(lhs, rhs));
  final steps = <String>['${pretty(lhs)} = ${pretty(rhs)}', '⇔ ${pretty(f)} = 0'];

  final coeffs = polynomialCoefficients(f, v);
  if (coeffs != null && coeffs.length >= 2 && coeffs.any((c) => c != 0)) {
    final ps = solvePolynomial(coeffs, french: french);
    final real = ps.realRoots;
    return EquationSolution(
      roots: [for (final r in real) r.value.re],
      display: [
        for (final r in ps.roots)
          '$v = ${r.exact}${r.multiplicity > 1 ? (french ? ' (double)' : ' (double)') : ''}',
      ],
      polynomial: ps,
      steps: [...steps, ...ps.steps],
    );
  }
  if (coeffs != null && coeffs.every((c) => c == 0)) {
    return EquationSolution(
      allReals: true,
      steps: [...steps, french ? 'Identité : tout réel est solution.' : 'Identity: every real is a solution.'],
    );
  }

  final fn = compile(f, MathContext(degrees: degrees, params: params, variables: {v}));
  final env = Env();
  double g(double x) {
    if (v == 'x') {
      env.x = x;
    } else {
      env.v[v] = x;
    }
    return fn(env);
  }

  final roots = <double>[];
  void addAll(List<double> rs) {
    for (final r in rs) {
      if (roots.every((o) => (o - r).abs() > 1e-8 * m.max(1, r.abs()))) roots.add(r);
    }
  }

  addAll(numeric.findRoots(g, -20, 20, samples: 8000));
  addAll(numeric.findRoots(g, -1000, 1000, samples: 20000));
  roots.sort();

  // périodicité (trigonométrie)
  String? general;
  final period = detectPeriod(g, degrees: degrees);
  if (period != null) {
    final inPeriod = roots.where((r) => r >= -1e-9 && r < period - 1e-9).toList();
    if (inPeriod.isNotEmpty) {
      final ps = degrees ? '${formatNumber(period)}°' : exactForm(period);
      general = inPeriod
          .map((r) => '$v = ${degrees ? '${formatNumber(r)}°' : exactForm(r)} + k·$ps')
          .join(french ? '  ou  ' : '  or  ');
      general += french ? ',  k ∈ ℤ' : ',  k ∈ ℤ';
    }
  }
  final shown = period != null
      ? roots.where((r) => r >= -1e-9 && r < period - 1e-9).toList()
      : roots.where((r) => r.abs() <= 50 || roots.length < 30).take(40).toList();
  steps.add(french
      ? 'Résolution numérique (balayage + méthode de Brent) : ${roots.length} solution(s) trouvée(s)'
      : 'Numerical solving (scan + Brent\'s method): ${roots.length} solution(s) found');
  return EquationSolution(
    roots: roots,
    display: [for (final r in shown) '$v = ${exactForm(r)}${exactForm(r) != formatNumber(r) ? ' ≈ ${formatNumber(r)}' : ''}'],
    general: general,
    steps: steps,
  );
}

/// Détecte une période T parmi les multiples usuels de π (ou de 180°).
double? detectPeriod(double Function(double) f, {bool degrees = false}) {
  final base = degrees ? 180.0 : m.pi;
  final candidates = [for (final k in [0.25, 1 / 3, 0.5, 2 / 3, 1.0, 1.5, 2.0, 3.0, 4.0, 6.0]) k * base];
  final rng = m.Random(7);
  final xs = [for (var i = 0; i < 12; i++) (rng.nextDouble() - 0.5) * 7];
  for (final t in candidates) {
    var ok = true;
    var count = 0;
    for (final x in xs) {
      final a = f(x), b = f(x + t);
      if (!a.isFinite || !b.isFinite) continue;
      count++;
      if ((a - b).abs() > 1e-9 * m.max(1, a.abs())) {
        ok = false;
        break;
      }
    }
    if (ok && count >= 6) return t;
  }
  return null;
}

// ===========================================================================
// Inéquations
// ===========================================================================

class Interval {
  final double a, b;
  final bool closedA, closedB;
  const Interval(this.a, this.b, this.closedA, this.closedB);

  String format(bool french) {
    String bound(double v) => v.isInfinite ? (v > 0 ? '+∞' : '−∞') : exactForm(v);
    if (a == b) return '{${bound(a)}}';
    if (french) {
      final l = closedA && a.isFinite ? '[' : ']';
      final r = closedB && b.isFinite ? ']' : '[';
      return '$l${bound(a)} ; ${bound(b)}$r';
    }
    final l = closedA && a.isFinite ? '[' : '(';
    final r = closedB && b.isFinite ? ']' : ')';
    return '$l${bound(a)}, ${bound(b)}$r';
  }
}

/// Résout f(x) [op] 0 avec op ∈ {<, <=, >, >=}.
List<Interval> solveInequality(double Function(double) f, String op) {
  bool pred(double x) {
    final y = f(x);
    if (!y.isFinite) return false;
    switch (op) {
      case '<':
        return y < 0;
      case '<=':
        return y <= 0;
      case '>':
        return y > 0;
      case '>=':
        return y >= 0;
    }
    return false;
  }

  // x = t/(1 − t²) : couvre toutes les échelles
  double xt(double t) => t / (1 - t * t);
  const n = 40000;
  final ts = [for (var i = 1; i < n; i++) -1 + 2 * i / n];
  // zoom dense sur [-50, 50] en plus
  final xs = <double>{
    for (final t in ts) xt(t),
    for (var i = 0; i <= 20000; i++) -50 + i * 100 / 20000,
  }.toList()
    ..sort();

  // points isolés : racines où pred vrai (≤, ≥)
  final out = <Interval>[];
  double refine(double lo, double hi, bool loVal) {
    for (var i = 0; i < 100; i++) {
      final mid = (lo + hi) / 2;
      if (mid == lo || mid == hi) break;
      if (pred(mid) == loVal) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final r = (lo + hi) / 2;
    final ex = exactSnap(r);
    return ex;
  }

  var inside = pred(xs.first);
  double start = double.negativeInfinity;
  var startClosed = false;
  for (var i = 1; i < xs.length; i++) {
    final v = pred(xs[i]);
    if (v != inside) {
      final bnd = refine(xs[i - 1], xs[i], inside);
      final fb = f(bnd);
      final atB = pred(bnd) ||
          ((op == '<=' || op == '>=') && fb.isFinite && fb.abs() < 1e-9);
      if (inside) {
        out.add(Interval(start, bnd, startClosed, atB));
      } else {
        start = bnd;
        startClosed = atB;
      }
      inside = v;
    }
  }
  if (inside) out.add(Interval(start, double.infinity, startClosed, false));

  // racines isolées pour ≤ / ≥ (ex. x² ≤ 0)
  if (op == '<=' || op == '>=') {
    final roots = numeric.findRoots(f, -50, 50, samples: 10000);
    for (final r in roots) {
      final rs = exactSnap(r);
      if (!out.any((iv) => (rs > iv.a || (rs == iv.a)) && (rs < iv.b || rs == iv.b))) {
        out.add(Interval(rs, rs, true, true));
      }
    }
    out.sort((a, b) => a.a.compareTo(b.a));
  }
  return out;
}

/// Arrondit une borne à sa valeur exacte probable (rationnel, π, √).
double exactSnap(double r) {
  final rr = niceRational(r);
  if (rr != null && rr.$2 <= 1000) return rr.$1 / rr.$2;
  final s = exactForm(r);
  final e = tryParse(s.replaceAll('−', '-'));
  if (e != null) {
    try {
      final v = evaluate(e);
      if ((v - r).abs() < 1e-9) return v;
    } catch (_) {}
  }
  return r;
}

String formatIntervals(List<Interval> ivs, bool french) {
  if (ivs.isEmpty) return '∅';
  if (ivs.length == 1 && ivs.first.a.isInfinite && ivs.first.b.isInfinite) return 'ℝ';
  return ivs.map((i) => i.format(french)).join(' ∪ ');
}

// ===========================================================================
// Systèmes non linéaires (Newton multi-départs)
// ===========================================================================

List<List<double>> solveNonlinearSystem(
  List<double Function(List<double>)> fs,
  int nVars, {
  int starts = 400,
}) {
  final rng = m.Random(42);
  final sols = <List<double>>[];
  for (var s = 0; s < starts; s++) {
    final scale = s < starts / 2 ? 5.0 : 50.0;
    var x = [for (var i = 0; i < nVars; i++) (rng.nextDouble() * 2 - 1) * scale];
    var ok = false;
    for (var it = 0; it < 80; it++) {
      final fx = [for (final f in fs) f(x)];
      if (fx.any((v) => !v.isFinite)) break;
      final norm = fx.fold(0.0, (a, b) => a + b * b);
      if (norm < 1e-26) {
        ok = true;
        break;
      }
      // jacobienne numérique
      final j = List.generate(fs.length, (_) => List.filled(nVars, 0.0));
      for (var k = 0; k < nVars; k++) {
        final h = 1e-7 * m.max(1, x[k].abs());
        final xp = [...x]..[k] += h;
        final xm = [...x]..[k] -= h;
        for (var i = 0; i < fs.length; i++) {
          j[i][k] = (fs[i](xp) - fs[i](xm)) / (2 * h);
        }
      }
      final dx = _solveDense(j, [for (final v in fx) -v]);
      if (dx == null) break;
      x = [for (var k = 0; k < nVars; k++) x[k] + dx[k]];
      if (dx.fold(0.0, (a, b) => a + b.abs()) < 1e-14) {
        final fx2 = [for (final f in fs) f(x)];
        ok = fx2.every((v) => v.abs() < 1e-9);
        break;
      }
    }
    if (!ok) continue;
    final snapped = [for (final v in x) exactSnap(v)];
    if (sols.every((o) => [for (var k = 0; k < nVars; k++) (o[k] - snapped[k]).abs()].any((d) => d > 1e-7))) {
      sols.add(snapped);
    }
  }
  sols.sort((a, b) {
    for (var k = 0; k < nVars; k++) {
      final c = a[k].compareTo(b[k]);
      if (c != 0) return c;
    }
    return 0;
  });
  return sols;
}

List<double>? _solveDense(List<List<double>> a, List<double> b) {
  final n = b.length;
  final mm = [for (var i = 0; i < n; i++) [...a[i], b[i]]];
  for (var c = 0; c < n; c++) {
    var p = c;
    for (var r = c + 1; r < n; r++) {
      if (mm[r][c].abs() > mm[p][c].abs()) p = r;
    }
    if (mm[p][c].abs() < 1e-14) return null;
    final t = mm[p];
    mm[p] = mm[c];
    mm[c] = t;
    for (var r = 0; r < n; r++) {
      if (r == c) continue;
      final f = mm[r][c] / mm[c][c];
      for (var k = c; k <= n; k++) {
        mm[r][k] -= f * mm[c][k];
      }
    }
  }
  return [for (var i = 0; i < n; i++) mm[i][n] / mm[i][i]];
}
