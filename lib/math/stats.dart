/// Statistiques descriptives (séries simples, pondérées, groupées en classes)
/// et régressions (moindres carrés, méthode de Mayer).
library;

import 'dart:math' as m;

import 'distributions.dart';

class Descriptive {
  final int n; // effectif total
  final double sum, mean, median, q1, q3, min, max, variance, sd, sampleVariance, sampleSd;
  final List<double> modes;
  final double cv; // coefficient de variation
  const Descriptive({
    required this.n,
    required this.sum,
    required this.mean,
    required this.median,
    required this.q1,
    required this.q3,
    required this.min,
    required this.max,
    required this.variance,
    required this.sd,
    required this.sampleVariance,
    required this.sampleSd,
    required this.modes,
    required this.cv,
  });
  double get range => max - min;
  double get iqr => q3 - q1;
}

/// [values] avec effectifs [weights] (entiers ou réels positifs).
/// Quartiles « à la française » : Q1 = plus petite valeur telle qu'au moins
/// 25 % des valeurs lui soient inférieures ou égales.
Descriptive describe(List<double> values, [List<double>? weights]) {
  if (values.isEmpty) throw ArgumentError('Série vide');
  final w = weights ?? List.filled(values.length, 1.0);
  final pairs = [for (var i = 0; i < values.length; i++) (values[i], w[i])]
    ..sort((a, b) => a.$1.compareTo(b.$1));
  final total = pairs.fold(0.0, (s, p) => s + p.$2);
  if (total <= 0) throw ArgumentError('Effectif total nul');
  final sum = pairs.fold(0.0, (s, p) => s + p.$1 * p.$2);
  final mean = sum / total;
  final ss = pairs.fold(0.0, (s, p) => s + p.$2 * (p.$1 - mean) * (p.$1 - mean));
  final variance = ss / total;

  double quantileFr(double p) {
    final target = p * total;
    var cum = 0.0;
    for (final (v, ww) in pairs) {
      cum += ww;
      if (cum >= target - 1e-9) return v;
    }
    return pairs.last.$1;
  }

  double median() {
    // médiane : moyenne des deux valeurs centrales si effectif pair
    final half = total / 2;
    var cum = 0.0;
    for (var i = 0; i < pairs.length; i++) {
      cum += pairs[i].$2;
      if ((cum - half).abs() < 1e-9 && i + 1 < pairs.length && total == total.roundToDouble()) {
        return (pairs[i].$1 + pairs[i + 1].$1) / 2;
      }
      if (cum > half) return pairs[i].$1;
    }
    return pairs.last.$1;
  }

  // modes
  final freq = <double, double>{};
  for (final (v, ww) in pairs) {
    freq[v] = (freq[v] ?? 0) + ww;
  }
  final maxF = freq.values.reduce(m.max);
  final modes = freq.entries.where((e) => e.value == maxF).map((e) => e.key).toList();

  return Descriptive(
    n: total.round(),
    sum: sum,
    mean: mean,
    median: median(),
    q1: quantileFr(0.25),
    q3: quantileFr(0.75),
    min: pairs.first.$1,
    max: pairs.last.$1,
    variance: variance,
    sd: m.sqrt(variance),
    sampleVariance: total > 1 ? ss / (total - 1) : double.nan,
    sampleSd: total > 1 ? m.sqrt(ss / (total - 1)) : double.nan,
    modes: modes.length == freq.length && freq.length > 1 ? const [] : modes,
    cv: mean != 0 ? m.sqrt(variance) / mean.abs() : double.nan,
  );
}

/// Données groupées en classes [a ; b[ : centres pondérés + médiane interpolée.
class GroupedResult {
  final Descriptive byCenters;
  final double interpolatedMedian;
  final int modalClass;
  const GroupedResult(this.byCenters, this.interpolatedMedian, this.modalClass);
}

GroupedResult describeGrouped(List<(double, double)> classes, List<double> counts) {
  final centers = [for (final c in classes) (c.$1 + c.$2) / 2];
  final d = describe(centers, counts);
  final total = counts.fold(0.0, (a, b) => a + b);
  var cum = 0.0;
  var med = double.nan;
  for (var i = 0; i < classes.length; i++) {
    if (cum + counts[i] >= total / 2) {
      final (a, b) = classes[i];
      med = counts[i] == 0 ? a : a + (total / 2 - cum) / counts[i] * (b - a);
      break;
    }
    cum += counts[i];
  }
  var modal = 0;
  for (var i = 1; i < counts.length; i++) {
    // densité (effectif / amplitude)
    final di = counts[i] / (classes[i].$2 - classes[i].$1);
    final dm = counts[modal] / (classes[modal].$2 - classes[modal].$1);
    if (di > dm) modal = i;
  }
  return GroupedResult(d, med, modal);
}

// ===================================================================
// Régressions
// ===================================================================

enum RegressionKind { linear, quadratic, cubic, exponential, power, logarithmic, mayer }

class Regression {
  final RegressionKind kind;
  final List<double> params;
  final double r2;
  final double? r; // coefficient de corrélation (linéaire)
  final String formula; // y = …
  final String expression; // syntaxe du parseur, pour le graphique
  final double Function(double) predict;
  const Regression(this.kind, this.params, this.r2, this.r, this.formula, this.expression, this.predict);
}

String _n(double v) {
  final a = v.abs();
  String s;
  if (a != 0 && (a >= 1e7 || a < 1e-4)) {
    s = a.toStringAsExponential(4);
  } else {
    s = a.toStringAsPrecision(6);
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  return s;
}

String _signed(double v, [String suffix = '']) =>
    '${v < 0 ? '−' : '+'} ${_n(v)}$suffix';

double _r2(List<double> x, List<double> y, double Function(double) f) {
  final my = y.reduce((a, b) => a + b) / y.length;
  var ssRes = 0.0, ssTot = 0.0;
  for (var i = 0; i < x.length; i++) {
    final e = y[i] - f(x[i]);
    ssRes += e * e;
    ssTot += (y[i] - my) * (y[i] - my);
  }
  return ssTot == 0 ? 1 : 1 - ssRes / ssTot;
}

/// Moindres carrés polynomiaux de degré d (équations normales + Gauss).
List<double> _polyFit(List<double> x, List<double> y, int d) {
  final n = d + 1;
  final a = List.generate(n, (_) => List.filled(n + 1, 0.0));
  for (var i = 0; i < x.length; i++) {
    final pw = [for (var k = 0; k <= 2 * d; k++) m.pow(x[i], k).toDouble()];
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        a[r][c] += pw[r + c];
      }
      a[r][n] += y[i] * pw[r];
    }
  }
  for (var c = 0; c < n; c++) {
    var p = c;
    for (var r = c + 1; r < n; r++) {
      if (a[r][c].abs() > a[p][c].abs()) p = r;
    }
    final t = a[p];
    a[p] = a[c];
    a[c] = t;
    if (a[c][c].abs() < 1e-300) throw ArgumentError('Système singulier');
    for (var r = 0; r < n; r++) {
      if (r == c) continue;
      final f = a[r][c] / a[c][c];
      for (var k = c; k <= n; k++) {
        a[r][k] -= f * a[c][k];
      }
    }
  }
  return [for (var i = 0; i < n; i++) a[i][n] / a[i][i]];
}

Regression? regress(List<double> x, List<double> y, RegressionKind kind) {
  if (x.length != y.length || x.length < 2) return null;
  try {
    switch (kind) {
      case RegressionKind.linear:
        final n = x.length;
        final mx = x.reduce((a, b) => a + b) / n, my = y.reduce((a, b) => a + b) / n;
        var sxy = 0.0, sxx = 0.0, syy = 0.0;
        for (var i = 0; i < n; i++) {
          sxy += (x[i] - mx) * (y[i] - my);
          sxx += (x[i] - mx) * (x[i] - mx);
          syy += (y[i] - my) * (y[i] - my);
        }
        if (sxx == 0) return null;
        final a = sxy / sxx, b = my - a * mx;
        final r = syy == 0 ? 1.0 : sxy / m.sqrt(sxx * syy);
        return Regression(kind, [a, b], r * r, r, 'y = ${a < 0 ? '−' : ''}${_n(a)}x ${_signed(b)}',
            '$a*x+($b)', (t) => a * t + b);
      case RegressionKind.mayer:
        // deux sous-nuages : points moyens G1 et G2
        final idx = List.generate(x.length, (i) => i)..sort((i, j) => x[i].compareTo(x[j]));
        final h = idx.length ~/ 2;
        double mean(Iterable<double> v) => v.reduce((a, b) => a + b) / v.length;
        final g1x = mean(idx.take(h).map((i) => x[i])), g1y = mean(idx.take(h).map((i) => y[i]));
        final g2x = mean(idx.skip(h).map((i) => x[i])), g2y = mean(idx.skip(h).map((i) => y[i]));
        if (g2x == g1x) return null;
        final a = (g2y - g1y) / (g2x - g1x), b = g1y - a * g1x;
        f(double t) => a * t + b;
        return Regression(kind, [a, b, g1x, g1y, g2x, g2y], _r2(x, y, f), null,
            'y = ${a < 0 ? '−' : ''}${_n(a)}x ${_signed(b)}', '$a*x+($b)', f);
      case RegressionKind.quadratic:
      case RegressionKind.cubic:
        final d = kind == RegressionKind.quadratic ? 2 : 3;
        if (x.length <= d) return null;
        final c = _polyFit(x, y, d);
        double f(double t) {
          var s = 0.0;
          for (var k = d; k >= 0; k--) {
            s = s * t + c[k];
          }
          return s;
        }
        final buf = StringBuffer('y = ');
        for (var k = d; k >= 0; k--) {
          final term = k == 0 ? '' : (k == 1 ? 'x' : (k == 2 ? 'x²' : 'x³'));
          if (k == d) {
            buf.write('${c[k] < 0 ? '−' : ''}${_n(c[k])}$term');
          } else {
            buf.write(' ${_signed(c[k], term)}');
          }
        }
        final expr = [for (var k = d; k >= 0; k--) '(${c[k]})*x^$k'].join('+');
        return Regression(kind, c, _r2(x, y, f), null, buf.toString(), expr, f);
      case RegressionKind.exponential:
        if (y.any((v) => v <= 0)) return null;
        final ly = [for (final v in y) m.log(v)];
        final lin = regress(x, ly, RegressionKind.linear)!;
        final b = lin.params[0], a = m.exp(lin.params[1]);
        f(double t) => a * m.exp(b * t);
        return Regression(kind, [a, b], _r2(x, y, f), null,
            'y = ${_n(a)}·e^(${b < 0 ? '−' : ''}${_n(b)}x)', '$a*exp(($b)*x)', f);
      case RegressionKind.power:
        if (y.any((v) => v <= 0) || x.any((v) => v <= 0)) return null;
        final lx = [for (final v in x) m.log(v)], ly = [for (final v in y) m.log(v)];
        final lin = regress(lx, ly, RegressionKind.linear)!;
        final b = lin.params[0], a = m.exp(lin.params[1]);
        f(double t) => a * m.pow(t, b);
        return Regression(kind, [a, b], _r2(x, y, f), null, 'y = ${_n(a)}·x^${_n(b)}',
            '$a*x^($b)', f);
      case RegressionKind.logarithmic:
        if (x.any((v) => v <= 0)) return null;
        final lx = [for (final v in x) m.log(v)];
        final lin = regress(lx, y, RegressionKind.linear)!;
        final a = lin.params[0], b = lin.params[1];
        f(double t) => a * m.log(t) + b;
        return Regression(kind, [a, b], _r2(x, y, f), null,
            'y = ${a < 0 ? '−' : ''}${_n(a)}·ln(x) ${_signed(b)}', '$a*ln(x)+($b)', f);
    }
  } catch (_) {
    return null;
  }
}

/// Covariance (population) de deux séries.
double covariance(List<double> x, List<double> y) {
  final n = x.length;
  final mx = x.reduce((a, b) => a + b) / n, my = y.reduce((a, b) => a + b) / n;
  var s = 0.0;
  for (var i = 0; i < n; i++) {
    s += (x[i] - mx) * (y[i] - my);
  }
  return s / n;
}

/// Intervalle de fluctuation / confiance à 95 % (ou niveau donné) d'une
/// proportion : p ± z·√(p(1−p)/n).
(double, double) proportionInterval(double p, int n, [double level = 0.95]) {
  final z = NormalDist(0, 1).inv(1 - (1 - level) / 2);
  final h = z * m.sqrt(p * (1 - p) / n);
  return (m.max(0, p - h), m.min(1, p + h));
}

/// Intervalle de confiance d'une moyenne (Student).
(double, double) meanInterval(double mean, double sampleSd, int n, [double level = 0.95]) {
  final t = StudentDist((n - 1).toDouble()).inv(1 - (1 - level) / 2);
  final h = t * sampleSd / m.sqrt(n);
  return (mean - h, mean + h);
}
