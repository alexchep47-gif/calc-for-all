/// Lois de probabilité : densités, fonctions de répartition, quantiles.
library;

import 'dart:math' as m;

import 'special.dart';

abstract class Distribution {
  String get name;
  bool get discrete;
  double get mean;
  double get variance;
  double pdf(double x);
  double cdf(double x);

  /// Quantile : plus petit x tel que F(x) ≥ p.
  double inv(double p) {
    if (p <= 0 || p >= 1 || p.isNaN) return double.nan;
    if (discrete) {
      var k = support.$1;
      while (k <= support.$2 && cdf(k) < p - 1e-12) {
        k++;
      }
      return k;
    }
    // bissection robuste puis Newton
    var lo = mean - 10 * m.sqrt(variance), hi = mean + 10 * m.sqrt(variance);
    if (support.$1.isFinite) lo = m.max(lo, support.$1);
    if (support.$2.isFinite) hi = m.min(hi, support.$2);
    while (cdf(lo) > p) {
      lo -= (hi - lo);
    }
    while (cdf(hi) < p) {
      hi += (hi - lo);
    }
    for (var i = 0; i < 200; i++) {
      final mid = (lo + hi) / 2;
      if (cdf(mid) < p) {
        lo = mid;
      } else {
        hi = mid;
      }
      if (hi - lo < 1e-14 * m.max(1, hi.abs())) break;
    }
    return (lo + hi) / 2;
  }

  double get sd => m.sqrt(variance);

  /// Intervalle de support (bornes incluses).
  (double, double) get support;

  /// P(a ≤ X ≤ b)
  double between(double a, double b) {
    if (discrete) {
      return cdf(b) - cdf(a.ceilToDouble() - 1);
    }
    return cdf(b) - cdf(a);
  }
}

class NormalDist extends Distribution {
  final double mu, sigma;
  NormalDist(this.mu, this.sigma);
  @override
  String get name => 'N($mu, ${sigma * sigma})';
  @override
  bool get discrete => false;
  @override
  double get mean => mu;
  @override
  double get variance => sigma * sigma;
  @override
  (double, double) get support => (double.negativeInfinity, double.infinity);
  @override
  double pdf(double x) {
    final z = (x - mu) / sigma;
    return m.exp(-z * z / 2) / (sigma * m.sqrt(2 * m.pi));
  }

  @override
  double cdf(double x) => 0.5 * erfc(-(x - mu) / (sigma * m.sqrt2));
  @override
  double inv(double p) => mu + sigma * normInv(p);
}

class BinomialDist extends Distribution {
  final int n;
  final double p;
  BinomialDist(this.n, this.p);
  @override
  String get name => 'B($n, $p)';
  @override
  bool get discrete => true;
  @override
  double get mean => n * p;
  @override
  double get variance => n * p * (1 - p);
  @override
  (double, double) get support => (0, n.toDouble());
  @override
  double pdf(double x) {
    if (x != x.roundToDouble() || x < 0 || x > n) return 0;
    final k = x.toInt();
    if (p == 0) return k == 0 ? 1 : 0;
    if (p == 1) return k == n ? 1 : 0;
    final logp = lgamma(n + 1.0) - lgamma(k + 1.0) - lgamma(n - k + 1.0) +
        k * m.log(p) + (n - k) * m.log(1 - p);
    return m.exp(logp);
  }

  @override
  double cdf(double x) {
    if (x < 0) return 0;
    if (x >= n) return 1;
    var s = 0.0;
    for (var k = 0; k <= x.floor(); k++) {
      s += pdf(k.toDouble());
    }
    return m.min(1, s);
  }
}

class PoissonDist extends Distribution {
  final double lambda;
  PoissonDist(this.lambda);
  @override
  String get name => 'P($lambda)';
  @override
  bool get discrete => true;
  @override
  double get mean => lambda;
  @override
  double get variance => lambda;
  @override
  (double, double) get support => (0, double.infinity);
  @override
  double pdf(double x) {
    if (x != x.roundToDouble() || x < 0) return 0;
    return m.exp(x * m.log(lambda) - lambda - lgamma(x + 1));
  }

  @override
  double cdf(double x) {
    if (x < 0) return 0;
    var s = 0.0;
    for (var k = 0; k <= x.floor(); k++) {
      s += pdf(k.toDouble());
    }
    return m.min(1, s);
  }
}

class GeometricDist extends Distribution {
  final double p;
  GeometricDist(this.p);
  @override
  String get name => 'G($p)';
  @override
  bool get discrete => true;
  @override
  double get mean => 1 / p;
  @override
  double get variance => (1 - p) / (p * p);
  @override
  (double, double) get support => (1, double.infinity);
  @override
  double pdf(double x) {
    if (x != x.roundToDouble() || x < 1) return 0;
    return m.pow(1 - p, x - 1) * p;
  }

  @override
  double cdf(double x) => x < 1 ? 0 : 1 - m.pow(1 - p, x.floor()).toDouble();
}

class HypergeometricDist extends Distribution {
  final int population, successes, draws;
  HypergeometricDist(this.population, this.successes, this.draws);
  @override
  String get name => 'H($population, $successes, $draws)';
  @override
  bool get discrete => true;
  @override
  double get mean => draws * successes / population;
  @override
  double get variance {
    final nn = population.toDouble();
    return draws * (successes / nn) * (1 - successes / nn) * (nn - draws) / (nn - 1);
  }

  @override
  (double, double) get support => (
        m.max(0, draws + successes - population).toDouble(),
        m.min(draws, successes).toDouble()
      );
  @override
  double pdf(double x) {
    if (x != x.roundToDouble()) return 0;
    final k = x;
    if (k < support.$1 || k > support.$2) return 0;
    return nCr(successes.toDouble(), k) *
        nCr((population - successes).toDouble(), draws - k) /
        nCr(population.toDouble(), draws.toDouble());
  }

  @override
  double cdf(double x) {
    var s = 0.0;
    for (var k = support.$1; k <= m.min(x.floorToDouble(), support.$2); k++) {
      s += pdf(k);
    }
    return m.min(1, s);
  }
}

class UniformDist extends Distribution {
  final double a, b;
  UniformDist(this.a, this.b);
  @override
  String get name => 'U([$a, $b])';
  @override
  bool get discrete => false;
  @override
  double get mean => (a + b) / 2;
  @override
  double get variance => (b - a) * (b - a) / 12;
  @override
  (double, double) get support => (a, b);
  @override
  double pdf(double x) => x < a || x > b ? 0 : 1 / (b - a);
  @override
  double cdf(double x) => x <= a ? 0 : (x >= b ? 1 : (x - a) / (b - a));
  @override
  double inv(double p) => a + p * (b - a);
}

class ExponentialDist extends Distribution {
  final double lambda;
  ExponentialDist(this.lambda);
  @override
  String get name => 'E($lambda)';
  @override
  bool get discrete => false;
  @override
  double get mean => 1 / lambda;
  @override
  double get variance => 1 / (lambda * lambda);
  @override
  (double, double) get support => (0, double.infinity);
  @override
  double pdf(double x) => x < 0 ? 0 : lambda * m.exp(-lambda * x);
  @override
  double cdf(double x) => x <= 0 ? 0 : 1 - m.exp(-lambda * x);
  @override
  double inv(double p) => -m.log(1 - p) / lambda;
}

class StudentDist extends Distribution {
  final double nu;
  StudentDist(this.nu);
  @override
  String get name => 'T($nu)';
  @override
  bool get discrete => false;
  @override
  double get mean => nu > 1 ? 0 : double.nan;
  @override
  double get variance => nu > 2 ? nu / (nu - 2) : 4;
  @override
  (double, double) get support => (double.negativeInfinity, double.infinity);
  @override
  double pdf(double x) => m.exp(lgamma((nu + 1) / 2) - lgamma(nu / 2)) /
      m.sqrt(nu * m.pi) *
      m.pow(1 + x * x / nu, -(nu + 1) / 2);
  @override
  double cdf(double x) {
    final ib = betaReg(nu / (nu + x * x), nu / 2, 0.5);
    return x >= 0 ? 1 - 0.5 * ib : 0.5 * ib;
  }
}

class ChiSquaredDist extends Distribution {
  final double k;
  ChiSquaredDist(this.k);
  @override
  String get name => 'χ²($k)';
  @override
  bool get discrete => false;
  @override
  double get mean => k;
  @override
  double get variance => 2 * k;
  @override
  (double, double) get support => (0, double.infinity);
  @override
  double pdf(double x) {
    if (x < 0) return 0;
    if (x == 0) return k == 2 ? 0.5 : (k < 2 ? double.infinity : 0);
    return m.exp((k / 2 - 1) * m.log(x) - x / 2 - (k / 2) * m.ln2 - lgamma(k / 2));
  }

  @override
  double cdf(double x) => x <= 0 ? 0 : gammaRegP(k / 2, x / 2);
}

class FisherDist extends Distribution {
  final double d1, d2;
  FisherDist(this.d1, this.d2);
  @override
  String get name => 'F($d1, $d2)';
  @override
  bool get discrete => false;
  @override
  double get mean => d2 > 2 ? d2 / (d2 - 2) : 1;
  @override
  double get variance => d2 > 4
      ? 2 * d2 * d2 * (d1 + d2 - 2) / (d1 * (d2 - 2) * (d2 - 2) * (d2 - 4))
      : 4;
  @override
  (double, double) get support => (0, double.infinity);
  @override
  double pdf(double x) {
    if (x <= 0) return 0;
    return m.sqrt(m.pow(d1 * x, d1) * m.pow(d2, d2) / m.pow(d1 * x + d2, d1 + d2)) /
        (x * beta(d1 / 2, d2 / 2));
  }

  @override
  double cdf(double x) => x <= 0 ? 0 : betaReg(d1 * x / (d1 * x + d2), d1 / 2, d2 / 2);
}
