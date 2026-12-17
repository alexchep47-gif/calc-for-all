/// Échantillonnage des courbes pour l'affichage :
///  - fonctions y = f(x) : subdivision adaptative, coupure aux
///    discontinuités (asymptotes, sauts), prolongement aux bords du domaine ;
///  - courbes paramétriques et polaires : subdivision selon la distance écran ;
///  - courbes implicites F(x, y) = 0 : marching squares avec rejet des pôles ;
///  - régions d'inégalités : grille de cellules.
library;

import 'dart:math' as m;
import 'dart:typed_data';
import 'dart:ui';

import 'viewport.dart';

typedef F1 = double Function(double);
typedef F2 = double Function(double, double);

/// Polyligne en coordonnées écran.
typedef Polyline = List<Offset>;

const int _maxDepth = 9;

/// Trace y = f(x) sur la fenêtre. Les points sont en coordonnées écran.
List<Polyline> sampleFunction(F1 f, GraphViewport vp, {double? xFrom, double? xTo, bool swap = false}) {
  final w = swap ? vp.size.height : vp.size.width;
  final a = xFrom ?? (swap ? vp.yMin : vp.xMin);
  final b = xTo ?? (swap ? vp.yMax : vp.xMax);
  if (!(b > a)) return const [];
  final n = (w / 2).clamp(64, 1400).round(); // un échantillon tous les 2 px, puis raffinement
  final lines = <Polyline>[];
  var cur = <Offset>[];

  // coordonnées écran du point (x, y) selon l'orientation
  final hpx = swap ? vp.size.width : vp.size.height;
  final ppu = swap ? vp.sx : vp.sy; // pixels par unité sur l'axe des valeurs
  final ppuArg = swap ? vp.sy : vp.sx;
  Offset scr(double x, double y) {
    // borne pour éviter des coordonnées gigantesques
    if (swap) {
      final px = vp.toPx(y).clamp(-4.0 * hpx, 5.0 * hpx);
      return Offset(px, vp.toPy(x));
    }
    final py = vp.toPy(y).clamp(-4.0 * hpx, 5.0 * hpx);
    return Offset(vp.toPx(x), py);
  }

  double fy(double x) {
    try {
      final v = f(x);
      return v;
    } catch (_) {
      return double.nan;
    }
  }

  void flush() {
    if (cur.length >= 2) {
      lines.add(cur);
    } else if (cur.length == 1) {
      lines.add([cur[0], cur[0]]); // point isolé
    }
    cur = <Offset>[];
  }

  void addPt(double x, double y) {
    final p = scr(x, y);
    if (cur.isNotEmpty) {
      final last = cur.last;
      if ((last.dx - p.dx).abs() < 0.25 && (last.dy - p.dy).abs() < 0.25) return;
    }
    cur.add(p);
  }

  // Bord de domaine : recherche dichotomique de la limite entre fini et NaN.
  (double, double)? edge(double xFinite, double xNan) {
    var a0 = xFinite, b0 = xNan;
    double ya = fy(a0);
    for (var i = 0; i < 40; i++) {
      final mid = (a0 + b0) / 2;
      final ym = fy(mid);
      if (ym.isFinite) {
        a0 = mid;
        ya = ym;
      } else {
        b0 = mid;
      }
      if ((b0 - a0).abs() * ppuArg < 0.05) break;
    }
    return ya.isFinite ? (a0, ya) : null;
  }

  // tolérance : 0,35 px
  final tol = 0.35 / ppu;
  final jump = 2.0 / ppu; // saut résiduel au niveau max => discontinuité

  void seg(double x0, double y0, double x1, double y1, int depth) {
    final xm = (x0 + x1) / 2;
    final ym = fy(xm);
    final f0 = y0.isFinite, f1 = y1.isFinite, fm = ym.isFinite;
    if (!f0 && !f1 && !fm) {
      if (depth < 4) {
        // petit îlot de domaine possible (ex. √(1−100x²))
        seg(x0, y0, xm, ym, depth + 1);
        seg(xm, ym, x1, y1, depth + 1);
      }
      return;
    }
    if (depth >= _maxDepth) {
      if (f0 && f1) {
        if ((y1 - y0).abs() > jump && (y1 - y0).abs() * ppu > 2) {
          flush();
          addPt(x1, y1);
        } else {
          addPt(x1, y1);
        }
      } else if (f0 && !f1) {
        final e = edge(x0, x1);
        if (e != null) addPt(e.$1, e.$2);
        flush();
      } else if (!f0 && f1) {
        final e = edge(x1, x0);
        flush();
        if (e != null) addPt(e.$1, e.$2);
        addPt(x1, y1);
      }
      return;
    }
    if (f0 && f1 && fm) {
      final lin = (y0 + y1) / 2;
      // lisse et non oscillant : on trace directement
      if ((ym - lin).abs() < tol && depth >= 1) {
        addPt(x1, y1);
        return;
      }
      // les deux extrémités hors écran du même côté : inutile de raffiner
      final top = swap ? vp.xMax : vp.yMax, bot = swap ? vp.xMin : vp.yMin;
      final span = top - bot;
      if (depth >= 3 &&
          ((y0 > top + span && y1 > top + span && ym > top + span) ||
              (y0 < bot - span && y1 < bot - span && ym < bot - span))) {
        // mais attention aux sauts de signe (asymptote) : déjà exclus ici
        flush();
        addPt(x1, y1);
        return;
      }
    }
    seg(x0, y0, xm, ym, depth + 1);
    seg(xm, ym, x1, y1, depth + 1);
  }

  final h = (b - a) / n;
  var x0 = a;
  var y0 = fy(x0);
  if (y0.isFinite) addPt(x0, y0);
  for (var i = 1; i <= n; i++) {
    final x1 = a + i * h;
    final y1 = fy(x1);
    seg(x0, y0, x1, y1, 0);
    x0 = x1;
    y0 = y1;
  }
  flush();
  return lines;
}

/// Courbe paramétrique (x(t), y(t)), t ∈ [t0, t1].
List<Polyline> sampleParametric(F1 fx, F1 fy, double t0, double t1, GraphViewport vp) {
  final lines = <Polyline>[];
  var cur = <Offset>[];
  final big = 6.0 * m.max(vp.size.width, vp.size.height);
  Offset? at(double t) {
    try {
      final x = fx(t), y = fy(t);
      if (!x.isFinite || !y.isFinite) return null;
      final p = vp.toScreen(x, y);
      if (p.dx.abs() > big || p.dy.abs() > big) return null;
      return p;
    } catch (_) {
      return null;
    }
  }

  void flush() {
    if (cur.length >= 2) lines.add(cur);
    cur = <Offset>[];
  }

  const n = 1200;
  final h = (t1 - t0) / n;
  var tPrev = t0;
  var pPrev = at(t0);
  if (pPrev != null) cur.add(pPrev);

  void seg(double ta, Offset? pa, double tb, Offset? pb, int depth) {
    if (pa == null && pb == null) return;
    if (depth >= 8) {
      if (pa != null && pb != null) {
        if ((pa - pb).distance > 40) {
          flush();
          cur.add(pb);
        } else {
          cur.add(pb);
        }
      } else if (pb == null) {
        flush();
      } else {
        flush();
        cur.add(pb);
      }
      return;
    }
    if (pa != null && pb != null) {
      final tm = (ta + tb) / 2;
      final pm = at(tm);
      if (pm != null) {
        final mid = Offset((pa.dx + pb.dx) / 2, (pa.dy + pb.dy) / 2);
        if ((pm - mid).distance < 0.5 && (pa - pb).distance < 6) {
          cur.add(pb);
          return;
        }
      }
      seg(ta, pa, tm, pm, depth + 1);
      seg(tm, pm, tb, pb, depth + 1);
      return;
    }
    final tm = (ta + tb) / 2;
    final pm = at(tm);
    seg(ta, pa, tm, pm, depth + 1);
    seg(tm, pm, tb, pb, depth + 1);
  }

  for (var i = 1; i <= n; i++) {
    final t = t0 + i * h;
    final p = at(t);
    seg(tPrev, pPrev, t, p, 0);
    tPrev = t;
    pPrev = p;
  }
  flush();
  return lines;
}

/// Courbe implicite h(x, y) = 0 : segments écran (paires de points).
List<Offset> marchingSquares(F2 h, GraphViewport vp, {double cell = 4}) {
  final w = vp.size.width, ht = vp.size.height;
  final nx = (w / cell).ceil() + 1, ny = (ht / cell).ceil() + 1;
  final vals = Float64List(nx * ny);
  for (var j = 0; j < ny; j++) {
    final y = vp.toWy(j * cell);
    for (var i = 0; i < nx; i++) {
      double v;
      try {
        v = h(vp.toWx(i * cell), y);
      } catch (_) {
        v = double.nan;
      }
      vals[j * nx + i] = v;
    }
  }
  final out = <Offset>[];
  Offset interp(double x0, double y0, double v0, double x1, double y1, double v1) {
    final t = v0 / (v0 - v1);
    return Offset(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t);
  }

  for (var j = 0; j < ny - 1; j++) {
    for (var i = 0; i < nx - 1; i++) {
      final a = vals[j * nx + i], b = vals[j * nx + i + 1];
      final c = vals[(j + 1) * nx + i + 1], d = vals[(j + 1) * nx + i];
      if (!a.isFinite || !b.isFinite || !c.isFinite || !d.isFinite) continue;
      var code = 0;
      if (a > 0) code |= 1;
      if (b > 0) code |= 2;
      if (c > 0) code |= 4;
      if (d > 0) code |= 8;
      if (code == 0 || code == 15) continue;
      final x0 = i * cell, y0 = j * cell, x1 = x0 + cell, y1 = y0 + cell;
      // points sur les arêtes : haut (a-b), droite (b-c), bas (d-c), gauche (a-d)
      Offset top() => interp(x0, y0, a, x1, y0, b);
      Offset right() => interp(x1, y0, b, x1, y1, c);
      Offset bottom() => interp(x0, y1, d, x1, y1, c);
      Offset left() => interp(x0, y0, a, x0, y1, d);
      final segs = <(Offset, Offset)>[];
      switch (code) {
        case 1 || 14:
          segs.add((left(), top()));
        case 2 || 13:
          segs.add((top(), right()));
        case 3 || 12:
          segs.add((left(), right()));
        case 4 || 11:
          segs.add((right(), bottom()));
        case 6 || 9:
          segs.add((top(), bottom()));
        case 7 || 8:
          segs.add((left(), bottom()));
        case 5 || 10:
          // point selle : décision par la valeur au centre
          double center;
          try {
            center = h(vp.toWx(x0 + cell / 2), vp.toWy(y0 + cell / 2));
          } catch (_) {
            center = double.nan;
          }
          final aPos = a > 0;
          if ((center > 0) == aPos) {
            segs.add((left(), bottom()));
            segs.add((top(), right()));
          } else {
            segs.add((left(), top()));
            segs.add((right(), bottom()));
          }
      }
      // rejet des pôles : au milieu du segment, |h| doit rester petit
      final maxCorner = m.max(m.max(a.abs(), b.abs()), m.max(c.abs(), d.abs()));
      for (final (p, q) in segs) {
        final mid = Offset((p.dx + q.dx) / 2, (p.dy + q.dy) / 2);
        double hv;
        try {
          hv = h(vp.toWx(mid.dx), vp.toWy(mid.dy));
        } catch (_) {
          hv = double.nan;
        }
        if (!hv.isFinite || hv.abs() > maxCorner * 1.5 + 1e-12) continue;
        out
          ..add(p)
          ..add(q);
      }
    }
  }
  return out;
}

/// Région { h(x, y) vérifie la relation } : rectangles écran à remplir
/// (cellules fusionnées par lignes).
List<Rect> inequalityRegion(F2 h, String op, GraphViewport vp, {double cell = 3}) {
  bool ok(double v) => switch (op) {
        '<' => v < 0,
        '<=' => v <= 0,
        '>' => v > 0,
        _ => v >= 0,
      };
  final rects = <Rect>[];
  final w = vp.size.width, ht = vp.size.height;
  for (var py = 0.0; py < ht; py += cell) {
    final y = vp.toWy(py + cell / 2);
    double? start;
    for (var px = 0.0; px <= w; px += cell) {
      bool inside = false;
      if (px < w) {
        try {
          final v = h(vp.toWx(px + cell / 2), y);
          inside = v.isFinite && ok(v);
        } catch (_) {}
      }
      if (inside) {
        start ??= px;
      } else if (start != null) {
        rects.add(Rect.fromLTRB(start, py, px, py + cell));
        start = null;
      }
    }
  }
  return rects;
}
