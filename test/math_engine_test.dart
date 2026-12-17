import 'dart:math' as m;

import 'package:calc_for_all/math/arith.dart';
import 'package:calc_for_all/math/ast.dart';
import 'package:calc_for_all/math/derivative.dart';
import 'package:calc_for_all/math/distributions.dart';
import 'package:calc_for_all/math/evaluator.dart';
import 'package:calc_for_all/math/exact.dart';
import 'package:calc_for_all/math/integrate.dart';
import 'package:calc_for_all/math/linalg.dart';
import 'package:calc_for_all/math/numeric.dart' as num_;
import 'package:calc_for_all/math/parser.dart';
import 'package:calc_for_all/math/printer.dart';
import 'package:calc_for_all/math/simplify.dart';
import 'package:calc_for_all/math/solver.dart';
import 'package:calc_for_all/math/stats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:math_expressions/math_expressions.dart' as me;

double ev(String s, [double x = 0]) => evaluate(parse(s), const MathContext(), x);

void expectClose(double a, double b, [double tol = 1e-9]) {
  expect((a - b).abs() <= tol * m.max(1, b.abs()), isTrue, reason: '$a ≠ $b');
}

/// Générateur d'expressions entièrement parenthésées (syntaxe commune aux deux moteurs).
String randomExpr(m.Random r, int depth) {
  if (depth == 0 || r.nextDouble() < 0.25) {
    return switch (r.nextInt(3)) {
      0 => 'x',
      1 => '${r.nextInt(9) + 1}',
      _ => '${r.nextInt(9) + 1}.${r.nextInt(10)}',
    };
  }
  switch (r.nextInt(9)) {
    case 0:
      return '(${randomExpr(r, depth - 1)} + ${randomExpr(r, depth - 1)})';
    case 1:
      return '(${randomExpr(r, depth - 1)} - ${randomExpr(r, depth - 1)})';
    case 2:
      return '(${randomExpr(r, depth - 1)} * ${randomExpr(r, depth - 1)})';
    case 3:
      return '(${randomExpr(r, depth - 1)} / ${randomExpr(r, depth - 1)})';
    case 4:
      return '(${randomExpr(r, depth - 1)}^${r.nextInt(3) + 1})';
    case 5:
      return 'sin(${randomExpr(r, depth - 1)})';
    case 6:
      return 'cos(${randomExpr(r, depth - 1)})';
    case 7:
      return 'sqrt(${randomExpr(r, depth - 1)}^2)';
    default:
      return 'ln((${randomExpr(r, depth - 1)})^2 + 1)';
  }
}

void main() {
  group('Parseur et évaluation', () {
    test('priorités usuelles', () {
      expect(ev('2+3*4'), 14);
      expect(ev('2^3^2'), 512); // associativité à droite
      expect(ev('-2^2'), -4); // le moins unaire est moins prioritaire que ^
      expect(ev('(-2)^2'), 4);
      expect(ev('10/2/5'), 1);
      expect(ev('2(3+4)'), 14); // multiplication implicite
      expect(ev('3x', 2), 6);
      expect(ev('2πx', 1), closeTo(2 * m.pi, 1e-12));
      expect(ev('5!'), 120);
      expect(ev('sqrt(16) + |−3|'), 7);
      expect(ev('ln(e)'), closeTo(1, 1e-15));
      expect(ev('log(1000)'), closeTo(3, 1e-12));
      expect(ev('2,5 + 1'), 3.5); // virgule décimale française
      expect(ev('max(2,5)'), 5);
      expect(ev('x¹²', 2), 4096); // exposants Unicode groupés
      expect(ev('eˣ⁺¹', 0), closeTo(m.e, 1e-15));
      expect(ev('x⁻¹', 4), 0.25);
      expect(ev('e^(x/10) - 2 - x', 1.38074884911864), closeTo(-2.232687329577697, 1e-12)); // virgule séparatrice dans un appel
    });

    test('erreurs claires', () {
      expect(() => parse('2+'), throwsA(isA<MathError>()));
      expect(() => parse('sin('), throwsA(isA<MathError>()));
      expect(() => compile(parse('foo(2)')), throwsA(isA<MathError>()));
      expect(tryParse('(()'), isNull);
    });

    test('accord avec math_expressions sur 400 expressions aléatoires', () {
      final r = m.Random(2024);
      final oracle = me.GrammarParser();
      var compared = 0;
      for (var k = 0; k < 400; k++) {
        final s = randomExpr(r, 4);
        final x = r.nextDouble() * 4 - 2;
        final ours = ev(s, x);
        final cm = me.ContextModel()..bindVariableName('x', me.Number(x));
        final theirs = me.RealEvaluator(cm).evaluate(oracle.parse(s)).toDouble();
        if (!ours.isFinite || !theirs.isFinite) continue;
        compared++;
        expect((ours - theirs).abs() <= 1e-9 * m.max(1, theirs.abs()), isTrue, reason: '$s @ x=$x : $ours vs $theirs');
      }
      expect(compared, greaterThan(300));
    });

    test('degrés', () {
      expect(evaluate(parse('sin(30)'), const MathContext(degrees: true)), closeTo(0.5, 1e-15));
      expect(evaluate(parse('cos(90)'), const MathContext(degrees: true)), 0);
    });
  });

  group('Calcul exact', () {
    test('fractions', () {
      expect(formatRational(evaluateExact(parse('1/3 + 1/4'))!), '7/12');
      expect(formatRational(evaluateExact(parse('(2/3)^2'))!), '4/9');
      expect(evaluateExact(parse('sqrt(2)')), isNull);
    });
    test('formes exactes', () {
      expect(exactForm(m.sqrt(2) / 2), contains('√2'));
      expect(exactForm(m.pi / 3), 'π/3');
      expect(exactForm(0.75), '3/4');
    });
  });

  group('Dérivation symbolique', () {
    const cases = ['x^3 - 2x', 'sin(x)*exp(x)', 'ln(x^2+1)', 'sqrt(x)/x', 'atan(2x)', 'x^x', 'cos(x)^2', 'tan(x)'];
    for (final c in cases) {
      test('d/dx $c', () {
        final d = simplify(differentiate(parse(c)));
        final f = compile(parse(c)), fd = compile(d);
        for (final x in [0.3, 0.7, 1.1, 1.4]) {
          final numeric = num_.derivative((t) => f(Env(t)), x);
          expectClose(fd(Env(x)), numeric, 1e-6);
        }
      });
    }
  });

  group('Intégration', () {
    const cases = ['x^2', '1/x', 'x*exp(x)', 'sin(x)^2', 'x*ln(x)', '1/(1+x^2)', 'cos(3x)', '2x/(x^2+1)'];
    for (final c in cases) {
      test('∫ $c', () {
        final res = integrateSymbolic(parse(c));
        expect(res.primitive, isNotNull, reason: 'pas de primitive pour $c');
        final big = compile(res.primitive!);
        final f = compile(parse(c));
        const a = 0.5, b = 2.0;
        final exact = big(Env(b)) - big(Env(a));
        final numeric = num_.integrate((t) => f(Env(t)), a, b).value;
        expectClose(exact, numeric, 1e-8);
      });
    }
    test('Gauss-Kronrod : intégrale de Gauss', () {
      final r = num_.integrate((x) => m.exp(-x * x), double.negativeInfinity, double.infinity);
      expectClose(r.value, m.sqrt(m.pi), 1e-8);
    });
  });

  group('Équations', () {
    test('second degré', () {
      final s = solveEquation('x^2 - 5x + 6 = 0');
      expect(s.roots..sort(), [2, 3]);
    });
    test('racines complexes', () {
      final p = solvePolynomial([1, 0, 1]); // 1 + x²
      expect(p.realRoots, isEmpty);
      expect(p.roots.length, 2);
    });
    test('degré 4 avec racines rationnelles', () {
      // (2x − 1)(x + 3)(x² − 2)
      final s = solveEquation('(2x-1)(x+3)(x^2-2) = 0');
      final r = [...s.roots]..sort();
      expect(r.length, 4);
      expectClose(r[0], -3);
      expectClose(r[1], -m.sqrt(2));
      expectClose(r[2], 0.5);
      expectClose(r[3], m.sqrt(2));
    });
    test('équation transcendante', () {
      final s = solveEquation('exp(x) = 3');
      expect(s.roots.length, 1);
      expectClose(s.roots.first, m.log(3), 1e-9);
    });
    test('inéquation x² ≤ 4', () {
      final f = compile(parse('x^2 - 4'));
      final iv = solveInequality((x) => f(Env(x)), '<=');
      expect(iv.length, 1);
      expectClose(iv.first.a, -2);
      expectClose(iv.first.b, 2);
      expect(iv.first.closedA && iv.first.closedB, isTrue);
    });
  });

  group('Algèbre linéaire exacte', () {
    RMatrix mat(List<List<int>> v) =>
        RMatrix([for (final r in v) [for (final x in r) Rational(BigInt.from(x))]]);
    test('déterminant et inverse', () {
      final a = mat([
        [2, 1, 1],
        [1, 3, 2],
        [1, 0, 0],
      ]);
      expect(a.determinant, Rational(BigInt.from(-1)));
      final inv = a.inverse!;
      final id = a * inv;
      for (var i = 0; i < 3; i++) {
        for (var j = 0; j < 3; j++) {
          expect(id.a[i][j], Rational(BigInt.from(i == j ? 1 : 0)));
        }
      }
    });
    test('système linéaire unique', () {
      final a = mat([
        [1, 1],
        [1, -1],
      ]);
      final res = solveLinear(a, [Rational(BigInt.from(5)), Rational(BigInt.from(1))], ['x', 'y']);
      expect(res.solution, [Rational(BigInt.from(3)), Rational(BigInt.from(2))]);
    });
    test('valeurs propres', () {
      final a = mat([
        [2, 0],
        [0, 3],
      ]);
      final cp = a.characteristicPolynomial;
      final roots = solvePolynomial(cp.reversed.map((r) => r.toDouble()).toList()).realRoots.map((r) => r.value.re).toList()..sort();
      expect(roots, [2, 3]);
    });
  });

  group('Statistiques et probabilités', () {
    test('descriptives', () {
      final d = describe([2, 4, 4, 4, 5, 5, 7, 9]);
      expect(d.mean, 5);
      expect(d.sd, 2);
      expect(d.median, 4.5);
    });
    test('régression linéaire parfaite', () {
      final r = regress([1, 2, 3, 4], [3, 5, 7, 9], RegressionKind.linear)!;
      expectClose(r.predict(10), 21);
      expectClose(r.r2, 1);
    });
    test('loi normale', () {
      final n = NormalDist(0, 1);
      expectClose(n.cdf(1.96), 0.9750021048517795, 1e-9);
      expectClose(n.inv(0.975), 1.959963984540054, 1e-8);
    });
    test('loi binomiale', () {
      final b = BinomialDist(10, 0.5);
      expectClose(b.pdf(5), 252 / 1024, 1e-12);
      expectClose(b.cdf(10), 1, 1e-12);
    });
    test('Student et khi-deux', () {
      expectClose(StudentDist(10).inv(0.975), 2.228138851986274, 1e-7);
      expectClose(ChiSquaredDist(3).cdf(7.814727903251178), 0.95, 1e-8);
    });
  });

  group('Arithmétique', () {
    test('factorisation', () {
      expect(formatFactorization(factorize(BigInt.from(360))), contains('2³'));
      expect(isProbablePrime(BigInt.from(1000000007)), isTrue);
      expect(isProbablePrime(BigInt.from(1000000008)), isFalse);
    });
    test('Bézout', () {
      final (g, u, v) = bezout(BigInt.from(240), BigInt.from(46));
      expect(g, BigInt.two);
      expect(BigInt.from(240) * u + BigInt.from(46) * v, g);
    });
  });

  test('symboles d\'une expression', () {
    expect(parse('a*x + b').symbols, containsAll(['a', 'x', 'b']));
    expect(toTex(parse('x^2/3')), contains('frac'));
  });
}
