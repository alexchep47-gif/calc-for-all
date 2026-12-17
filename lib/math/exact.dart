/// Arithmétique exacte en fractions (package `rational`, BigInt) :
/// 0,1 + 0,2 = 3/10 exactement, 1/3 + 1/6 = 1/2.
library;

import 'package:rational/rational.dart';

import 'ast.dart';

export 'package:rational/rational.dart' show Rational;

final _ten = BigInt.from(10);

/// Conversion d'un décimal (tel qu'écrit) en fraction exacte.
Rational? rationalFromDouble(double v) {
  if (!v.isFinite) return null;
  if (v == v.roundToDouble() && v.abs() < 1e18) {
    return Rational(BigInt.from(v));
  }
  final s = v.toString();
  return Rational.tryParse(s);
}

/// Évalue exactement si l'expression n'utilise que + − × ÷, puissances
/// entières et quelques fonctions entières ; sinon null.
Rational? evaluateExact(Expr e, [Map<String, Rational> vars = const {}]) {
  try {
    return _ev(e, vars);
  } catch (_) {
    return null;
  }
}

Rational? _ev(Expr e, Map<String, Rational> vars) {
  switch (e) {
    case Num(:final value):
      return rationalFromDouble(value);
    case Sym(:final name):
      return vars[name];
    case Neg(:final e):
      final v = _ev(e, vars);
      return v == null ? null : -v;
    case Bin(:final op, :final a, :final b):
      final x = _ev(a, vars);
      if (x == null) return null;
      final y = _ev(b, vars);
      if (y == null) return null;
      switch (op) {
        case Op.add:
          return x + y;
        case Op.sub:
          return x - y;
        case Op.mul:
          return x * y;
        case Op.div:
          if (y == Rational.zero) return null;
          return x / y;
        case Op.pow:
          if (!y.isInteger) return null;
          final n = y.numerator;
          if (n.abs() > BigInt.from(4096)) return null;
          if (x == Rational.zero && n.isNegative) return null;
          // éviter les nombres gigantesques
          if (x.numerator.bitLength * n.abs().toInt() > 20000) return null;
          return x.pow(n.toInt());
      }
    case Call(:final name, :final args):
      if (args.length == 1) {
        final x = _ev(args[0], vars);
        if (x == null) return null;
        switch (name) {
          case 'abs':
            return x.abs();
          case 'floor':
            return Rational(x.floor());
          case 'ceil':
            return Rational(x.ceil());
          case 'trunc':
            return Rational(x.truncate());
          case 'fact':
            if (!x.isInteger || x.numerator.isNegative || x.numerator > BigInt.from(500)) {
              return null;
            }
            var r = BigInt.one;
            for (var i = BigInt.two; i <= x.numerator; i += BigInt.one) {
              r *= i;
            }
            return Rational(r);
          case 'sqrt':
            // racine exacte de carrés parfaits
            final n = _isqrt(x.numerator), d = _isqrt(x.denominator);
            if (n != null && d != null) return Rational(n, d);
            return null;
        }
        return null;
      }
      if (args.length == 2) {
        final x = _ev(args[0], vars), y = _ev(args[1], vars);
        if (x == null || y == null) return null;
        switch (name) {
          case 'nCr':
          case 'nPr':
            if (!x.isInteger || !y.isInteger) return null;
            final n = x.numerator, k = y.numerator;
            if (k.isNegative || k > n || n > BigInt.from(2000)) return Rational.zero;
            var r = BigInt.one;
            final kk = name == 'nCr' && k * BigInt.two > n ? n - k : k;
            for (var i = BigInt.zero; i < kk; i += BigInt.one) {
              r *= n - i;
            }
            if (name == 'nCr') {
              var f = BigInt.one;
              for (var i = BigInt.two; i <= kk; i += BigInt.one) {
                f *= i;
              }
              r = r ~/ f;
            }
            return Rational(r);
          case 'gcd':
            if (!x.isInteger || !y.isInteger) return null;
            return Rational(x.numerator.gcd(y.numerator));
          case 'lcm':
            if (!x.isInteger || !y.isInteger) return null;
            final g = x.numerator.gcd(y.numerator);
            if (g == BigInt.zero) return Rational.zero;
            return Rational((x.numerator * y.numerator).abs() ~/ g);
          case 'mod':
            if (y == Rational.zero) return null;
            return x - y * Rational((x / y).floor());
        }
      }
      return null;
    default:
      return null;
  }
}

BigInt? _isqrt(BigInt n) {
  if (n.isNegative) return null;
  if (n < BigInt.two) return n;
  var x = BigInt.from(1) << ((n.bitLength + 1) >> 1);
  while (true) {
    final y = (x + n ~/ x) >> 1;
    if (y >= x) break;
    x = y;
  }
  return x * x == n ? x : null;
}

/// « 7/12 », « −3 », « 5 » ; fraction mixte optionnelle « 1 1/2 ».
String formatRational(Rational r, {bool mixed = false, bool unicodeMinus = true}) {
  final minus = unicodeMinus ? '−' : '-';
  if (r.isInteger) {
    final s = r.numerator.toString();
    return s.startsWith('-') ? '$minus${s.substring(1)}' : s;
  }
  final neg = r.numerator.isNegative;
  final n = r.numerator.abs(), d = r.denominator;
  if (mixed && n > d) {
    final whole = n ~/ d, rest = n % d;
    return '${neg ? minus : ''}$whole $rest/$d';
  }
  return '${neg ? minus : ''}$n/$d';
}

/// Écriture décimale exacte ou périodique : 1/3 = 0,(3) ; 1/7 = 0,(142857)
String decimalExpansion(Rational r, {int maxDigits = 60}) {
  final neg = r.numerator.isNegative;
  var n = r.numerator.abs();
  final d = r.denominator;
  final intPart = n ~/ d;
  var rem = n % d;
  if (rem == BigInt.zero) return '${neg ? '−' : ''}$intPart';
  final digits = StringBuffer();
  final seen = <BigInt, int>{};
  var i = 0;
  while (rem != BigInt.zero && i < maxDigits) {
    if (seen.containsKey(rem)) {
      final start = seen[rem]!;
      final s = digits.toString();
      return '${neg ? '−' : ''}$intPart.${s.substring(0, start)}(${s.substring(start)})';
    }
    seen[rem] = i;
    rem *= _ten;
    digits.write(rem ~/ d);
    rem = rem % d;
    i++;
  }
  return '${neg ? '−' : ''}$intPart.$digits${rem == BigInt.zero ? '' : '…'}';
}
