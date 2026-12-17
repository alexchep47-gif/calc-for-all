/// Nombres complexes et fonctions complexes principales.
library;

import 'dart:math' as m;

class Complex {
  final double re;
  final double im;
  const Complex(this.re, [this.im = 0]);
  factory Complex.polar(double r, double theta) =>
      Complex(r * m.cos(theta), r * m.sin(theta));

  static const zero = Complex(0, 0);
  static const one = Complex(1, 0);
  static const i = Complex(0, 1);
  static const nan = Complex(double.nan, double.nan);

  double get abs => _hypot(re, im);
  double get arg => m.atan2(im, re);
  Complex get conj => Complex(re, -im);
  bool get isReal => im.abs() <= 1e-12 * m.max(1, re.abs());
  bool get isNaN => re.isNaN || im.isNaN;
  bool get isFinite => re.isFinite && im.isFinite;

  Complex operator +(Complex o) => Complex(re + o.re, im + o.im);
  Complex operator -(Complex o) => Complex(re - o.re, im - o.im);
  Complex operator -() => Complex(-re, -im);
  Complex operator *(Complex o) =>
      Complex(re * o.re - im * o.im, re * o.im + im * o.re);
  Complex operator /(Complex o) {
    // division de Smith (stable)
    if (o.re == 0 && o.im == 0) return Complex.nan;
    if (o.re.abs() >= o.im.abs()) {
      final r = o.im / o.re, d = o.re + o.im * r;
      return Complex((re + im * r) / d, (im - re * r) / d);
    }
    final r = o.re / o.im, d = o.re * r + o.im;
    return Complex((re * r + im) / d, (im * r - re) / d);
  }

  Complex scale(double k) => Complex(re * k, im * k);

  Complex exp() => Complex.polar(m.exp(re), im);
  Complex log() => Complex(m.log(abs), arg);
  Complex sqrt() {
    if (re == 0 && im == 0) return zero;
    final r = abs;
    final a = m.sqrt((r + re.abs()) / 2);
    if (re >= 0) return Complex(a, im / (2 * a));
    return Complex(im.abs() / (2 * a), im >= 0 ? a : -a);
  }

  Complex pow(Complex w) {
    if (re == 0 && im == 0) {
      if (w.re > 0) return zero;
      if (w.re == 0 && w.im == 0) return one;
      return Complex.nan;
    }
    // puissance entière exacte
    if (w.im == 0 && w.re == w.re.roundToDouble() && w.re.abs() <= 64) {
      var n = w.re.toInt();
      var base = n < 0 ? one / this : this;
      n = n.abs();
      var r = one;
      while (n > 0) {
        if (n & 1 == 1) r = r * base;
        base = base * base;
        n >>= 1;
      }
      return r;
    }
    return (log() * w).exp();
  }

  Complex sin() => Complex(m.sin(re) * _cosh(im), m.cos(re) * _sinh(im));
  Complex cos() => Complex(m.cos(re) * _cosh(im), -m.sin(re) * _sinh(im));
  Complex tan() => sin() / cos();
  Complex sinh() => Complex(_sinh(re) * m.cos(im), _cosh(re) * m.sin(im));
  Complex cosh() => Complex(_cosh(re) * m.cos(im), _sinh(re) * m.sin(im));
  Complex tanh() => sinh() / cosh();
  Complex asin() {
    // -i ln(iz + √(1 - z²))
    final z = this;
    final w = (i * z + (one - z * z).sqrt()).log();
    return Complex(w.im, -w.re);
  }

  Complex acos() => const Complex(m.pi / 2) - asin();
  Complex atan() {
    // i/2 [ln(1 - iz) - ln(1 + iz)]
    final iz = i * this;
    final w = (one - iz).log() - (one + iz).log();
    return Complex(-w.im / 2, w.re / 2);
  }

  /// Racines n-ièmes : r^(1/n)·e^{i(θ+2kπ)/n}
  List<Complex> roots(int n) {
    final r = m.pow(abs, 1 / n).toDouble();
    final t = arg;
    return [
      for (var k = 0; k < n; k++) Complex.polar(r, (t + 2 * k * m.pi) / n),
    ];
  }

  Complex cleaned([double eps = 1e-12]) {
    double c(double v) {
      if (v.abs() < eps) return 0;
      final r = v.roundToDouble();
      return (v - r).abs() < eps * m.max(1, v.abs()) ? r : v;
    }

    return Complex(c(re), c(im));
  }

  @override
  bool operator ==(Object other) =>
      other is Complex && other.re == re && other.im == im;
  @override
  int get hashCode => Object.hash(re, im);

  @override
  String toString() => 'Complex($re, $im)';
}

double _hypot(double a, double b) {
  a = a.abs();
  b = b.abs();
  if (a < b) {
    final t = a;
    a = b;
    b = t;
  }
  if (a == 0) return 0;
  final r = b / a;
  return a * m.sqrt(1 + r * r);
}

double _sinh(double x) => (m.exp(x) - m.exp(-x)) / 2;
double _cosh(double x) => (m.exp(x) + m.exp(-x)) / 2;
