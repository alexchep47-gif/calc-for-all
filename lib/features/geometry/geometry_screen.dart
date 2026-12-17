import 'dart:math' as m;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../math/printer.dart';
import '../../core/settings.dart';
import '../../widgets/common.dart';

typedef _Out = (List<(String, String)>, List<String>);

class _Tool {
  final String id, fr, en;
  final IconData icon;
  final List<(String, String)> fields; // (clé, libellé)
  final Map<String, String> example;
  final _Out Function(Map<String, double?> v, bool fr) run;
  const _Tool(this.id, this.fr, this.en, this.icon, this.fields, this.example, this.run);
}

String _x(double v) {
  final e = exactForm(v);
  final d = formatNumber(v, digits: 8);
  return e == formatNumber(v) ? d : '$e ≈ $d';
}

double _deg(double rad) => rad * 180 / m.pi;

class _Err implements Exception {
  final String msg;
  _Err(this.msg);
}

double _need(Map<String, double?> v, String k, bool fr, {bool positive = true}) {
  final x = v[k];
  if (x == null) throw _Err(fr ? 'Valeur manquante : $k' : 'Missing value: $k');
  if (positive && x <= 0) throw _Err(fr ? '$k doit être strictement positif' : '$k must be positive');
  return x;
}

final _tools = <_Tool>[
  _Tool('pyth', 'Pythagore', 'Pythagoras', Icons.change_history, [('a', 'a'), ('b', 'b'), ('c', 'c (hypoténuse)')],
      {'a': '3', 'b': '4'}, (v, fr) {
    final a = v['a'], b = v['b'], c = v['c'];
    if (a != null && b != null && c == null) {
      final h = m.sqrt(a * a + b * b);
      return ([('c', _x(h))], ['c² = a² + b² = ${_x(a * a)} + ${_x(b * b)} = ${_x(a * a + b * b)}', 'c = √${_x(a * a + b * b)} = ${_x(h)}']);
    }
    final known = a ?? b;
    if (known != null && c != null && (a == null) != (b == null)) {
      if (c <= known) throw _Err(fr ? 'L\'hypoténuse doit être le plus grand côté.' : 'The hypotenuse must be the longest side.');
      final o = m.sqrt(c * c - known * known);
      return ([(a == null ? 'a' : 'b', _x(o))], ['${a == null ? 'a' : 'b'}² = c² − ${a == null ? 'b' : 'a'}² = ${_x(c * c)} − ${_x(known * known)} = ${_x(c * c - known * known)}', '= √${_x(c * c - known * known)} = ${_x(o)}']);
    }
    if (a != null && b != null && c != null) {
      final ok = (a * a + b * b - c * c).abs() < 1e-9 * m.max(1, c * c);
      return ([(fr ? 'Rectangle ?' : 'Right triangle?', ok ? (fr ? 'oui (réciproque de Pythagore)' : 'yes (converse of Pythagoras)') : (fr ? 'non' : 'no'))], ['a² + b² = ${_x(a * a + b * b)}', 'c² = ${_x(c * c)}']);
    }
    throw _Err(fr ? 'Renseignez deux longueurs (laissez vide celle à calculer).' : 'Enter two lengths (leave the unknown empty).');
  }),
  _Tool('triangle', 'Triangle (3 côtés)', 'Triangle (3 sides)', Icons.details, [('a', 'a'), ('b', 'b'), ('c', 'c')],
      {'a': '5', 'b': '6', 'c': '7'}, (v, fr) {
    final a = _need(v, 'a', fr), b = _need(v, 'b', fr), c = _need(v, 'c', fr);
    if (a + b <= c || a + c <= b || b + c <= a) throw _Err(fr ? 'Inégalité triangulaire non respectée.' : 'Triangle inequality violated.');
    final p = (a + b + c) / 2;
    final area = m.sqrt(p * (p - a) * (p - b) * (p - c));
    final aA = m.acos((b * b + c * c - a * a) / (2 * b * c));
    final aB = m.acos((a * a + c * c - b * b) / (2 * a * c));
    final aC = m.pi - aA - aB;
    final r = area / p, R = a * b * c / (4 * area);
    return ([
      (fr ? 'Périmètre' : 'Perimeter', _x(2 * p)),
      (fr ? 'Aire (Héron)' : 'Area (Heron)', _x(area)),
      (fr ? 'Angle Â' : 'Angle Â', '${formatNumber(_deg(aA), digits: 8)}°'),
      (fr ? 'Angle B̂' : 'Angle B̂', '${formatNumber(_deg(aB), digits: 8)}°'),
      (fr ? 'Angle Ĉ' : 'Angle Ĉ', '${formatNumber(_deg(aC), digits: 8)}°'),
      (fr ? 'Rayon inscrit r' : 'Inradius r', _x(r)),
      (fr ? 'Rayon circonscrit R' : 'Circumradius R', _x(R)),
    ], [
      'p = (a + b + c)/2 = ${_x(p)}',
      'S = √(p(p − a)(p − b)(p − c)) = ${_x(area)}',
      'cos Â = (b² + c² − a²)/(2bc)  (Al-Kashi)',
    ]);
  }),
  _Tool('thales', 'Thalès', 'Intercept theorem', Icons.call_split, [('AM', 'AM'), ('AB', 'AB'), ('AN', 'AN'), ('AC', 'AC')],
      {'AM': '2', 'AB': '6', 'AN': '3'}, (v, fr) {
    final am = v['AM'], ab = v['AB'], an = v['AN'], ac = v['AC'];
    final missing = [am, ab, an, ac].where((x) => x == null).length;
    if (missing != 1) throw _Err(fr ? 'Laissez exactement une longueur vide.' : 'Leave exactly one length empty.');
    double r;
    String k;
    if (ac == null) {
      r = an! * ab! / am!;
      k = 'AC';
    } else if (an == null) {
      r = am! * ac / ab!;
      k = 'AN';
    } else if (ab == null) {
      r = am! * ac / an;
      k = 'AB';
    } else {
      r = an * ab / ac;
      k = 'AM';
    }
    return ([(k, _x(r))], ['AM/AB = AN/AC', '$k = ${_x(r)}']);
  }),
  _Tool('circle', 'Cercle / disque', 'Circle / disk', Icons.circle_outlined, [('r', fr0('Rayon r', 'Radius r'))], {'r': '3'}, (v, fr) {
    final r = _need(v, 'r', fr);
    return ([(fr ? 'Diamètre' : 'Diameter', _x(2 * r)), (fr ? 'Périmètre 2πr' : 'Circumference 2πr', _x(2 * m.pi * r)), (fr ? 'Aire πr²' : 'Area πr²', _x(m.pi * r * r))], const []);
  }),
  _Tool('rect', 'Rectangle', 'Rectangle', Icons.crop_landscape, [('L', 'L'), ('l', 'l')], {'L': '8', 'l': '5'}, (v, fr) {
    final a = _need(v, 'L', fr), b = _need(v, 'l', fr);
    return ([(fr ? 'Périmètre' : 'Perimeter', _x(2 * (a + b))), (fr ? 'Aire' : 'Area', _x(a * b)), (fr ? 'Diagonale' : 'Diagonal', _x(m.sqrt(a * a + b * b)))], const []);
  }),
  _Tool('trap', 'Trapèze', 'Trapezoid', Icons.view_agenda_outlined, [('B', fr0('Grande base B', 'Base B')), ('b', fr0('Petite base b', 'Base b')), ('h', fr0('Hauteur h', 'Height h'))],
      {'B': '10', 'b': '6', 'h': '4'}, (v, fr) {
    final bb = _need(v, 'B', fr), b = _need(v, 'b', fr), h = _need(v, 'h', fr);
    return ([(fr ? 'Aire (B + b)h/2' : 'Area (B + b)h/2', _x((bb + b) * h / 2))], const []);
  }),
  _Tool('poly', 'Polygone régulier', 'Regular polygon', Icons.hexagon_outlined, [('n', fr0('Nombre de côtés n', 'Sides n')), ('c', fr0('Côté c', 'Side c'))],
      {'n': '6', 'c': '2'}, (v, fr) {
    final n = _need(v, 'n', fr), c = _need(v, 'c', fr);
    if (n < 3 || n != n.roundToDouble()) throw _Err(fr ? 'n doit être un entier ≥ 3' : 'n must be an integer ≥ 3');
    final apo = c / (2 * m.tan(m.pi / n));
    return ([
      (fr ? 'Périmètre' : 'Perimeter', _x(n * c)),
      (fr ? 'Apothème' : 'Apothem', _x(apo)),
      (fr ? 'Aire' : 'Area', _x(n * c * apo / 2)),
      (fr ? 'Angle intérieur' : 'Interior angle', '${formatNumber(180 * (n - 2) / n)}°'),
    ], const []);
  }),
  _Tool('solids', 'Volumes', 'Volumes', Icons.view_in_ar_outlined, [('r', fr0('Rayon r', 'Radius r')), ('h', fr0('Hauteur h', 'Height h')), ('a', fr0('Arête / côté a', 'Edge a'))],
      {'r': '2', 'h': '5', 'a': '3'}, (v, fr) {
    final r = v['r'], h = v['h'], a = v['a'];
    final out = <(String, String)>[];
    if (a != null && a > 0) out.add((fr ? 'Cube a³' : 'Cube a³', _x(a * a * a)));
    if (r != null && r > 0) {
      out.add((fr ? 'Sphère 4/3πr³' : 'Sphere 4/3πr³', _x(4 / 3 * m.pi * r * r * r)));
      out.add((fr ? 'Aire de la sphère 4πr²' : 'Sphere area 4πr²', _x(4 * m.pi * r * r)));
    }
    if (r != null && h != null && r > 0 && h > 0) {
      out.add((fr ? 'Cylindre πr²h' : 'Cylinder πr²h', _x(m.pi * r * r * h)));
      out.add((fr ? 'Cône πr²h/3' : 'Cone πr²h/3', _x(m.pi * r * r * h / 3)));
    }
    if (a != null && h != null && a > 0 && h > 0) {
      out.add((fr ? 'Pyramide à base carrée a²h/3' : 'Square pyramid a²h/3', _x(a * a * h / 3)));
      out.add((fr ? 'Prisme à base carrée a²h' : 'Square prism a²h', _x(a * a * h)));
    }
    if (out.isEmpty) throw _Err(fr ? 'Renseignez au moins r ou a (positifs).' : 'Enter at least r or a (positive).');
    return (out, const []);
  }),
  _Tool('points', 'Deux points', 'Two points', Icons.timeline, [('xA', 'xA'), ('yA', 'yA'), ('xB', 'xB'), ('yB', 'yB')],
      {'xA': '1', 'yA': '2', 'xB': '4', 'yB': '6'}, (v, fr) {
    final xa = _need(v, 'xA', fr, positive: false), ya = _need(v, 'yA', fr, positive: false);
    final xb = _need(v, 'xB', fr, positive: false), yb = _need(v, 'yB', fr, positive: false);
    final d = m.sqrt((xb - xa) * (xb - xa) + (yb - ya) * (yb - ya));
    final out = <(String, String)>[
      ('AB', _x(d)),
      (fr ? 'Milieu I' : 'Midpoint I', '(${_x((xa + xb) / 2)} ; ${_x((ya + yb) / 2)})'),
      (fr ? 'Vecteur AB' : 'Vector AB', '(${_x(xb - xa)} ; ${_x(yb - ya)})'),
    ];
    if (xa == xb) {
      out.add((fr ? 'Droite (AB)' : 'Line (AB)', 'x = ${_x(xa)}'));
    } else {
      final a = (yb - ya) / (xb - xa), b = ya - a * xa;
      out.add((fr ? 'Droite (AB)' : 'Line (AB)', 'y = ${exactForm(a)}x ${b >= 0 ? '+' : '−'} ${exactForm(b.abs())}'));
    }
    return (out, ['AB = √((xB − xA)² + (yB − yA)²)']);
  }),
  _Tool('vectors', 'Vecteurs 3D', '3D vectors', Icons.open_with, [('ux', 'uₓ'), ('uy', 'u_y'), ('uz', 'u_z'), ('vx', 'vₓ'), ('vy', 'v_y'), ('vz', 'v_z')],
      {'ux': '1', 'uy': '2', 'uz': '3', 'vx': '4', 'vy': '5', 'vz': '6'}, (v, fr) {
    double g(String k) => v[k] ?? 0;
    final u = [g('ux'), g('uy'), g('uz')], w = [g('vx'), g('vy'), g('vz')];
    final dot = u[0] * w[0] + u[1] * w[1] + u[2] * w[2];
    final nu = m.sqrt(u.fold(0.0, (a, b) => a + b * b)), nw = m.sqrt(w.fold(0.0, (a, b) => a + b * b));
    final cross = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]];
    final angle = nu == 0 || nw == 0 ? double.nan : m.acos((dot / (nu * nw)).clamp(-1, 1));
    return ([
      ('‖u‖', _x(nu)),
      ('‖v‖', _x(nw)),
      ('u · v', _x(dot)),
      ('u ∧ v', '(${cross.map(_x).join(' ; ')})'),
      (fr ? 'Angle (u, v)' : 'Angle (u, v)', angle.isNaN ? '—' : '${formatNumber(_deg(angle), digits: 8)}° = ${exactForm(angle)} rad'),
      (fr ? 'Orthogonaux ?' : 'Orthogonal?', dot.abs() < 1e-12 ? (fr ? 'oui' : 'yes') : (fr ? 'non' : 'no')),
      (fr ? 'Colinéaires ?' : 'Collinear?', cross.every((c) => c.abs() < 1e-12) ? (fr ? 'oui' : 'yes') : (fr ? 'non' : 'no')),
    ], ['u · v = uₓvₓ + u_yv_y + u_zv_z', 'cos θ = u·v / (‖u‖‖v‖)']);
  }),
];

String fr0(String fr, String en) => '$fr|$en';
String _lbl(String s, bool fr) => s.contains('|') ? s.split('|')[fr ? 0 : 1] : s;

/// Géométrie : outils de calcul avec étapes.
class GeometryScreen extends StatefulWidget {
  const GeometryScreen({super.key});

  @override
  State<GeometryScreen> createState() => _GeometryScreenState();
}

class _GeometryScreenState extends State<GeometryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run(); // calcul de l'exemple dès l'ouverture
    });
  }

  _Tool _tool = _tools.first;
  final Map<String, TextEditingController> _c = {};
  _Out? _out;
  String? _error;

  TextEditingController _ctrl(String k) => _c.putIfAbsent(k, () => TextEditingController(text: _tool.example[k] ?? ''));

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _select(_Tool t) {
    for (final c in _c.values) {
      c.dispose();
    }
    _c.clear();
    setState(() {
      _tool = t;
      _out = null;
      _error = null;
    });
  }

  void _run() {
    final fr = context.read<Settings>().fr;
    setState(() {
      _error = null;
      _out = null;
      final vals = <String, double?>{};
      for (final (k, _) in _tool.fields) {
        final t = _ctrl(k).text.trim();
        if (t.isEmpty) {
          vals[k] = null;
          continue;
        }
        final v = readNumber(t);
        if (v == null) {
          _error = fr ? 'Valeur invalide pour $k' : 'Invalid value for $k';
          return;
        }
        vals[k] = v;
      }
      try {
        _out = _tool.run(vals, fr);
      } on _Err catch (e) {
        _error = e.msg;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    return ModuleScaffold(
      title: fr ? 'Géométrie' : 'Geometry',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in _tools)
                ChoiceChip(
                  avatar: Icon(t.icon, size: 18),
                  label: Text(fr ? t.fr : t.en),
                  selected: t == _tool,
                  onSelected: (_) => _select(t),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SectionCard(
            title: fr ? _tool.fr : _tool.en,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FieldGrid(
                  minItemWidth: 120,
                  children: [
                    for (final (k, l) in _tool.fields)
                      NumField(key: ValueKey('${_tool.id}$k'), label: _lbl(l, fr), controller: _ctrl(k), onSubmitted: _run),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(onPressed: _run, icon: const Icon(Icons.play_arrow_rounded), label: Text(fr ? 'Calculer' : 'Compute')),
              ],
            ),
          ),
          if (_error != null) ErrorNote(_error!),
          if (_out != null)
            SectionCard(
              title: fr ? 'Résultats' : 'Results',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (l, v) in _out!.$1) ResultRow(label: l, value: v),
                  StepsView(_out!.$2),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
