/// Points remarquables visibles : zéros, extremums, ordonnée à l'origine,
/// intersections entre courbes y = f(x).
library;

import 'dart:math' as m;

import '../math/numeric.dart' as numeric;
import '../math/solver.dart' show exactSnap;

enum PoiKind { root, max, min, yIntercept, intersection }

class Poi {
  final double x, y;
  final PoiKind kind;
  final int itemId;
  final int? otherId;
  const Poi(this.x, this.y, this.kind, this.itemId, [this.otherId]);
}

double _safe(double Function(double) f, double x) {
  try {
    return f(x);
  } catch (_) {
    return double.nan;
  }
}

/// Points remarquables de f sur [a, b].
List<Poi> functionPois(double Function(double) f, int id, double a, double b, {int max = 40}) {
  final out = <Poi>[];
  double g(double x) => _safe(f, x);

  // zéros
  for (final r in numeric.findRoots(g, a, b, samples: 1500, max: max)) {
    final x = exactSnap(r);
    final y = g(x);
    if (y.isFinite || g(r).isFinite) out.add(Poi(x, 0, PoiKind.root, id));
  }

  // extremums locaux (balayage puis affinage par la méthode de Brent)
  const n = 800;
  final h = (b - a) / n;
  final ys = List<double>.generate(n + 1, (i) => g(a + i * h));
  for (var i = 1; i < n && out.length < max * 2; i++) {
    final y0 = ys[i - 1], y1 = ys[i], y2 = ys[i + 1];
    if (!y0.isFinite || !y1.isFinite || !y2.isFinite) continue;
    final isMax = y1 > y0 && y1 >= y2;
    final isMin = y1 < y0 && y1 <= y2;
    if (!isMax && !isMin) continue;
    final sgn = isMin ? 1.0 : -1.0;
    final xm = numeric.goldenMin((t) {
      final v = g(t);
      return v.isFinite ? sgn * v : double.infinity;
    }, a + (i - 1) * h, a + (i + 1) * h);
    final x = exactSnap(xm);
    final y = g(x).isFinite ? g(x) : g(xm);
    if (!y.isFinite) continue;
    // rejeter les « extremums » de bord d'asymptote (dérivée énorme)
    final yl = g(x - h / 4), yr = g(x + h / 4);
    if (!yl.isFinite || !yr.isFinite) continue;
    if (isMax && (yl > y + 1e-9 * m.max(1, y.abs()) || yr > y + 1e-9 * m.max(1, y.abs()))) continue;
    if (isMin && (yl < y - 1e-9 * m.max(1, y.abs()) || yr < y - 1e-9 * m.max(1, y.abs()))) continue;
    // éviter les doublons avec un zéro double
    if (out.any((p) => (p.x - x).abs() < h / 2 && p.kind != PoiKind.root)) continue;
    out.add(Poi(x, _clean(y), isMax ? PoiKind.max : PoiKind.min, id));
  }

  // ordonnée à l'origine
  if (a <= 0 && b >= 0) {
    final y0 = g(0);
    if (y0.isFinite) out.add(Poi(0, _clean(y0), PoiKind.yIntercept, id));
  }
  return out;
}

/// Intersections de f et g sur [a, b].
List<Poi> intersections(double Function(double) f, double Function(double) g, int idF, int idG,
    double a, double b) {
  double d(double x) {
    final u = _safe(f, x), v = _safe(g, x);
    return u - v;
  }

  final out = <Poi>[];
  for (final r in numeric.findRoots(d, a, b, samples: 1200, max: 30)) {
    final x = exactSnap(r);
    final y = _safe(f, x);
    if (y.isFinite) out.add(Poi(x, _clean(y), PoiKind.intersection, idF, idG));
  }
  return out;
}

double _clean(double v) {
  if (v.abs() < 1e-12) return 0;
  final r = v.roundToDouble();
  if ((v - r).abs() < 1e-10 * m.max(1, v.abs())) return r;
  return v;
}
