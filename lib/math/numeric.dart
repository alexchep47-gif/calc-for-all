/// Analyse numérique : intégration adaptative de Gauss–Kronrod (G7-K15),
/// racines par la méthode de Brent, recherche de toutes les racines sur un
/// intervalle, extremums, limites numériques.
library;

import 'dart:math' as m;

typedef F1 = double Function(double x);

const _xgk = [
  0.991455371120812639206854697526329,
  0.949107912342758524526189684047851,
  0.864864423359769072789712788640926,
  0.741531185599394439863864773280788,
  0.586087235467691130294144845693013,
  0.405845151377397166906606412076961,
  0.207784955007898467600689403773245,
  0.000000000000000000000000000000000,
];
const _wgk = [
  0.022935322010529224963732008058970,
  0.063092092629978553290700663189204,
  0.104790010322250183839876322541518,
  0.140653259715525918745189590510238,
  0.169004726639267902826583426598550,
  0.190350578064785409913256402421014,
  0.204432940075298892414161999234649,
  0.209482141084727828012999174891714,
];
const _wg = [
  0.129484966168869693270611432679082,
  0.279705391489276667901467771423780,
  0.381830050505118944950369775488975,
  0.417959183673469387755102040816327,
];

(double, double) _gk15(F1 f, double a, double b) {
  final c = (a + b) / 2, h = (b - a) / 2;
  final fc = f(c);
  var resK = fc * _wgk[7];
  var resG = fc * _wg[3];
  for (var j = 0; j < 7; j++) {
    final dx = h * _xgk[j];
    final f1 = f(c - dx), f2 = f(c + dx);
    resK += _wgk[j] * (f1 + f2);
    if (j.isOdd) resG += _wg[j ~/ 2] * (f1 + f2);
  }
  return (resK * h, ((resK - resG) * h).abs());
}

class IntegralResult {
  final double value;
  final double error;
  final bool converged;
  const IntegralResult(this.value, this.error, this.converged);
}

/// ∫_a^b f(x) dx. Bornes infinies acceptées (changement de variable).
IntegralResult integrate(F1 f, double a, double b,
    {double tol = 1e-11, int maxDepth = 60}) {
  if (a == b) return const IntegralResult(0, 0, true);
  if (a > b) {
    final r = integrate(f, b, a, tol: tol, maxDepth: maxDepth);
    return IntegralResult(-r.value, r.error, r.converged);
  }
  if (a.isInfinite || b.isInfinite) {
    // x = t / (1 - t²), t ∈ (-1, 1)
    double g(double t) {
      final d = 1 - t * t;
      final x = t / d;
      final v = f(x) * (1 + t * t) / (d * d);
      return v.isFinite ? v : 0;
    }

    double toT(double x) {
      if (x == double.negativeInfinity) return -1;
      if (x == double.infinity) return 1;
      if (x == 0) return 0;
      return (-1 + m.sqrt(1 + 4 * x * x)) / (2 * x);
    }

    return integrate(g, toT(a), toT(b), tol: tol, maxDepth: maxDepth);
  }
  // f protégée : les singularités aux bornes ne sont jamais évaluées
  // (les nœuds de Gauss sont intérieurs).
  double safe(double x) {
    final v = f(x);
    return v.isNaN ? 0 : v;
  }

  var evals = 0;
  var converged = true;
  double rec(double a, double b, double whole, double err, double tol, int depth) {
    final c = (a + b) / 2;
    final (l, el) = _gk15(safe, a, c);
    final (r, er) = _gk15(safe, c, b);
    evals += 30;
    final sum = l + r;
    if (depth <= 0 || evals > 200000) {
      converged = false;
      return sum;
    }
    if ((el + er) <= tol || (sum - whole).abs() <= tol * 1e-3) {
      return sum;
    }
    return rec(a, c, l, el, tol / 2, depth - 1) +
        rec(c, b, r, er, tol / 2, depth - 1);
  }

  final (w, e) = _gk15(safe, a, b);
  final scaleTol = m.max(tol, tol * w.abs());
  if (e < scaleTol * 1e-3 && e > 0) return IntegralResult(w, e, true);
  final v = rec(a, b, w, e, scaleTol, maxDepth);
  return IntegralResult(v, e, converged && v.isFinite);
}

/// Racine de f sur [a, b] (f(a)·f(b) ≤ 0) par la méthode de Brent.
double? brent(F1 f, double a, double b, {double tol = 1e-15, int maxIter = 200}) {
  var fa = f(a), fb = f(b);
  if (fa.isNaN || fb.isNaN) return null;
  if (fa == 0) return a;
  if (fb == 0) return b;
  if (fa * fb > 0) return null;
  if (fa.abs() < fb.abs()) {
    var t = a;
    a = b;
    b = t;
    t = fa;
    fa = fb;
    fb = t;
  }
  var c = a, fc = fa, d = b - a;
  var mflag = true;
  for (var i = 0; i < maxIter; i++) {
    if (fb == 0 || (b - a).abs() < tol * m.max(1, b.abs())) return b;
    double s;
    if (fa != fc && fb != fc) {
      s = a * fb * fc / ((fa - fb) * (fa - fc)) +
          b * fa * fc / ((fb - fa) * (fb - fc)) +
          c * fa * fb / ((fc - fa) * (fc - fb));
    } else {
      s = b - fb * (b - a) / (fb - fa);
    }
    final q = (3 * a + b) / 4;
    final cond1 = !((s > q && s < b) || (s < q && s > b));
    final cond2 = mflag && (s - b).abs() >= (b - c).abs() / 2;
    final cond3 = !mflag && (s - b).abs() >= (c - d).abs() / 2;
    final cond4 = mflag && (b - c).abs() < tol;
    final cond5 = !mflag && (c - d).abs() < tol;
    if (cond1 || cond2 || cond3 || cond4 || cond5) {
      s = (a + b) / 2;
      mflag = true;
    } else {
      mflag = false;
    }
    final fs = f(s);
    if (fs.isNaN) return null;
    d = c;
    c = b;
    fc = fb;
    if (fa * fs < 0) {
      b = s;
      fb = fs;
    } else {
      a = s;
      fa = fs;
    }
    if (fa.abs() < fb.abs()) {
      var t = a;
      a = b;
      b = t;
      t = fa;
      fa = fb;
      fb = t;
    }
  }
  return b;
}

/// Minimum local de f sur [a, b] (section dorée + interpolation parabolique).
double goldenMin(F1 f, double a, double b, {double tol = 1e-12}) {
  const gr = 0.3819660112501051;
  var x = a + gr * (b - a), w = x, v = x;
  var fx = f(x), fw = fx, fv = fx;
  var d = 0.0, e = 0.0;
  for (var i = 0; i < 200; i++) {
    final xm = (a + b) / 2;
    final tol1 = tol * x.abs() + 1e-14, tol2 = 2 * tol1;
    if ((x - xm).abs() <= tol2 - (b - a) / 2) break;
    var golden = true;
    if (e.abs() > tol1) {
      var r = (x - w) * (fx - fv);
      var q = (x - v) * (fx - fw);
      var p = (x - v) * q - (x - w) * r;
      q = 2 * (q - r);
      if (q > 0) p = -p;
      q = q.abs();
      if (p.abs() < (0.5 * q * e).abs() && p > q * (a - x) && p < q * (b - x)) {
        e = d;
        d = p / q;
        golden = false;
      }
    }
    if (golden) {
      e = (x >= xm ? a : b) - x;
      d = gr * e;
    }
    final u = d.abs() >= tol1 ? x + d : x + (d > 0 ? tol1 : -tol1);
    final fu = f(u);
    if (fu <= fx) {
      if (u >= x) {
        a = x;
      } else {
        b = x;
      }
      v = w;
      fv = fw;
      w = x;
      fw = fx;
      x = u;
      fx = fu;
    } else {
      if (u < x) {
        a = u;
      } else {
        b = u;
      }
      if (fu <= fw || w == x) {
        v = w;
        fv = fw;
        w = u;
        fw = fu;
      } else if (fu <= fv || v == x || v == w) {
        v = u;
        fv = fu;
      }
    }
  }
  return x;
}

/// Toutes les racines de f sur [a, b] : balayage + Brent, plus les racines
/// doubles détectées par minimum de |f| (tangence à l'axe).
List<double> findRoots(F1 f, double a, double b,
    {int samples = 2000, int max = 50}) {
  final roots = <double>[];
  final h = (b - a) / samples;
  double? px, py;
  double? ppy;
  void addRoot(double r) {
    final eps = m.max(1e-9, h * 1e-3);
    for (final x in roots) {
      if ((x - r).abs() < eps) return;
    }
    roots.add(r);
  }

  for (var i = 0; i <= samples && roots.length < max; i++) {
    final x = a + i * h;
    final y = f(x);
    if (!y.isFinite) {
      px = null;
      py = null;
      ppy = null;
      continue;
    }
    if (y == 0) {
      addRoot(x);
    } else if (py != null && px != null && py * y < 0) {
      final r = brent(f, px, x);
      if (r != null) {
        // éviter les asymptotes : |f| doit être petit au point trouvé
        final fr = f(r);
        final scale = m.max(py.abs(), y.abs());
        if (fr.isFinite && fr.abs() <= 1e-6 * m.max(1, scale)) addRoot(r);
      }
    } else if (py != null && ppy != null && px != null) {
      // minimum local de |f| proche de zéro : racine double possible
      if (py.abs() < ppy.abs() && py.abs() < y.abs() && py * y > 0 && py * ppy > 0) {
        final sgn = py > 0 ? 1.0 : -1.0;
        final xm = goldenMin((t) => sgn * f(t), px - h, x);
        final fm = f(xm);
        if (fm.isFinite && fm.abs() < 1e-9) addRoot(xm);
      }
    }
    ppy = py;
    px = x;
    py = y;
  }
  roots.sort();
  return roots;
}

/// Dérivée numérique (différences centrées + extrapolation de Richardson).
double derivative(F1 f, double x, {int order = 1}) {
  if (order == 2) {
    final h = 1e-4 * m.max(1, x.abs());
    return (f(x + h) - 2 * f(x) + f(x - h)) / (h * h);
  }
  var h = 1e-3 * m.max(1, x.abs());
  double d(double h) => (f(x + h) - f(x - h)) / (2 * h);
  final d1 = d(h), d2 = d(h / 2);
  return (4 * d2 - d1) / 3;
}

/// Limite numérique de f en a (côté +1, -1 ou 0 = deux côtés).
/// Renvoie NaN si la limite n'existe pas / ne se stabilise pas.
double limit(F1 f, double a, {int side = 0}) {
  if (a.isInfinite) {
    final sgn = a > 0 ? 1.0 : -1.0;
    final vals = [for (final t in [1e4, 1e6, 1e8, 1e10]) f(sgn * t)];
    return _stabilize(vals);
  }
  double oneSide(int s) {
    final vals = <double>[];
    for (var k = 3; k <= 9; k++) {
      vals.add(f(a + s * m.pow(10, -k) * m.max(1, a.abs())));
    }
    return _stabilize(vals);
  }

  if (side != 0) return oneSide(side);
  final l = oneSide(-1), r = oneSide(1);
  if (l.isInfinite && r.isInfinite && l.sign == r.sign) return l;
  if (l.isNaN || r.isNaN) return double.nan;
  if ((l - r).abs() <= 1e-6 * m.max(1, l.abs())) return (l + r) / 2;
  return double.nan;
}

double _stabilize(List<double> vals) {
  final finite = vals.where((v) => v.isFinite).toList();
  if (finite.isEmpty) {
    final inf = vals.where((v) => v.isInfinite).toList();
    if (inf.length >= 2 && inf.every((v) => v.sign == inf.first.sign)) return inf.first;
    return double.nan;
  }
  if (finite.length >= 3) {
    final a = finite[finite.length - 3], b = finite[finite.length - 2], c = finite.last;
    // divergence monotone
    if (c.abs() > 1e7 && c.abs() > b.abs() * 10 && b.abs() > a.abs() * 10) {
      return c > 0 ? double.infinity : double.negativeInfinity;
    }
    if ((c - b).abs() <= 1e-5 * m.max(1, c.abs())) {
      // arrondi aux valeurs propres
      final r = c.roundToDouble();
      return (c - r).abs() < 1e-6 ? r : c;
    }
    return double.nan;
  }
  return finite.last;
}
