import 'dart:math' as m;
import 'dart:ui';

import 'package:calc_for_all/graph/graph_controller.dart';
import 'package:calc_for_all/graph/graph_model.dart';
import 'package:calc_for_all/graph/poi.dart';
import 'package:calc_for_all/graph/sampler.dart';
import 'package:calc_for_all/graph/viewport.dart';
import 'package:flutter_test/flutter_test.dart';

GraphViewport vp() => GraphViewport(size: const Size(800, 600));

void main() {
  group('Repère', () {
    test('aller-retour écran ↔ monde', () {
      final v = vp()..cx = 1.5..cy = -2;
      final p = v.toScreen(3, 4);
      final w = v.toWorld(p);
      expect(w.dx, closeTo(3, 1e-12));
      expect(w.dy, closeTo(4, 1e-12));
    });
    test('zoom autour d\'un point fixe', () {
      final v = vp();
      const focal = Offset(600, 200);
      final before = v.toWorld(focal);
      v.zoomAt(focal, 2);
      final after = v.toWorld(focal);
      expect(after.dx, closeTo(before.dx, 1e-9));
      expect(after.dy, closeTo(before.dy, 1e-9));
    });
    test('pas de graduation « ronds »', () {
      for (final ppu in [3.0, 17.0, 50.0, 400.0, 9000.0]) {
        final (step, _) = niceStep(ppu);
        final mant = step / m.pow(10, (m.log(step) / m.ln10).floor());
        expect([1, 2, 5].any((k) => (mant - k).abs() < 1e-9), isTrue, reason: 'step=$step');
        expect(step * ppu, greaterThan(40)); // espacement lisible
      }
    });
  });

  group('Échantillonnage', () {
    test('1/x : la courbe est coupée à l\'asymptote', () {
      final lines = sampleFunction((x) => 1 / x, vp());
      expect(lines.length, greaterThanOrEqualTo(2));
      for (final l in lines) {
        for (var i = 1; i < l.length; i++) {
          // aucun segment ne traverse l'asymptote verticale x = 0 (pixel 400)
          expect((l[i - 1].dx - 400).sign * (l[i].dx - 400).sign >= 0, isTrue);
        }
      }
    });
    test('sqrt(x) : l\'origine du domaine est atteinte', () {
      final lines = sampleFunction(m.sqrt, vp());
      expect(lines, isNotEmpty);
      final v = vp();
      final xs = lines.expand((l) => l).map((p) => v.toWx(p.dx));
      expect(xs.reduce(m.min), closeTo(0, 0.02));
    });
    test('sin(1/x) ne plante pas et reste borné', () {
      final lines = sampleFunction((x) => m.sin(1 / x), vp());
      expect(lines.expand((l) => l).every((p) => p.dy.isFinite), isTrue);
    });
    test('cercle implicite par marching squares', () {
      final v = vp();
      final segs = marchingSquares((x, y) => x * x + y * y - 9, v);
      expect(segs.length, greaterThan(40));
      for (final p in segs) {
        final w = v.toWorld(p);
        expect(m.sqrt(w.dx * w.dx + w.dy * w.dy), closeTo(3, 0.15));
      }
    });
    test('paramétrique', () {
      final lines = sampleParametric(m.cos, m.sin, 0, 2 * m.pi, vp());
      expect(lines.expand((l) => l).length, greaterThan(50));
    });
  });

  group('Points remarquables', () {
    test('racines, extremum et ordonnée à l\'origine de x² − 2', () {
      final pois = functionPois((x) => x * x - 2, 1, -5, 5);
      final roots = pois.where((p) => p.kind == PoiKind.root).map((p) => p.x).toList()..sort();
      expect(roots.length, 2);
      expect(roots[0], closeTo(-m.sqrt(2), 1e-9));
      expect(roots[1], closeTo(m.sqrt(2), 1e-9));
      final mins = pois.where((p) => p.kind == PoiKind.min).toList();
      expect(mins.single.x, closeTo(0, 1e-6));
      expect(mins.single.y, closeTo(-2, 1e-9));
      expect(pois.any((p) => p.kind == PoiKind.yIntercept && (p.y + 2).abs() < 1e-12), isTrue);
    });
    test('intersections', () {
      final pts = intersections((x) => x * x, (x) => x + 2, 1, 2, -5, 5);
      final xs = pts.map((p) => p.x).toList()..sort();
      expect(xs.length, 2);
      expect(xs[0], closeTo(-1, 1e-9));
      expect(xs[1], closeTo(2, 1e-9));
    });
  });

  group('Contrôleur', () {
    test('types de tracés reconnus', () {
      final c = GraphController()..clearAll();
      final cases = {
        'y = sin(x)': PlotKind.functionX,
        'x = y^2': PlotKind.functionY,
        'x^2 + y^2 = 4': PlotKind.implicit,
        'y > x^2': PlotKind.inequality,
        '(1, 2)': PlotKind.point,
        'r = 1 + cos(θ)': PlotKind.polar,
        '(cos(t), sin(t))': PlotKind.parametric,
      };
      for (final e in cases.entries) {
        c.clearAll();
        c.setText(c.items.first.id, e.key);
        expect(c.items.first.kind, e.value, reason: e.key);
        expect(c.items.first.errorFr, isNull, reason: e.key);
      }
    });
    test('curseur : paramètre libre puis animation', () {
      final c = GraphController()..clearAll();
      c.setText(c.items.first.id, 'y = a x^2');
      expect(c.items.first.missing, contains('a'));
      c.addSlidersFor(c.items.first.id);
      final slider = c.items.firstWhere((i) => i.kind == PlotKind.slider);
      c.setSlider(slider.id, 3);
      expect(c.plots.firstWhere((p) => p.fx != null).fx!(2), closeTo(12, 1e-12));
      c.togglePlay(slider.id);
      c.tick(0.5);
      expect(c.plots.firstWhere((p) => p.fx != null).fx!(2), isNot(closeTo(12, 1e-12)));
    });
    test('fonction utilisateur réutilisée', () {
      final c = GraphController()..clearAll();
      c.setText(c.items.first.id, 'f(x) = x^2 + 1');
      c.addItem('y = f(x - 1)');
      final p = c.plots.firstWhere((p) => p.item.text.startsWith('y'));
      expect(p.fx!(3), 5);
    });
    test('erreur explicite', () {
      final c = GraphController()..clearAll();
      c.setText(c.items.first.id, 'y = sin(');
      expect(c.items.first.errorFr, isNotNull);
    });
    test('sauvegarde JSON aller-retour', () {
      final c = GraphController();
      c.addItem('y = cos(x)');
      final s = c.toJsonString();
      final d = GraphController()..loadJson(s);
      expect(d.items.map((e) => e.text).toList(), c.items.map((e) => e.text).toList());
    });
  });
}
