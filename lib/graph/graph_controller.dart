/// État du grapheur : lignes, analyse, fenêtre, sélection, curseurs animés.
library;

import 'dart:convert';
import 'dart:math' as m;

import 'package:flutter/foundation.dart';

import '../math/ast.dart';
import '../math/evaluator.dart';
import '../math/printer.dart';
import 'graph_model.dart';
import 'poi.dart';
import 'sampler.dart';
import 'viewport.dart';

enum PiMode { auto, on, off }

/// Ligne compilée, prête à être tracée.
class CompiledPlot {
  final GraphItem item;
  F1? fx; // y = f(x)
  F1? gy; // x = g(y)
  F1? px, py; // paramétrique / polaire
  F2? h; // implicite / inégalité : gauche − droite
  String op = '=';
  bool yAbove = false; // y > f(x) ou y ≥ f(x)
  bool yIneq = false; // inégalité de la forme y ◇ f(x)
  (double, double)? point;
  CompiledPlot(this.item);
}

class GraphController extends ChangeNotifier {
  final List<GraphItem> items = [];
  GraphAnalysis analysis = GraphAnalysis({}, {}, false);
  final GraphViewport vp = GraphViewport();
  List<CompiledPlot> plots = [];
  int? selectedId;
  int version = 0;
  bool degrees = false;
  bool showGrid = true;
  bool showAxes = true;
  bool showMinorGrid = true;
  bool showLabels = true;
  PiMode piMode = PiMode.auto;
  final Set<int> playing = {};
  int _nextId = 1;
  bool viewportInitialized = false;

  /// Points épinglés (étiquettes de coordonnées).
  final List<Poi> pinned = [];

  GraphController() {
    addItem('y = x^2 - 2', notify: false);
  }

  int get nextColor {
    final used = items.map((i) => i.color).toList();
    for (final c in kCurveColors) {
      if (!used.contains(c)) return c;
    }
    return kCurveColors[items.length % kCurveColors.length];
  }

  GraphItem addItem(String text, {bool notify = true, int? color}) {
    final it = GraphItem(id: _nextId++, text: text, color: color ?? nextColor);
    items.add(it);
    reanalyze(notify: notify);
    return it;
  }

  void insertAfter(int id, String text) {
    final idx = items.indexWhere((i) => i.id == id);
    final it = GraphItem(id: _nextId++, text: text, color: nextColor);
    items.insert(idx < 0 ? items.length : idx + 1, it);
    reanalyze();
  }

  void removeItem(int id) {
    items.removeWhere((i) => i.id == id);
    playing.remove(id);
    pinned.removeWhere((p) => p.itemId == id || p.otherId == id);
    if (selectedId == id) selectedId = null;
    reanalyze();
  }

  void clearAll() {
    items.clear();
    playing.clear();
    pinned.clear();
    selectedId = null;
    addItem('', notify: false);
    reanalyze();
  }

  void setText(int id, String text) {
    final it = byId(id);
    if (it == null || it.text == text) return;
    it.text = text;
    pinned.removeWhere((p) => p.itemId == id || p.otherId == id);
    reanalyze();
  }

  void setColor(int id, int color) {
    byId(id)?.color = color;
    _bump();
  }

  void toggleVisible(int id) {
    final it = byId(id);
    if (it == null) return;
    it.visible = !it.visible;
    _bump();
  }

  void setDashed(int id, bool v) {
    byId(id)?.dashed = v;
    _bump();
  }

  void setRange(int id, double t0, double t1) {
    final it = byId(id);
    if (it == null || !(t1 > t0)) return;
    it.tMin = t0;
    it.tMax = t1;
    reanalyze();
  }

  void select(int? id) {
    if (selectedId == id) return;
    selectedId = id;
    _bump();
  }

  GraphItem? byId(int id) {
    for (final i in items) {
      if (i.id == id) return i;
    }
    return null;
  }

  /// Valeur d'un curseur : réécrit la ligne « a = valeur ».
  void setSlider(int id, double v) {
    final it = byId(id);
    if (it == null || it.slider == null || it.defName == null) return;
    final s = it.slider!;
    if (s.step > 0) v = (v / s.step).roundToDouble() * s.step;
    v = double.parse(v.toStringAsFixed(4));
    s.value = v;
    it.text = '${it.defName} = ${_num(v)}';
    reanalyze();
  }

  void setSliderBounds(int id, {double? min, double? max, double? step}) {
    final s = byId(id)?.slider;
    if (s == null) return;
    if (min != null) s.min = min;
    if (max != null) s.max = max;
    if (step != null) s.step = step;
    if (s.max <= s.min) s.max = s.min + 1;
    _bump();
  }

  void togglePlay(int id) {
    if (!playing.remove(id)) playing.add(id);
    _bump();
  }

  final Map<int, int> _dir = {};

  /// Avance les curseurs animés de [dt] secondes (aller-retour, ~4 s).
  void tick(double dt) {
    if (playing.isEmpty) return;
    for (final id in playing.toList()) {
      final it = byId(id);
      final s = it?.slider;
      if (s == null) {
        playing.remove(id);
        continue;
      }
      final dir = _dir[id] ?? 1;
      var v = s.value + dir * (s.max - s.min) * dt / 4;
      if (v >= s.max) {
        v = s.max;
        _dir[id] = -1;
      } else if (v <= s.min) {
        v = s.min;
        _dir[id] = 1;
      }
      s.value = v;
      it!.text = '${it.defName} = ${_num(v)}';
    }
    reanalyze();
  }

  static String _num(double v) {
    var s = v.toStringAsFixed(v.abs() >= 100 ? 1 : (v.abs() >= 10 ? 2 : 3));
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '');
      if (s.endsWith('.')) s = s.substring(0, s.length - 1);
    }
    if (s == '-0') s = '0';
    return s;
  }

  /// Crée les curseurs manquants (a, b…) d'une ligne.
  void addSlidersFor(int id) {
    final it = byId(id);
    if (it == null) return;
    final idx = items.indexOf(it);
    var k = 0;
    for (final name in it.missing.toList()..sort()) {
      final s = GraphItem(id: _nextId++, text: '$name = 1', color: nextColor);
      items.insert(idx + 1 + k++, s);
    }
    reanalyze();
  }

  void setDegrees(bool v) {
    if (degrees == v) return;
    degrees = v;
    reanalyze();
  }

  void setOption({bool? grid, bool? axes, bool? minor, bool? labels, PiMode? pi}) {
    if (grid != null) showGrid = grid;
    if (axes != null) showAxes = axes;
    if (minor != null) showMinorGrid = minor;
    if (labels != null) showLabels = labels;
    if (pi != null) piMode = pi;
    _bump();
  }

  void _bump() {
    version++;
    notifyListeners();
  }

  void viewportChanged() {
    version++;
    notifyListeners();
  }

  void reanalyze({bool notify = true}) {
    analysis = analyzeAll(items, degrees: degrees);
    plots = [for (final it in items) if (it.isPlottable) ?_compile(it)];
    version++;
    if (notify) notifyListeners();
  }

  /// Graduations en π : automatique si une fonction trigonométrique est tracée.
  bool get usePi {
    if (piMode != PiMode.auto) return piMode == PiMode.on;
    if (degrees) return false;
    const trig = {'sin', 'cos', 'tan', 'sec', 'csc', 'cot'};
    for (final p in plots) {
      final it = p.item;
      if (it.kind != PlotKind.functionX && it.kind != PlotKind.definition) continue;
      final b = it.body;
      if (b != null && b.calls.any(trig.contains)) return true;
    }
    return false;
  }

  CompiledPlot? _compile(GraphItem it) {
    final a = analysis;
    final cp = CompiledPlot(it);
    try {
      final restr = it.restrictions;
      bool inRange(Env env) {
        for (final (v, lo, hi) in restr) {
          final val = switch (v) {
            'x' => env.x,
            'y' => env.y,
            't' => env.t,
            'θ' => env.theta,
            _ => double.nan,
          };
          if (lo != null && !(val >= lo)) return false;
          if (hi != null && !(val <= hi)) return false;
        }
        return true;
      }

      switch (it.kind) {
        case PlotKind.functionX || PlotKind.definition:
          cp.fx = compileXFunction(it, a);
          if (cp.fx == null) return null;
        case PlotKind.functionY:
          final g = compile(it.body!, a.ctx({'y'}));
          final env = Env();
          cp.gy = (y) {
            env.y = y;
            if (!inRange(env)) return double.nan;
            return g(env);
          };
        case PlotKind.polar:
          final r = compile(it.body!, a.ctx({'θ'}));
          final env = Env();
          final k = degrees ? 180 / m.pi : 1.0;
          double rr(double t) {
            env.theta = t * k; // θ saisi en degrés si le mode degrés est actif
            if (!inRange(env)) return double.nan;
            return r(env);
          }

          cp.px = (t) => rr(t) * m.cos(t);
          cp.py = (t) => rr(t) * m.sin(t);
        case PlotKind.parametric:
          final tup = it.lhs as Tuple;
          final fx = compile(tup.items[0], a.ctx({'t'}));
          final fy = compile(tup.items[1], a.ctx({'t'}));
          final env = Env();
          cp.px = (t) {
            env.t = t;
            if (!inRange(env)) return double.nan;
            return fx(env);
          };
          cp.py = (t) {
            env.t = t;
            if (!inRange(env)) return double.nan;
            return fy(env);
          };
        case PlotKind.point:
          final tup = it.lhs as Tuple;
          final x = evaluate(tup.items[0], a.ctx({}));
          final y = evaluate(tup.items[1], a.ctx({}));
          if (!x.isFinite || !y.isFinite) return null;
          cp.point = (x, y);
        case PlotKind.implicit || PlotKind.inequality:
          cp.op = it.relation;
          final l = it.lhs, r = it.rhs;
          if (it.kind == PlotKind.inequality && l is Sym && l.name == 'y' && !r!.dependsOn('y')) {
            cp.yIneq = true;
            cp.yAbove = it.relation.startsWith('>');
            cp.fx = compileXFunction(it, a);
          }
          if (l == null || r == null) return null;
          final vars = {'x', 'y', 'θ', 'r'};
          final fl = compile(l, a.ctx(vars)), fr = compile(r, a.ctx(vars));
          final usesPolar = l.dependsOn('r') || r.dependsOn('r') || l.dependsOn('θ') || r.dependsOn('θ');
          final env = Env();
          cp.h = (x, y) {
            env.x = x;
            env.y = y;
            if (usesPolar) {
              env.v['r'] = m.sqrt(x * x + y * y);
              env.theta = m.atan2(y, x);
              if (degrees) env.theta *= 180 / m.pi;
            }
            if (!inRange(env)) return double.nan;
            return fl(env) - fr(env);
          };
        default:
          return null;
      }
    } on MathError catch (e) {
      it.kind = PlotKind.error;
      it.errorFr = e.fr;
      it.errorEn = e.en;
      return null;
    } catch (_) {
      return null;
    }
    return cp;
  }

  // ---------- points remarquables ----------
  List<Poi> _poiCache = const [];
  String _poiKey = '';

  /// Points remarquables de la courbe sélectionnée (et intersections).
  List<Poi> visiblePois() {
    final sel = selectedId;
    if (sel == null) return const [];
    final cp = plots.where((p) => p.item.id == sel && p.fx != null && !p.yIneq).firstOrNull;
    if (cp == null) return const [];
    final key = '$version|$sel|${vp.xMin.toStringAsPrecision(6)}|${vp.xMax.toStringAsPrecision(6)}';
    if (key == _poiKey) return _poiCache;
    final a = vp.xMin, b = vp.xMax;
    final out = functionPois(cp.fx!, sel, a, b);
    for (final o in plots) {
      if (o.item.id == sel || o.fx == null || o.yIneq) continue;
      out.addAll(intersections(cp.fx!, o.fx!, sel, o.item.id, a, b));
    }
    // ne garder que les points visibles verticalement
    final ys0 = vp.yMin - (vp.yMax - vp.yMin) * 0.05, ys1 = vp.yMax + (vp.yMax - vp.yMin) * 0.05;
    _poiCache = out.where((p) => p.y >= ys0 && p.y <= ys1).take(80).toList();
    _poiKey = key;
    return _poiCache;
  }

  void togglePin(Poi p) {
    final idx = pinned.indexWhere((q) => (q.x - p.x).abs() < 1e-9 && (q.y - p.y).abs() < 1e-9);
    if (idx >= 0) {
      pinned.removeAt(idx);
    } else {
      pinned.add(p);
    }
    _bump();
  }

  /// Ajuste la fenêtre pour contenir les courbes (zoom auto).
  void zoomFit() {
    final xs = <double>[], ys = <double>[];
    for (final p in plots) {
      if (p.point != null) {
        xs.add(p.point!.$1);
        ys.add(p.point!.$2);
      } else if (p.fx != null) {
        final pois = functionPois(p.fx!, p.item.id, -10, 10);
        for (final q in pois) {
          xs.add(q.x);
          ys.add(q.y);
        }
        for (var x = -10.0; x <= 10; x += 0.5) {
          final y = p.fx!(x);
          if (y.isFinite && y.abs() < 1e6) {
            xs.add(x);
            ys.add(y);
          }
        }
      } else if (p.px != null) {
        for (var i = 0; i <= 200; i++) {
          final t = p.item.tMin + (p.item.tMax - p.item.tMin) * i / 200;
          final x = p.px!(t), y = p.py!(t);
          if (x.isFinite && y.isFinite) {
            xs.add(x);
            ys.add(y);
          }
        }
      }
    }
    if (xs.isEmpty) {
      vp.reset();
    } else {
      ys.sort();
      // ignorer les valeurs extrêmes (asymptotes)
      final lo = ys[(ys.length * 0.05).floor()], hi = ys[((ys.length - 1) * 0.95).ceil()];
      var x0 = xs.reduce(m.min), x1 = xs.reduce(m.max);
      var y0 = lo, y1 = hi;
      final dx = m.max(x1 - x0, 2.0), dy = m.max(y1 - y0, 2.0);
      x0 -= dx * 0.15;
      x1 += dx * 0.15;
      y0 -= dy * 0.15;
      y1 += dy * 0.15;
      vp.fit(x0, x1, y0, y1);
      // garder un repère orthonormé si les proportions s'y prêtent
      final ratio = vp.sx / vp.sy;
      if (ratio > 0.25 && ratio < 4) {
        final s = m.min(vp.sx, vp.sy);
        vp.sx = s;
        vp.sy = s;
      }
    }
    viewportChanged();
  }

  // ---------- persistance ----------
  String toJsonString() => jsonEncode({
        'items': [for (final i in items) i.toJson()],
        'viewport': vp.toJson(),
        'grid': showGrid,
        'axes': showAxes,
        'minor': showMinorGrid,
        'pi': piMode.name,
      });

  void loadJson(String? s) {
    if (s == null || s.isEmpty) return;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      final list = (j['items'] as List).cast<Map<String, dynamic>>();
      items
        ..clear()
        ..addAll(list.map(GraphItem.fromJson));
      _nextId = items.fold(0, (p, i) => m.max(p, i.id)) + 1;
      if (j['viewport'] is Map) {
        vp.load(j['viewport'] as Map<String, dynamic>);
        viewportInitialized = true;
      }
      showGrid = j['grid'] as bool? ?? true;
      showAxes = j['axes'] as bool? ?? true;
      showMinorGrid = j['minor'] as bool? ?? true;
      piMode = PiMode.values.firstWhere((p) => p.name == j['pi'], orElse: () => PiMode.auto);
      if (items.isEmpty) addItem('', notify: false);
      reanalyze();
    } catch (_) {
      // état corrompu : on garde l'état par défaut
    }
  }

  /// Formatage d'une coordonnée (forme exacte si elle est simple).
  static String coord(double v) {
    final ex = exactForm(v);
    final dec = formatNumber(v, digits: 6);
    return ex.length <= 8 ? ex : dec;
  }
}
