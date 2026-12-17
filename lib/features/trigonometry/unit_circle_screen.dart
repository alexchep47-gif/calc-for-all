import 'dart:math' as m;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../math/printer.dart';
import '../../widgets/common.dart';

/// Valeurs exactes pour un angle de référence (multiple de 15°) : (sin, cos, tan).
const _ref = <int, (String, String, String)>{
  0: ('0', '1', '0'),
  15: ('(√6 − √2)/4', '(√6 + √2)/4', '2 − √3'),
  30: ('1/2', '√3/2', '√3/3'),
  45: ('√2/2', '√2/2', '1'),
  60: ('√3/2', '1/2', '√3'),
  75: ('(√6 + √2)/4', '(√6 − √2)/4', '2 + √3'),
  90: ('1', '0', '∄'),
};

String _neg(String s) {
  if (s == '0') return '0';
  if (!s.contains(' ')) return '−$s';
  return s.startsWith('(') ? '−$s' : '−($s)';
}

/// Valeurs exactes (sin, cos, tan) d'un angle multiple de 15°, sinon null.
(String, String, String)? exactTrig(int deg) {
  final d = ((deg % 360) + 360) % 360;
  if (d % 15 != 0) return null;
  final q = d ~/ 90;
  final r = d % 90;
  // angle de référence et signes par quadrant
  int refAngle;
  int sSin, sCos;
  switch (q) {
    case 0:
      refAngle = r;
      sSin = 1;
      sCos = 1;
    case 1:
      refAngle = 90 - r;
      sSin = 1;
      sCos = -1;
    case 2:
      refAngle = r;
      sSin = -1;
      sCos = -1;
    default:
      refAngle = 90 - r;
      sSin = -1;
      sCos = 1;
  }
  final (s, c, t) = _ref[refAngle]!;
  final sinS = sSin > 0 ? s : _neg(s);
  final cosS = sCos > 0 ? c : _neg(c);
  String tanS;
  if (t == '∄') {
    tanS = '∄';
  } else {
    tanS = sSin * sCos > 0 ? t : _neg(t);
  }
  // pour 90° et 270° : tan indéfinie
  if (d == 90 || d == 270) tanS = '∄';
  if (d == 0 || d == 180) tanS = '0';
  return (sinS, cosS, tanS);
}

class UnitCircleScreen extends StatefulWidget {
  const UnitCircleScreen({super.key});

  @override
  State<UnitCircleScreen> createState() => _UnitCircleScreenState();
}

class _UnitCircleScreenState extends State<UnitCircleScreen> {
  double _theta = m.pi / 6; // radians
  bool _snap = true;
  final _input = TextEditingController(text: 'π/6');
  String? _error;

  void _setFromPoint(Offset local, Size size) {
    final c = size.center(Offset.zero);
    var a = m.atan2(-(local.dy - c.dy), local.dx - c.dx);
    if (a < 0) a += 2 * m.pi;
    if (_snap) {
      final step = m.pi / 12;
      final snapped = (a / step).round() * step;
      if ((snapped - a).abs() < 0.06) a = snapped % (2 * m.pi);
    }
    setState(() {
      _theta = a;
      _input.text = exactForm(a);
      _error = null;
    });
  }

  void _applyInput() {
    final fr = isFr(context);
    final v = readNumber(_input.text);
    setState(() {
      if (v == null) {
        _error = fr ? 'Angle invalide. Exemples : π/3, 2π/3, 1.2' : 'Invalid angle. Examples: π/3, 2π/3, 1.2';
      } else {
        _error = null;
        _theta = v;
      }
    });
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final deg = _theta * 180 / m.pi;
    final degRounded = deg.roundToDouble();
    final exact = (deg - degRounded).abs() < 1e-9 ? exactTrig(degRounded.toInt()) : null;
    final s = m.sin(_theta), c = m.cos(_theta);
    final tanUndef = c.abs() < 1e-12;
    final scheme = Theme.of(context).colorScheme;
    return ModuleScaffold(
      title: fr ? 'Cercle trigonométrique' : 'Unit circle',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            child: Column(
              children: [
                Text(
                  fr ? 'Faites glisser le point M sur le cercle' : 'Drag point M around the circle',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                AspectRatio(
                  aspectRatio: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: LayoutBuilder(builder: (context, box) {
                      final size = Size(box.maxWidth, box.maxHeight);
                      return Semantics(
                        label: fr ? 'Cercle trigonométrique, angle ${formatNumber(deg, digits: 4)} degrés' : 'Unit circle, angle ${formatNumber(deg, digits: 4)} degrees',
                        child: Focus(
                          onKeyEvent: (n, e) {
                            if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
                            if (e.logicalKey == LogicalKeyboardKey.arrowRight || e.logicalKey == LogicalKeyboardKey.arrowUp) {
                              setState(() => _theta += m.pi / 12);
                            } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft || e.logicalKey == LogicalKeyboardKey.arrowDown) {
                              setState(() => _theta -= m.pi / 12);
                            } else {
                              return KeyEventResult.ignored;
                            }
                            _input.text = exactForm(_theta);
                            return KeyEventResult.handled;
                          },
                          child: GestureDetector(
                            onPanDown: (d) => _setFromPoint(d.localPosition, size),
                            onPanUpdate: (d) => _setFromPoint(d.localPosition, size),
                            child: CustomPaint(
                              size: size,
                              painter: _CirclePainter(_theta, scheme, Theme.of(context).textTheme.bodySmall!),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: NumField(label: fr ? 'Angle θ (rad)' : 'Angle θ (rad)', controller: _input, onSubmitted: _applyInput),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(onPressed: _applyInput, child: const Text('OK')),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(fr ? 'Aimanter aux angles remarquables (15°)' : 'Snap to special angles (15°)'),
                  value: _snap,
                  onChanged: (v) => setState(() => _snap = v),
                ),
              ],
            ),
          ),
          if (_error != null) ErrorNote(_error!),
          SectionCard(
            title: fr ? 'Valeurs' : 'Values',
            child: Column(
              children: [
                ResultRow(label: 'θ', value: '${exactForm(_theta)} rad = ${formatNumber(deg, digits: 8)}°'),
                ResultRow(
                  label: fr ? 'Mesure principale' : 'Principal measure',
                  value: exactForm(m.atan2(s, c)),
                ),
                ResultRow(label: 'sin θ', value: exact != null ? '${exact.$1} ≈ ${formatNumber(s, digits: 8)}' : formatNumber(s, digits: 10), emphasize: true),
                ResultRow(label: 'cos θ', value: exact != null ? '${exact.$2} ≈ ${formatNumber(c, digits: 8)}' : formatNumber(c, digits: 10), emphasize: true),
                ResultRow(
                  label: 'tan θ',
                  value: tanUndef ? (fr ? 'non définie' : 'undefined') : (exact != null ? '${exact.$3} ≈ ${formatNumber(s / c, digits: 8)}' : formatNumber(s / c, digits: 10)),
                ),
                ResultRow(label: 'sin²θ + cos²θ', value: formatNumber(s * s + c * c)),
              ],
            ),
          ),
          SectionCard(
            title: fr ? 'Angles remarquables' : 'Special angles',
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 20,
                columns: const [
                  DataColumn(label: Text('θ')),
                  DataColumn(label: Text('°')),
                  DataColumn(label: Text('sin')),
                  DataColumn(label: Text('cos')),
                  DataColumn(label: Text('tan')),
                ],
                rows: [
                  for (final d in const [0, 30, 45, 60, 90, 120, 135, 150, 180, 270])
                    DataRow(
                      onSelectChanged: (_) => setState(() {
                        _theta = d * m.pi / 180;
                        _input.text = exactForm(_theta);
                      }),
                      cells: [
                        DataCell(Text(exactForm(d * m.pi / 180))),
                        DataCell(Text('$d')),
                        DataCell(Text(exactTrig(d)!.$1)),
                        DataCell(Text(exactTrig(d)!.$2)),
                        DataCell(Text(exactTrig(d)!.$3)),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CirclePainter extends CustomPainter {
  final double theta;
  final ColorScheme scheme;
  final TextStyle text;
  _CirclePainter(this.theta, this.scheme, this.text);

  void _label(Canvas canvas, String s, Offset at, Color color, {Offset align = const Offset(-0.5, -0.5)}) {
    final tp = TextPainter(text: TextSpan(text: s, style: text.copyWith(color: color, fontWeight: FontWeight.w600)), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, at + Offset(tp.width * align.dx, tp.height * align.dy));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.38;
    final axis = Paint()
      ..color = scheme.onSurface.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(c.dx - r * 1.25, c.dy), Offset(c.dx + r * 1.25, c.dy), axis);
    canvas.drawLine(Offset(c.dx, c.dy - r * 1.25), Offset(c.dx, c.dy + r * 1.25), axis);
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = scheme.onSurface.withValues(alpha: 0.8));
    // graduations remarquables
    final tick = Paint()..color = scheme.onSurface.withValues(alpha: 0.35);
    for (var k = 0; k < 24; k++) {
      final a = k * m.pi / 12;
      final p = c + Offset(m.cos(a), -m.sin(a)) * r;
      canvas.drawCircle(p, k % 2 == 0 ? 3 : 1.8, tick);
    }
    for (final (a, l) in [(0.0, '0'), (m.pi / 2, 'π/2'), (m.pi, 'π'), (3 * m.pi / 2, '3π/2')]) {
      _label(canvas, l, c + Offset(m.cos(a), -m.sin(a)) * (r * 1.14), scheme.onSurface.withValues(alpha: 0.7));
    }
    final cs = m.cos(theta), sn = m.sin(theta);
    final p = c + Offset(cs, -sn) * r;
    // arc d'angle
    var sweep = theta % (2 * m.pi);
    if (sweep < 0) sweep += 2 * m.pi;
    canvas.drawArc(Rect.fromCircle(center: c, radius: r * 0.22), 0, -sweep, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = scheme.tertiary);
    // tangente
    if (cs.abs() > 1e-9) {
      final t = sn / cs;
      if (t.abs() < 3) {
        final tp = Offset(c.dx + r, c.dy - t * r);
        final dash = Paint()
          ..color = Colors.green.shade600
          ..strokeWidth = 2.5;
        canvas.drawLine(Offset(c.dx + r, c.dy), tp, dash);
        canvas.drawLine(c, tp, Paint()
          ..color = Colors.green.shade600.withValues(alpha: 0.35)
          ..strokeWidth = 1);
        _label(canvas, 'tan', Offset(c.dx + r + 6, (c.dy + tp.dy) / 2), Colors.green.shade700, align: const Offset(0, -0.5));
      }
    }
    // projections
    final cosP = Paint()
      ..color = Colors.blue.shade600
      ..strokeWidth = 3.5;
    final sinP = Paint()
      ..color = Colors.red.shade600
      ..strokeWidth = 3.5;
    canvas.drawLine(c, Offset(p.dx, c.dy), cosP);
    canvas.drawLine(Offset(p.dx, c.dy), p, sinP);
    canvas.drawLine(c, p, Paint()
      ..color = scheme.primary
      ..strokeWidth = 2.5);
    canvas.drawLine(p, Offset(c.dx, p.dy), Paint()
      ..color = Colors.red.shade300
      ..strokeWidth = 1);
    _label(canvas, 'cos', Offset((c.dx + p.dx) / 2, c.dy + (sn >= 0 ? 12 : -12)), Colors.blue.shade700);
    _label(canvas, 'sin', Offset(p.dx + (cs >= 0 ? 18 : -18), (c.dy + p.dy) / 2), Colors.red.shade700);
    canvas.drawCircle(p, 11, Paint()..color = scheme.primary.withValues(alpha: 0.25));
    canvas.drawCircle(p, 6, Paint()..color = scheme.primary);
    _label(canvas, 'M', p + Offset(cs * 18, -sn * 18), scheme.primary);
  }

  @override
  bool shouldRepaint(_CirclePainter old) => old.theta != theta || old.scheme != scheme;
}
