/// Fonctions spéciales en double précision.
///
/// erf/erfc : série de Taylor (|x| ≤ 2) + fraction continue de Lentz,
/// précision ≈ 1e-15. Γ : approximation de Lanczos (g = 7), ≈ 1e-15.
/// Bêta et gamma incomplètes : bibliothèque `data` (fractions continues).
library;

import 'dart:math' as m;

import 'package:data/special.dart' as data;

const double sqrtPi = 1.7724538509055160273;
const double ln2pi = 1.8378770664093454836;

double erf(double x) {
  if (x.isNaN) return double.nan;
  if (x == double.infinity) return 1;
  if (x == double.negativeInfinity) return -1;
  final ax = x.abs();
  if (ax <= 2.0) {
    // 2/√π Σ (-1)^n x^(2n+1) / (n! (2n+1))
    var term = x;
    var sum = x;
    final x2 = x * x;
    for (var n = 1; n < 200; n++) {
      term *= -x2 / n;
      final add = term / (2 * n + 1);
      sum += add;
      if (add.abs() < 1e-17 * sum.abs()) break;
    }
    return 2 / sqrtPi * sum;
  }
  final c = _erfcCF(ax);
  return x > 0 ? 1 - c : c - 1;
}

double erfc(double x) {
  if (x.isNaN) return double.nan;
  if (x < 2.0) return 1 - erf(x);
  return _erfcCF(x);
}

/// erfc(x) pour x ≥ 2 par fraction continue (méthode de Lentz modifiée).
double _erfcCF(double x) {
  // erfc(x) = exp(-x²)/√π · 1/(x + (1/2)/(x + 1/(x + (3/2)/(x + 2/(x + …)))))
  const tiny = 1e-300;
  var f = x;
  var c = x;
  var d = 0.0;
  for (var n = 1; n < 500; n++) {
    final an = n / 2.0;
    d = x + an * d;
    if (d.abs() < tiny) d = tiny;
    c = x + an / c;
    if (c.abs() < tiny) c = tiny;
    d = 1 / d;
    final delta = c * d;
    f *= delta;
    if ((delta - 1).abs() < 1e-16) break;
  }
  return m.exp(-x * x) / (f * sqrtPi);
}

const List<double> _lanczos = [
  0.99999999999980993,
  676.5203681218851,
  -1259.1392167224028,
  771.32342877765313,
  -176.61502916214059,
  12.507343278686905,
  -0.13857109526572012,
  9.9843695780195716e-6,
  1.5056327351493116e-7,
];

double gamma(double x) {
  if (x.isNaN) return double.nan;
  if (x == x.roundToDouble() && x <= 0) return double.nan; // pôles
  if (x == x.roundToDouble() && x > 0 && x <= 171) {
    var r = 1.0;
    for (var i = 2; i < x; i++) {
      r *= i;
    }
    return r;
  }
  if (x < 0.5) {
    return m.pi / (m.sin(m.pi * x) * gamma(1 - x));
  }
  if (x > 171.7) return double.infinity;
  final z = x - 1;
  var a = _lanczos[0];
  final t = z + 7.5;
  for (var i = 1; i < 9; i++) {
    a += _lanczos[i] / (z + i);
  }
  return m.sqrt(2 * m.pi) * m.pow(t, z + 0.5) * m.exp(-t) * a;
}

double lgamma(double x) {
  if (x <= 0) return double.nan;
  if (x < 0.5) return m.log(m.pi / m.sin(m.pi * x).abs()) - lgamma(1 - x);
  final z = x - 1;
  var a = _lanczos[0];
  final t = z + 7.5;
  for (var i = 1; i < 9; i++) {
    a += _lanczos[i] / (z + i);
  }
  return 0.5 * ln2pi + (z + 0.5) * m.log(t) - t + m.log(a);
}

double factorial(double n) {
  if (n < 0 && n == n.roundToDouble()) return double.nan;
  return gamma(n + 1);
}

double beta(double a, double b) => m.exp(lgamma(a) + lgamma(b) - lgamma(a + b));

/// Bêta incomplète régularisée I_x(a, b).
double betaReg(double x, double a, double b) {
  if (x <= 0) return 0;
  if (x >= 1) return 1;
  return data.ibeta(x, a, b);
}

/// Gamma incomplète inférieure régularisée P(a, x).
double gammaRegP(double a, double x) {
  if (x <= 0) return 0;
  if (x.isInfinite) return 1;
  return data.lowRegGamma(a, x).clamp(0.0, 1.0);
}

/// Coefficient binomial C(n, k) (exact pour les entiers raisonnables).
double nCr(double n, double k) {
  if (n == n.roundToDouble() && k == k.roundToDouble()) {
    if (k < 0 || n < 0 || k > n) return 0;
    if (k > n - k) k = n - k;
    var r = 1.0;
    for (var i = 1; i <= k; i++) {
      r = r * (n - k + i) / i;
    }
    return r < 9e15 ? r.roundToDouble() : r;
  }
  return gamma(n + 1) / (gamma(k + 1) * gamma(n - k + 1));
}

double nPr(double n, double k) {
  if (n == n.roundToDouble() && k == k.roundToDouble()) {
    if (k < 0 || n < 0 || k > n) return 0;
    var r = 1.0;
    for (var i = 0; i < k; i++) {
      r *= n - i;
    }
    return r;
  }
  return gamma(n + 1) / gamma(n - k + 1);
}

int gcdInt(int a, int b) {
  a = a.abs();
  b = b.abs();
  while (b != 0) {
    final t = a % b;
    a = b;
    b = t;
  }
  return a;
}

double gcdD(double a, double b) {
  if (a != a.roundToDouble() || b != b.roundToDouble()) return double.nan;
  if (a.abs() > 9e15 || b.abs() > 9e15) return double.nan;
  return gcdInt(a.toInt(), b.toInt()).toDouble();
}

double lcmD(double a, double b) {
  final g = gcdD(a, b);
  if (g.isNaN) return g;
  if (g == 0) return 0;
  return (a * b).abs() / g;
}

bool isPrime(int n) {
  if (n < 2) return false;
  if (n < 4) return true;
  if (n % 2 == 0 || n % 3 == 0) return false;
  for (var i = 5; i * i <= n; i += 6) {
    if (n % i == 0 || n % (i + 2) == 0) return false;
  }
  return true;
}

/// Réciproque de la fonction de répartition de N(0,1) (Acklam + Halley).
double normInv(double p) {
  if (p.isNaN || p < 0 || p > 1) return double.nan;
  if (p == 0) return double.negativeInfinity;
  if (p == 1) return double.infinity;
  const a = [-3.969683028665376e+01, 2.209460984245205e+02, -2.759285104469687e+02,
    1.383577518672690e+02, -3.066479806614716e+01, 2.506628277459239e+00];
  const b = [-5.447609879822406e+01, 1.615858368580409e+02, -1.556989798598866e+02,
    6.680131188771972e+01, -1.328068155288572e+01];
  const c = [-7.784894002430293e-03, -3.223964580411365e-01, -2.400758277161838e+00,
    -2.549732539343734e+00, 4.374664141464968e+00, 2.938163982698783e+00];
  const d = [7.784695709041462e-03, 3.224671290700398e-01, 2.445134137142996e+00,
    3.754408661907416e+00];
  const plow = 0.02425;
  double x;
  if (p < plow) {
    final q = m.sqrt(-2 * m.log(p));
    x = (((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5]) /
        ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1);
  } else if (p <= 1 - plow) {
    final q = p - 0.5;
    final r = q * q;
    x = (((((a[0] * r + a[1]) * r + a[2]) * r + a[3]) * r + a[4]) * r + a[5]) * q /
        (((((b[0] * r + b[1]) * r + b[2]) * r + b[3]) * r + b[4]) * r + 1);
  } else {
    final q = m.sqrt(-2 * m.log(1 - p));
    x = -(((((c[0] * q + c[1]) * q + c[2]) * q + c[3]) * q + c[4]) * q + c[5]) /
        ((((d[0] * q + d[1]) * q + d[2]) * q + d[3]) * q + 1);
  }
  // raffinement de Halley
  for (var i = 0; i < 2; i++) {
    final e = 0.5 * erfc(-x / m.sqrt2) - p;
    final u = e * m.sqrt(2 * m.pi) * m.exp(x * x / 2);
    x = x - u / (1 + x * u / 2);
  }
  return x;
}
