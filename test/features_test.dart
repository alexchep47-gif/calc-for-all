import 'dart:math' as m;

import 'package:calc_for_all/features/calculator/calc_engine.dart';
import 'package:calc_for_all/features/exercises/exercises_screen.dart';
import 'package:calc_for_all/features/finance/finance_screen.dart';
import 'package:calc_for_all/features/ocr/ocr_text.dart';
import 'package:calc_for_all/features/trigonometry/unit_circle_screen.dart';
import 'package:calc_for_all/math/units.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Calculatrice', () {
    test('fractions exactes et décimal', () {
      final e = CalcEngine();
      final r = e.run('1/3 + 1/4');
      expect(r.exact, '7/12');
      expect(r.value, closeTo(7 / 12, 1e-15));
    });
    test('variables et ans', () {
      final e = CalcEngine();
      e.run('a = 3');
      final r = e.run('2a + 1');
      expect(r.value, 7);
      e.ans = r.value; // l'écran valide le résultat avec Entrée
      expect(e.run('ans * 2').value, 14);
    });
    test('racines exactes', () {
      expect(CalcEngine().run('sqrt(8)').exact, '2√2');
    });
    test('complexes', () {
      final r = CalcEngine().run('(1 + i)^2');
      expect(r.complex, isNotNull);
      expect(r.complex!.re, closeTo(0, 1e-12));
      expect(r.complex!.im, closeTo(2, 1e-12));
    });
    test('calcul littéral', () {
      expect(CalcEngine().run('(x + 1)^2').symbolic, isNotNull);
    });
    test('erreur lisible', () {
      final r = CalcEngine().run('2 * (3 +');
      expect(r.ok, isFalse);
      expect(r.error, isNotNull);
    });
  });

  group('Cercle trigonométrique', () {
    test('valeurs exactes', () {
      expect(exactTrig(30), ('1/2', '√3/2', '√3/3'));
      expect(exactTrig(150)!.$2, '−√3/2');
      expect(exactTrig(225), ('−√2/2', '−√2/2', '1'));
      expect(exactTrig(90)!.$3, '∄');
      expect(exactTrig(195)!.$1, '−(√6 − √2)/4');
      expect(exactTrig(10), isNull);
    });
    test('cohérence numérique sur tous les multiples de 15°', () {
      double val(String s) {
        final t = s.replaceAll('−', '-').replaceAll('√', 'sqrt');
        // évaluation minimale via le moteur
        return _ev(t);
      }

      for (var d = 0; d < 360; d += 15) {
        final (s, c, t) = exactTrig(d)!;
        final a = d * m.pi / 180;
        expect(val(s), closeTo(m.sin(a), 1e-12), reason: 'sin $d');
        expect(val(c), closeTo(m.cos(a), 1e-12), reason: 'cos $d');
        if (t != '∄') expect(val(t), closeTo(m.tan(a), 1e-9), reason: 'tan $d');
      }
    });
  });

  group('Finance', () {
    test('mensualité', () {
      expect(loanPayment(10000, 6, 12), closeTo(860.6643, 1e-3));
      expect(loanPayment(1200, 0, 12), 100);
    });
    test('valeur acquise', () {
      expect(futureValue(1000, 5, 10, 1, 0), closeTo(1628.894627, 1e-5));
    });
    test('TRI', () {
      expect(irr([-100, 110])!, closeTo(0.1, 1e-10));
    });
    test('format monétaire', () {
      expect(money(1234567.891), '1\u202F234\u202F567,89');
    });
  });

  group('Conversion', () {
    test('unités', () {
      final len = unitCategories.firstWhere((c) => c.id == 'length');
      final km = len.units.firstWhere((u) => u.id == 'km');
      final mi = len.units.firstWhere((u) => u.id == 'mi');
      expect(convert(1, mi, km), closeTo(1.609344, 1e-9));
    });
    test('bases', () {
      expect(convertBase('ff', 16, 2), '11111111');
      expect(() => convertBase('2', 2, 10), throwsFormatException);
    });
  });

  group('OCR', () {
    test('normalisation', () {
      expect(normalizeOcrText('x² − 5x + 6 = 0'), 'x^2 - 5x + 6 = 0');
      expect(normalizeOcrText('3,5 × 2'), '3.5 * 2');
      expect(normalizeOcrText('sinx + c0s(x)'), 'sin(x) + cos(x)');
      expect(normalizeOcrText('1O5 ÷ 7.'), '105 / 7');
    });
  });

  group('Exercices', () {
    test('la correction attendue est toujours acceptée', () {
      for (final level in [1, 2, 3]) {
        for (final k in ExKind.values) {
          for (var seed = 0; seed < 25; seed++) {
            final ex = ExerciseGenerator(level, m.Random(seed * 31 + level)).make(k);
            final answer = switch (k) {
              ExKind.derivative => ex.solution.replaceFirst("f'(x) = ", ''),
              ExKind.system => ex.solution.replaceAll(RegExp('[xy] = '), ''),
              ExKind.linear => ex.solution.replaceFirst('x = ', ''),
              _ => ex.solution,
            };
            expect(ex.check(answer.replaceAll('−', '-')), isTrue, reason: '$k niveau $level : « $answer » pour ${ex.tex}');
          }
        }
      }
    });
    test('une mauvaise réponse est refusée', () {
      final ex = ExerciseGenerator(1, m.Random(1)).make(ExKind.gcd);
      expect(ex.check('${int.parse(ex.solution) + 1}'), isFalse);
      expect(ex.check('abc'), isFalse);
    });
  });
}

double _ev(String s) => CalcEngine().run(s).value!;
