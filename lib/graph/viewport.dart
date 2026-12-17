/// Fenêtre d'affichage du grapheur : conversion monde ↔ écran,
/// graduations « jolies » (1, 2, 5 × 10ⁿ) ou en multiples de π.
library;

import 'dart:math' as m;
import 'dart:ui';

class GraphViewport {
  /// Centre du repère (coordonnées monde) et échelle (pixels par unité).
  double cx, cy;
  double sx, sy;
  Size size;

  GraphViewport({this.cx = 0, this.cy = 0, this.sx = 50, this.sy = 50, this.size = const Size(400, 400)});

  GraphViewport copy() => GraphViewport(cx: cx, cy: cy, sx: sx, sy: sy, size: size);

  double get xMin => cx - size.width / 2 / sx;
  double get xMax => cx + size.width / 2 / sx;
  double get yMin => cy - size.height / 2 / sy;
  double get yMax => cy + size.height / 2 / sy;

  double toPx(double x) => (x - cx) * sx + size.width / 2;
  double toPy(double y) => size.height / 2 - (y - cy) * sy;
  Offset toScreen(double x, double y) => Offset(toPx(x), toPy(y));
  double toWx(double px) => (px - size.width / 2) / sx + cx;
  double toWy(double py) => (size.height / 2 - py) / sy + cy;
  Offset toWorld(Offset p) => Offset(toWx(p.dx), toWy(p.dy));

  /// Zoom autour d'un point écran.
  void zoomAt(Offset focal, double fx, [double? fy]) {
    fy ??= fx;
    final w = toWorld(focal);
    sx = (sx * fx).clamp(1e-6, 1e9);
    sy = (sy * fy).clamp(1e-6, 1e9);
    // garder le point sous le curseur
    cx = w.dx - (focal.dx - size.width / 2) / sx;
    cy = w.dy + (focal.dy - size.height / 2) / sy;
  }

  void pan(Offset deltaPx) {
    cx -= deltaPx.dx / sx;
    cy += deltaPx.dy / sy;
  }

  /// Ajuste la fenêtre pour montrer [x0,x1]×[y0,y1].
  void fit(double x0, double x1, double y0, double y1) {
    if (!(x1 > x0)) x1 = x0 + 1;
    if (!(y1 > y0)) y1 = y0 + 1;
    cx = (x0 + x1) / 2;
    cy = (y0 + y1) / 2;
    sx = size.width / (x1 - x0);
    sy = size.height / (y1 - y0);
  }

  /// Échelle par défaut : environ 10 unités de part et d'autre de l'origine
  /// sur la plus petite dimension.
  void reset() {
    cx = 0;
    cy = 0;
    final s = m.min(size.width, size.height) / 2 / 10.5;
    sx = s;
    sy = s;
  }

  Map<String, double> toJson() => {'cx': cx, 'cy': cy, 'sx': sx, 'sy': sy};
  void load(Map<String, dynamic> j) {
    cx = (j['cx'] as num?)?.toDouble() ?? 0;
    cy = (j['cy'] as num?)?.toDouble() ?? 0;
    sx = (j['sx'] as num?)?.toDouble() ?? 50;
    sy = (j['sy'] as num?)?.toDouble() ?? 50;
  }
}

/// Pas de graduation « joli » pour qu'environ [targetPx] pixels séparent
/// deux traits principaux. Retourne (pas principal, nombre de subdivisions).
(double, int) niceStep(double pxPerUnit, {double targetPx = 90}) {
  final raw = targetPx / pxPerUnit;
  final p = m.pow(10, (m.log(raw) / m.ln10).floor()).toDouble();
  final f = raw / p;
  if (f < 1.5) return (p, 5);
  if (f < 3.5) return (2 * p, 4);
  if (f < 7.5) return (5 * p, 5);
  return (10 * p, 5);
}

/// Pas en multiples de π : π/12, π/6, π/4, π/2, π, 2π…
(double, int, int) piStep(double pxPerUnit, {double targetPx = 90}) {
  final raw = targetPx / pxPerUnit / m.pi; // en unités de π
  const fr = [
    (1, 12), (1, 6), (1, 4), (1, 3), (1, 2), (1, 1), (2, 1), (5, 1), (10, 1), (20, 1), (50, 1), (100, 1)
  ];
  for (final (p, q) in fr) {
    if (p / q >= raw * 0.75) return (m.pi * p / q, p, q);
  }
  final (s, _) = niceStep(pxPerUnit / m.pi, targetPx: targetPx);
  return (s * m.pi, s.round(), 1);
}

/// Libellé d'une graduation k·(p/q)π.
String piLabel(int k, int p, int q) {
  // k·p/q réduit
  var num = k * p, den = q;
  final g = _gcd(num.abs(), den);
  num ~/= g;
  den ~/= g;
  if (num == 0) return '0';
  final sign = num < 0 ? '−' : '';
  final a = num.abs();
  final top = a == 1 ? 'π' : '$aπ';
  return den == 1 ? '$sign$top' : '$sign$top/$den';
}

int _gcd(int a, int b) {
  while (b != 0) {
    final t = a % b;
    a = b;
    b = t;
  }
  return a == 0 ? 1 : a;
}

/// Libellé d'une graduation décimale (évite 0.30000000000000004).
String tickLabel(double v, double step) {
  if (v.abs() < step * 1e-6) return '0';
  final av = v.abs();
  if (av >= 1e6 || av < 1e-4) {
    final e = (m.log(av) / m.ln10).floor();
    final mant = v / m.pow(10, e);
    final ms = _trim(mant.toStringAsFixed(2));
    final exp = e.toString().replaceAll('-', '⁻').split('').map((c) => _sup[c] ?? c).join();
    return ms == '1' ? '10$exp' : (ms == '-1' ? '−10$exp' : '$ms×10$exp').replaceAll('-', '−');
  }
  final decimals = m.max(0, -(m.log(step) / m.ln10).floor() + 1);
  return _trim(v.toStringAsFixed(decimals.clamp(0, 12))).replaceAll('-', '−');
}

const _sup = {
  '0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴', '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹', '⁻': '⁻'
};

String _trim(String s) {
  if (!s.contains('.')) return s;
  s = s.replaceFirst(RegExp(r'0+$'), '');
  if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  return s;
}
