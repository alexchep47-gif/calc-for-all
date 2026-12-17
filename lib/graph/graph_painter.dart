/// Rendu du grapheur : grille, axes gradués, courbes, régions, points,
/// points remarquables et étiquettes.
library;

import 'dart:math' as m;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'graph_controller.dart';
import 'graph_model.dart';
import 'poi.dart';
import 'sampler.dart';
import 'viewport.dart';

class GraphStyle {
  final Color background, minor, major, axis, label, labelHalo, poi, card, cardText;
  const GraphStyle({
    required this.background,
    required this.minor,
    required this.major,
    required this.axis,
    required this.label,
    required this.labelHalo,
    required this.poi,
    required this.card,
    required this.cardText,
  });

  factory GraphStyle.of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final oledBg = Theme.of(context).scaffoldBackgroundColor == Colors.black;
    return dark
        ? GraphStyle(
            background: oledBg ? Colors.black : const Color(0xFF15171C),
            minor: const Color(0xFF23262E),
            major: const Color(0xFF353A45),
            axis: const Color(0xFFC9CED8),
            label: const Color(0xFFC9CED8),
            labelHalo: oledBg ? Colors.black : const Color(0xFF15171C),
            poi: const Color(0xFF9AA1AE),
            card: const Color(0xFF2A2E37),
            cardText: Colors.white,
          )
        : const GraphStyle(
            background: Colors.white,
            minor: Color(0xFFF0F0F0),
            major: Color(0xFFD9D9D9),
            axis: Color(0xFF222222),
            label: Color(0xFF333333),
            labelHalo: Colors.white,
            poi: Color(0xFF7A7A7A),
            card: Colors.white,
            cardText: Color(0xFF1B1B1F),
          );
  }
}

/// Point de suivi (trace) affiché sur une courbe.
class TracePoint {
  final double x, y;
  final int itemId;
  const TracePoint(this.x, this.y, this.itemId);
}

class GraphPainter extends CustomPainter {
  final GraphController c;
  final GraphStyle style;
  final TracePoint? trace;
  final bool export;
  GraphPainter(this.c, this.style, {this.trace, this.export = false}) : super(repaint: c);

  GraphViewport get vp => c.vp;

  @override
  void paint(Canvas canvas, Size size) {
    vp.size = size;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = style.background);
    final usePi = c.usePi;
    if (c.showGrid) _grid(canvas, size, usePi);
    _regions(canvas);
    if (c.showAxes) _axes(canvas, size, usePi);
    _curves(canvas);
    _points(canvas);
    _pois(canvas);
    _trace(canvas);
    canvas.restore();
  }

  // ---------------- grille ----------------
  (double, int, double, int, int) _stepX(bool usePi) {
    if (usePi) {
      final (s, p, q) = piStep(vp.sx);
      return (s, 4, s, p, q);
    }
    final (s, sub) = niceStep(vp.sx);
    return (s, sub, s, 1, 1);
  }

  void _grid(Canvas canvas, Size size, bool usePi) {
    final minorP = Paint()
      ..color = style.minor
      ..strokeWidth = 1;
    final majorP = Paint()
      ..color = style.major
      ..strokeWidth = 1;
    final (sxStep, sxSub, _, _, _) = _stepX(usePi);
    final (syStep, sySub) = niceStep(vp.sy);
    if (c.showMinorGrid) {
      _lines(canvas, size, sxStep / sxSub, syStep / sySub, minorP);
    }
    _lines(canvas, size, sxStep, syStep, majorP);
  }

  void _lines(Canvas canvas, Size size, double dx, double dy, Paint p) {
    if (dx * vp.sx >= 4) {
      final i0 = (vp.xMin / dx).floor(), i1 = (vp.xMax / dx).ceil();
      for (var i = i0; i <= i1 && i - i0 < 2000; i++) {
        final x = vp.toPx(i * dx).roundToDouble() + 0.5;
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
      }
    }
    if (dy * vp.sy >= 4) {
      final j0 = (vp.yMin / dy).floor(), j1 = (vp.yMax / dy).ceil();
      for (var j = j0; j <= j1 && j - j0 < 2000; j++) {
        final y = vp.toPy(j * dy).roundToDouble() + 0.5;
        canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
      }
    }
  }

  // ---------------- axes ----------------
  void _axes(Canvas canvas, Size size, bool usePi) {
    final p = Paint()
      ..color = style.axis
      ..strokeWidth = 1.5;
    final ox = vp.toPx(0), oy = vp.toPy(0);
    if (ox >= 0 && ox <= size.width) canvas.drawLine(Offset(ox, 0), Offset(ox, size.height), p);
    if (oy >= 0 && oy <= size.height) canvas.drawLine(Offset(0, oy), Offset(size.width, oy), p);
    // flèches
    if (oy >= 0 && oy <= size.height) {
      final path = Path()
        ..moveTo(size.width - 1, oy)
        ..lineTo(size.width - 9, oy - 4.5)
        ..lineTo(size.width - 9, oy + 4.5)
        ..close();
      canvas.drawPath(path, Paint()..color = style.axis);
    }
    if (ox >= 0 && ox <= size.width) {
      final path = Path()
        ..moveTo(ox, 1)
        ..lineTo(ox - 4.5, 9)
        ..lineTo(ox + 4.5, 9)
        ..close();
      canvas.drawPath(path, Paint()..color = style.axis);
    }
    if (!c.showLabels) return;

    // graduations de l'axe des abscisses
    final (sx, _, _, pp, qq) = _stepX(usePi);
    final labelY = oy.clamp(2.0, size.height - 20.0);
    final i0 = (vp.xMin / sx).floor(), i1 = (vp.xMax / sx).ceil();
    for (var i = i0; i <= i1 && i - i0 < 400; i++) {
      if (i == 0) continue;
      final x = vp.toPx(i * sx);
      if (x < 8 || x > size.width - 8) continue;
      final t = usePi ? piLabel(i, pp, qq) : tickLabel(i * sx, sx);
      final below = labelY + 4;
      _label(canvas, t, Offset(x, below), center: true, above: oy > size.height - 22);
    }
    // ordonnées
    final (sy, _) = niceStep(vp.sy);
    final j0 = (vp.yMin / sy).floor(), j1 = (vp.yMax / sy).ceil();
    for (var j = j0; j <= j1 && j - j0 < 400; j++) {
      if (j == 0) continue;
      final y = vp.toPy(j * sy);
      if (y < 8 || y > size.height - 8) continue;
      final t = tickLabel(j * sy, sy);
      final tp = _tp(t, 12);
      var x = ox - 6 - tp.width;
      if (x < 2) x = m.max(ox + 6, 4.0);
      if (x + tp.width > size.width - 2) x = size.width - tp.width - 4;
      _drawHalo(canvas, tp, Offset(x, y - tp.height / 2));
    }
    // origine
    if (ox > 10 && ox < size.width && oy > 0 && oy < size.height - 10) {
      final tp = _tp('0', 12);
      _drawHalo(canvas, tp, Offset(ox - tp.width - 5, oy + 3));
    }
  }

  TextPainter _tp(String s, double size, {Color? color, FontWeight? weight}) => TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            color: color ?? style.label,
            fontSize: size,
            fontWeight: weight,
            fontFeatures: const [ui.FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

  void _drawHalo(Canvas canvas, TextPainter tp, Offset at) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(at.dx - 2, at.dy - 1, tp.width + 4, tp.height + 2), const Radius.circular(3)),
      Paint()..color = style.labelHalo.withValues(alpha: 0.85),
    );
    tp.paint(canvas, at);
  }

  void _label(Canvas canvas, String t, Offset at, {bool center = false, bool above = false}) {
    final tp = _tp(t, 12);
    var x = center ? at.dx - tp.width / 2 : at.dx;
    final y = above ? at.dy - tp.height - 10 : at.dy;
    x = x.clamp(2.0, vp.size.width - tp.width - 2);
    _drawHalo(canvas, tp, Offset(x, y));
  }

  // ---------------- courbes ----------------
  Paint _stroke(Color col, {double w = 2.5}) => Paint()
    ..color = col
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  void _drawPolylines(Canvas canvas, List<Polyline> lines, Paint p, {bool dashed = false}) {
    for (final l in lines) {
      if (l.length < 2) continue;
      if (dashed) {
        _dashed(canvas, l, p);
        continue;
      }
      final path = Path()..moveTo(l[0].dx, l[0].dy);
      for (var i = 1; i < l.length; i++) {
        path.lineTo(l[i].dx, l[i].dy);
      }
      canvas.drawPath(path, p);
    }
  }

  void _dashed(Canvas canvas, Polyline l, Paint p, {double on = 9, double off = 6}) {
    var draw = true;
    var left = on;
    final path = Path();
    var prev = l[0];
    path.moveTo(prev.dx, prev.dy);
    for (var i = 1; i < l.length; i++) {
      var cur = l[i];
      var segLen = (cur - prev).distance;
      while (segLen > 0) {
        final step = m.min(left, segLen);
        final t = step / segLen;
        final next = Offset.lerp(prev, cur, t)!;
        if (draw) {
          path.lineTo(next.dx, next.dy);
        } else {
          path.moveTo(next.dx, next.dy);
        }
        left -= step;
        segLen -= step;
        prev = next;
        if (left <= 0) {
          draw = !draw;
          left = draw ? on : off;
        }
      }
      prev = cur;
    }
    canvas.drawPath(path, p);
  }

  void _regions(Canvas canvas) {
    for (final cp in c.plots) {
      final it = cp.item;
      if (it.kind != PlotKind.inequality) continue;
      final col = Color(it.color);
      final fill = Paint()..color = col.withValues(alpha: 0.22);
      if (cp.yIneq && cp.fx != null) {
        // y > f(x) : remplissage entre la courbe et le bord
        final lines = sampleFunction(cp.fx!, vp);
        for (final l in lines) {
          if (l.length < 2) continue;
          final edge = cp.yAbove ? -10.0 : vp.size.height + 10;
          final path = Path()..moveTo(l.first.dx, edge);
          for (final p in l) {
            path.lineTo(p.dx, p.dy);
          }
          path
            ..lineTo(l.last.dx, edge)
            ..close();
          canvas.drawPath(path, fill);
        }
        // zones où f n'est pas définie : rien (comme une vraie restriction)
        _drawPolylines(canvas, lines, _stroke(col), dashed: !cp.op.contains('='));
      } else if (cp.h != null) {
        final rects = inequalityRegion(cp.h!, cp.op, vp);
        final path = Path();
        for (final r in rects) {
          path.addRect(r);
        }
        canvas.drawPath(path, fill);
        final segs = marchingSquares(cp.h!, vp);
        _drawSegments(canvas, segs, _stroke(col), dashed: !cp.op.contains('='));
      }
    }
  }

  void _drawSegments(Canvas canvas, List<Offset> segs, Paint p, {bool dashed = false}) {
    if (dashed) {
      // pointillés approximatifs : un segment sur deux
      for (var i = 0; i + 1 < segs.length; i += 2) {
        if ((i ~/ 2) % 3 == 2) continue;
        canvas.drawLine(segs[i], segs[i + 1], p);
      }
      return;
    }
    final path = Path();
    for (var i = 0; i + 1 < segs.length; i += 2) {
      path
        ..moveTo(segs[i].dx, segs[i].dy)
        ..lineTo(segs[i + 1].dx, segs[i + 1].dy);
    }
    canvas.drawPath(path, p);
  }

  void _curves(Canvas canvas) {
    for (final cp in c.plots) {
      final it = cp.item;
      if (it.kind == PlotKind.inequality || it.kind == PlotKind.point) continue;
      final col = Color(it.color);
      final selected = c.selectedId == it.id && !export;
      final paint = _stroke(col, w: selected ? 3.4 : 2.5);
      List<Polyline>? lines;
      if (cp.fx != null) {
        lines = sampleFunction(cp.fx!, vp);
      } else if (cp.gy != null) {
        lines = sampleFunction(cp.gy!, vp, swap: true);
      } else if (cp.px != null && cp.py != null) {
        lines = sampleParametric(cp.px!, cp.py!, it.tMin, it.tMax, vp);
      } else if (cp.h != null) {
        final segs = marchingSquares(cp.h!, vp, cell: 3);
        if (selected) _drawSegments(canvas, segs, _stroke(col.withValues(alpha: 0.25), w: 8));
        _drawSegments(canvas, segs, paint, dashed: it.dashed);
        continue;
      }
      if (lines == null) continue;
      if (selected) _drawPolylines(canvas, lines, _stroke(col.withValues(alpha: 0.22), w: 9));
      _drawPolylines(canvas, lines, paint, dashed: it.dashed);
    }
  }

  void _points(Canvas canvas) {
    for (final cp in c.plots) {
      final pt = cp.point;
      if (pt == null) continue;
      final o = vp.toScreen(pt.$1, pt.$2);
      if (o.dx < -20 || o.dy < -20 || o.dx > vp.size.width + 20 || o.dy > vp.size.height + 20) continue;
      canvas.drawCircle(o, 6.5, Paint()..color = style.background);
      canvas.drawCircle(o, 5, Paint()..color = Color(cp.item.color));
      if (c.showLabels) {
        final t = '(${GraphController.coord(pt.$1)}, ${GraphController.coord(pt.$2)})';
        _card(canvas, t, o, Color(cp.item.color), small: true);
      }
    }
  }

  void _pois(Canvas canvas) {
    if (export) {
      // export : seulement les points épinglés
      for (final p in c.pinned) {
        final o = vp.toScreen(p.x, p.y);
        canvas.drawCircle(o, 4.5, Paint()..color = style.poi);
        _card(canvas, _poiText(p), o, _colorOf(p.itemId));
      }
      return;
    }
    final pois = c.visiblePois();
    for (final p in pois) {
      final o = vp.toScreen(p.x, p.y);
      canvas.drawCircle(o, 5.5, Paint()..color = style.background);
      canvas.drawCircle(o, 4.2, Paint()..color = style.poi);
    }
    for (final p in c.pinned) {
      final o = vp.toScreen(p.x, p.y);
      if (o.dx < -40 || o.dx > vp.size.width + 40 || o.dy < -40 || o.dy > vp.size.height + 40) continue;
      canvas.drawCircle(o, 5.5, Paint()..color = style.background);
      canvas.drawCircle(o, 4.2, Paint()..color = _colorOf(p.itemId));
      _card(canvas, _poiText(p), o, _colorOf(p.itemId));
    }
  }

  Color _colorOf(int id) => Color(c.byId(id)?.color ?? 0xFF777777);

  static String poiKindLabel(PoiKind k, bool fr) => switch (k) {
        PoiKind.root => fr ? 'zéro' : 'root',
        PoiKind.max => 'max',
        PoiKind.min => 'min',
        PoiKind.yIntercept => fr ? 'ordonnée origine' : 'y-intercept',
        PoiKind.intersection => fr ? 'intersection' : 'intersection',
      };

  String _poiText(Poi p) => '(${GraphController.coord(p.x)}, ${GraphController.coord(p.y)})';

  void _card(Canvas canvas, String text, Offset at, Color accent, {bool small = false}) {
    final tp = _tp(text, small ? 12 : 13, color: style.cardText, weight: FontWeight.w500);
    const padH = 8.0, padV = 5.0;
    final w = tp.width + padH * 2, h = tp.height + padV * 2;
    var x = at.dx + 10, y = at.dy - h - 10;
    if (x + w > vp.size.width - 4) x = at.dx - w - 10;
    if (y < 4) y = at.dy + 10;
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(6));
    canvas.drawRRect(r.shift(const Offset(0, 1)), Paint()..color = Colors.black.withValues(alpha: 0.12));
    canvas.drawRRect(r, Paint()..color = style.card);
    canvas.drawRRect(
        r,
        Paint()
          ..color = accent.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    tp.paint(canvas, Offset(x + padH, y + padV));
  }

  void _trace(Canvas canvas) {
    final t = trace;
    if (t == null || export) return;
    final o = vp.toScreen(t.x, t.y);
    final col = _colorOf(t.itemId);
    canvas.drawCircle(o, 8, Paint()..color = col.withValues(alpha: 0.25));
    canvas.drawCircle(o, 5, Paint()..color = col);
    _card(canvas, '(${GraphController.coord(t.x)}, ${GraphController.coord(t.y)})', o, col);
  }

  @override
  bool shouldRepaint(covariant GraphPainter old) =>
      old.trace != trace || old.style != style || old.c != c;
}
