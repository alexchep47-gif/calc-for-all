/// Compilation d'un arbre en fermetures Dart (évaluation rapide, utilisée
/// par le grapheur pour des dizaines de milliers de points par image),
/// et évaluation complexe.
library;

import 'dart:math' as m;

import 'ast.dart';
import 'complex.dart';
import 'derivative.dart';
import 'numeric.dart' as numeric;
import 'simplify.dart';
import 'special.dart' as sp;

/// Fonction définie par l'utilisateur : f(x) = corps.
class FunctionDef {
  final String name;
  final List<String> params;
  final Expr body;
  const FunctionDef(this.name, this.params, this.body);
}

/// Contexte d'évaluation.
class MathContext {
  final bool degrees;
  final Map<String, double> params;
  final Map<String, FunctionDef> functions;

  /// Noms de variables libres fournies à l'évaluation (x, y, t, θ, n…).
  final Set<String> variables;

  const MathContext({
    this.degrees = false,
    this.params = const {},
    this.functions = const {},
    this.variables = const {'x'},
  });

  MathContext copyWith({
    bool? degrees,
    Map<String, double>? params,
    Map<String, FunctionDef>? functions,
    Set<String>? variables,
  }) =>
      MathContext(
        degrees: degrees ?? this.degrees,
        params: params ?? this.params,
        functions: functions ?? this.functions,
        variables: variables ?? this.variables,
      );
}

/// Valeurs des variables au moment de l'évaluation.
class Env {
  double x = 0, y = 0, t = 0, theta = 0;
  final Map<String, double> v = {};
  Env([this.x = 0]);
}

typedef Fn = double Function(Env env);

const double phi = 1.6180339887498948482;

/// Compile [e] ; lève [MathError] si un symbole est inconnu.
Fn compile(Expr e, [MathContext ctx = const MathContext()]) =>
    _Compiler(ctx).c(e, const {}, 0);

/// Évaluation directe (calculatrice).
double evaluate(Expr e, [MathContext ctx = const MathContext(), double x = 0]) =>
    compile(e, ctx)(Env(x));

class _Compiler {
  final MathContext ctx;
  _Compiler(this.ctx);

  Fn c(Expr e, Set<String> bound, int depth) {
    if (depth > 64) {
      throw const MathError('Définition récursive', 'Recursive definition');
    }
    switch (e) {
      case Num(:final value):
        return (_) => value;
      case Sym(:final name):
        return _sym(name, bound);
      case Neg(:final e):
        final f = c(e, bound, depth);
        return (env) => -f(env);
      case Bin(:final op, :final a, :final b):
        final fa = c(a, bound, depth), fb = c(b, bound, depth);
        switch (op) {
          case Op.add:
            return (env) => fa(env) + fb(env);
          case Op.sub:
            return (env) => fa(env) - fb(env);
          case Op.mul:
            return (env) => fa(env) * fb(env);
          case Op.div:
            return (env) => fa(env) / fb(env);
          case Op.pow:
            // exposant rationnel à dénominateur impair : (-8)^(1/3) = -2
            final oddRoot = _oddRootExponent(b);
            if (oddRoot != null) {
              final (p, q) = oddRoot;
              return (env) {
                final x = fa(env);
                if (x >= 0) return m.pow(x, p / q).toDouble();
                final r = -m.pow(-x, 1 / q).toDouble();
                return m.pow(r, p).toDouble();
              };
            }
            if (b is Num) {
              final n = b.value;
              if (n == 2) {
                return (env) {
                  final v = fa(env);
                  return v * v;
                };
              }
              return (env) => m.pow(fa(env), n).toDouble();
            }
            return (env) => realPow(fa(env), fb(env));
        }
      case Call(:final name, :final args):
        return _call(name, args, bound, depth);
      case Tuple():
        throw const MathError(
            'Un couple (a, b) ne donne pas un nombre', 'A pair (a, b) is not a number');
      case ListExpr():
        throw const MathError(
            'Une liste ne donne pas un nombre', 'A list is not a number');
    }
  }

  Fn _sym(String name, Set<String> bound) {
    if (bound.contains(name)) return (env) => env.v[name] ?? double.nan;
    if (ctx.variables.contains(name)) {
      switch (name) {
        case 'x':
          return (env) => env.x;
        case 'y':
          return (env) => env.y;
        case 't':
          return (env) => env.t;
        case 'θ':
          return (env) => env.theta;
        default:
          return (env) => env.v[name] ?? double.nan;
      }
    }
    final params = ctx.params;
    if (params.containsKey(name)) return (_) => params[name] ?? double.nan;
    switch (name) {
      case 'pi':
        return (_) => m.pi;
      case 'tau':
        return (_) => 2 * m.pi;
      case 'e':
        return (_) => m.e;
      case 'phi':
        return (_) => phi;
      case 'inf':
        return (_) => double.infinity;
      case 'i':
        throw const MathError(
          'Nombre complexe : utilisez le mode complexe',
          'Complex number: use complex mode',
        );
    }
    throw MathError('Variable inconnue : $name', 'Unknown variable: $name');
  }

  Fn _call(String name, List<Expr> args, Set<String> bound, int depth) {
    // ----- fonctions utilisateur (et dérivées f', f'') -----
    var base = name;
    var primes = 0;
    while (base.endsWith("'")) {
      base = base.substring(0, base.length - 1);
      primes++;
    }
    final def = ctx.functions[base];
    if (def != null) {
      if (args.length != def.params.length) {
        throw MathError(
          '$base attend ${def.params.length} argument(s)',
          '$base expects ${def.params.length} argument(s)',
        );
      }
      var body = def.body;
      for (var p = 0; p < primes; p++) {
        body = simplify(differentiate(body, def.params.first));
      }
      final inlined = substitute(body, {
        for (var i = 0; i < args.length; i++) def.params[i]: args[i],
      });
      return c(inlined, bound, depth + 1);
    }
    if (primes > 0) {
      throw MathError('Fonction inconnue : $base', 'Unknown function: $base');
    }

    // ----- opérateurs à variable liée -----
    if (name == 'sum' || name == 'prod') {
      _arity(name, args, 4);
      final v = _boundName(args[1], name);
      final body = c(args[0], {...bound, v}, depth);
      final fa = c(args[2], bound, depth), fb = c(args[3], bound, depth);
      final isSum = name == 'sum';
      return (env) {
        final a = fa(env).round(), b = fb(env).round();
        if (b - a > 1000000) return double.nan;
        final saved = env.v[v];
        var acc = isSum ? 0.0 : 1.0;
        for (var k = a; k <= b; k++) {
          env.v[v] = k.toDouble();
          final val = body(env);
          acc = isSum ? acc + val : acc * val;
        }
        if (saved == null) {
          env.v.remove(v);
        } else {
          env.v[v] = saved;
        }
        return acc;
      };
    }
    if (name == 'int') {
      _arity(name, args, 4);
      final v = _boundName(args[1], name);
      final body = c(args[0], {...bound, v}, depth);
      final fa = c(args[2], bound, depth), fb = c(args[3], bound, depth);
      return (env) {
        final saved = env.v[v];
        final r = numeric.integrate((t) {
          env.v[v] = t;
          return body(env);
        }, fa(env), fb(env));
        if (saved == null) {
          env.v.remove(v);
        } else {
          env.v[v] = saved;
        }
        return r.value;
      };
    }
    if (name == 'diff') {
      // diff(f, x, a) : f'(a) symbolique
      if (args.length != 3 && args.length != 2) _arity(name, args, 3);
      final v = _boundName(args[1], name);
      final d = simplify(differentiate(args[0], v));
      if (args.length == 2) return c(d, bound, depth);
      final body = c(d, {...bound, v}, depth);
      final fa = c(args[2], bound, depth);
      return (env) {
        final saved = env.v[v];
        env.v[v] = fa(env);
        final r = body(env);
        if (saved == null) {
          env.v.remove(v);
        } else {
          env.v[v] = saved;
        }
        return r;
      };
    }

    // ----- fonctions sur listes -----
    const listFns = {
      'mean', 'median', 'stdev', 'stdevp', 'var', 'varp', 'total', 'count',
      'min', 'max', 'gcd', 'lcm',
    };
    if (listFns.contains(name)) {
      final items = <Expr>[
        for (final a in args)
          if (a is ListExpr) ...a.items else a,
      ];
      if (items.isEmpty) {
        throw MathError('$name : liste vide', '$name: empty list');
      }
      final fs = [for (final a in items) c(a, bound, depth)];
      return (env) => listFunction(name, [for (final f in fs) f(env)]);
    }

    if (name == 'rand') {
      final rng = m.Random();
      return (_) => rng.nextDouble();
    }

    // log_b(x)
    if (name.startsWith('log_')) {
      final baseExpr = name.substring(4);
      final b = double.tryParse(baseExpr) ??
          (baseExpr == 'e' ? m.e : null);
      if (b == null) {
        throw const MathError('Base de logarithme invalide', 'Invalid log base');
      }
      _arity(name, args, 1);
      final f = c(args[0], bound, depth);
      final lb = m.log(b);
      return (env) => m.log(f(env)) / lb;
    }

    final fs = [for (final a in args) c(a, bound, depth)];
    final deg = ctx.degrees;
    switch (fs.length) {
      case 0:
        throw MathError('$name : argument manquant', '$name: missing argument');
      case 1:
        if (!kUnary.contains(name)) {
          if (name == 'log' || name == 'round') {
            // log(x) ou round(x) : une seule forme
          } else {
            _arity(name, args, kBinary.contains(name) ? 2 : 1);
          }
        }
        final f = fs[0];
        return (env) => apply1(name, f(env), deg);
      case 2:
        if (!kBinary.contains(name)) _arity(name, args, 1);
        final f = fs[0], g = fs[1];
        return (env) => apply2(name, f(env), g(env), deg);
      default:
        final all = fs;
        if (name == 'normalcdf' && all.length == 4) {
          return (env) {
            final a = all[0](env), b = all[1](env), mu = all[2](env), s = all[3](env);
            return 0.5 * (sp.erfc(-(b - mu) / (s * m.sqrt2)) - sp.erfc(-(a - mu) / (s * m.sqrt2)));
          };
        }
        if (name == 'normalpdf' && all.length == 3) {
          return (env) {
            final x = all[0](env), mu = all[1](env), s = all[2](env);
            final z = (x - mu) / s;
            return m.exp(-z * z / 2) / (s * m.sqrt(2 * m.pi));
          };
        }
        if ((name == 'binompdf' || name == 'binomcdf') && all.length == 3) {
          return (env) => binom(name, all[0](env), all[1](env), all[2](env));
        }
        if (name == 'randint' && all.length == 2) {
          final rng = m.Random();
          return (env) {
            final a = all[0](env).round(), b = all[1](env).round();
            return (a + rng.nextInt(m.max(1, b - a + 1))).toDouble();
          };
        }
        throw MathError(
            '$name : trop d\'arguments', '$name: too many arguments');
    }
  }

  String _boundName(Expr e, String fn) {
    if (e is Sym) return e.name;
    throw MathError(
      '$fn : le 2e argument doit être une variable',
      '$fn: 2nd argument must be a variable',
    );
  }

  void _arity(String name, List<Expr> args, int n) {
    if (args.length != n) {
      throw MathError(
        '$name attend $n argument(s)',
        '$name expects $n argument(s)',
      );
    }
  }
}

/// Exposant p/q avec q impair (ex. 1/3, 2/3, -1/5) → (p, q).
(int, int)? _oddRootExponent(Expr b) {
  Expr e = b;
  var sign = 1;
  if (e is Neg) {
    sign = -1;
    e = e.e;
  }
  if (e is Bin && e.op == Op.div && e.a is Num && e.b is Num) {
    final p = (e.a as Num).value, q = (e.b as Num).value;
    if (p == p.roundToDouble() && q == q.roundToDouble() && q.toInt().isOdd && q > 1) {
      return (sign * p.toInt(), q.toInt());
    }
  }
  return null;
}

/// Puissance réelle : (-8)^(1/3) = -2 si l'exposant est (presque) p/q impair.
double realPow(double a, double b) {
  if (a < 0 && b != b.roundToDouble()) {
    // détecte 1/3, 2/5…
    for (var q = 3; q <= 15; q += 2) {
      final p = b * q;
      if ((p - p.roundToDouble()).abs() < 1e-12) {
        final r = -m.pow(-a, 1 / q).toDouble();
        return m.pow(r, p.roundToDouble()).toDouble();
      }
    }
    return double.nan;
  }
  return m.pow(a, b).toDouble();
}

const Set<String> kUnary = {
  'sin', 'cos', 'tan', 'sec', 'csc', 'cot', 'asin', 'acos', 'atan', 'asec',
  'acsc', 'acot', 'sinh', 'cosh', 'tanh', 'asinh', 'acosh', 'atanh', 'coth',
  'sech', 'csch', 'exp', 'ln', 'log', 'log2', 'log10', 'sqrt', 'cbrt', 'abs',
  'sign', 'floor', 'ceil', 'round', 'trunc', 'frac', 'fact', 'gamma', 'erf',
  'erfc', 're', 'im', 'arg', 'conj', 'isprime', 'deg', 'rad',
};

const Set<String> kBinary = {
  'root', 'mod', 'gcd', 'lcm', 'min', 'max', 'hypot', 'atan2', 'nCr', 'nPr',
  'beta', 'log', 'round', 'poissonpdf', 'poissoncdf', 'randint',
};

double _toRad(double a, bool deg) => deg ? a * m.pi / 180 : a;
double _fromRad(double a, bool deg) => deg ? a * 180 / m.pi : a;

/// Sinus « propre » : sin(π) = 0 exactement, cos(π/2) = 0…
double _cleanTrig(double v) => v.abs() < 1e-15 ? 0 : v;

double apply1(String name, double a, bool deg) {
  switch (name) {
    case 'sin':
      if (deg && a % 180 == 0) return 0;
      return _cleanTrig(m.sin(_toRad(a, deg)));
    case 'cos':
      if (deg && (a - 90) % 180 == 0) return 0;
      return _cleanTrig(m.cos(_toRad(a, deg)));
    case 'tan':
      if (deg && (a - 90) % 180 == 0) return double.nan;
      if (deg && a % 180 == 0) return 0;
      return _cleanTrig(m.tan(_toRad(a, deg)));
    case 'sec':
      return 1 / m.cos(_toRad(a, deg));
    case 'csc':
      return 1 / m.sin(_toRad(a, deg));
    case 'cot':
      return 1 / m.tan(_toRad(a, deg));
    case 'asin':
      return _fromRad(m.asin(a), deg);
    case 'acos':
      return _fromRad(m.acos(a), deg);
    case 'atan':
      return _fromRad(m.atan(a), deg);
    case 'asec':
      return _fromRad(m.acos(1 / a), deg);
    case 'acsc':
      return _fromRad(m.asin(1 / a), deg);
    case 'acot':
      return _fromRad(a == 0 ? m.pi / 2 : m.atan(1 / a) + (a < 0 ? m.pi : 0), deg);
    case 'sinh':
      return (m.exp(a) - m.exp(-a)) / 2;
    case 'cosh':
      return (m.exp(a) + m.exp(-a)) / 2;
    case 'tanh':
      if (a > 20) return 1;
      if (a < -20) return -1;
      final e2 = m.exp(2 * a);
      return (e2 - 1) / (e2 + 1);
    case 'coth':
      return 1 / apply1('tanh', a, deg);
    case 'sech':
      return 1 / apply1('cosh', a, deg);
    case 'csch':
      return 1 / apply1('sinh', a, deg);
    case 'asinh':
      return a.isNegative
          ? -m.log(-a + m.sqrt(a * a + 1))
          : m.log(a + m.sqrt(a * a + 1));
    case 'acosh':
      return a < 1 ? double.nan : m.log(a + m.sqrt(a * a - 1));
    case 'atanh':
      return a.abs() >= 1 ? (a.abs() == 1 ? a * double.infinity : double.nan) : 0.5 * m.log((1 + a) / (1 - a));
    case 'exp':
      return m.exp(a);
    case 'ln':
      return a == 0 ? double.negativeInfinity : (a < 0 ? double.nan : m.log(a));
    case 'log':
    case 'log10':
      if (a <= 0) return a == 0 ? double.negativeInfinity : double.nan;
      final r = m.log(a) / m.ln10;
      final rr = r.roundToDouble();
      return (r - rr).abs() < 1e-14 ? rr : r;
    case 'log2':
      if (a <= 0) return a == 0 ? double.negativeInfinity : double.nan;
      final r = m.log(a) / m.ln2;
      final rr = r.roundToDouble();
      return (r - rr).abs() < 1e-14 ? rr : r;
    case 'sqrt':
      return a < 0 ? double.nan : m.sqrt(a);
    case 'cbrt':
      if (a == 0) return 0;
      final r = a < 0 ? -m.pow(-a, 1 / 3).toDouble() : m.pow(a, 1 / 3).toDouble();
      final rr = r.roundToDouble();
      return (rr * rr * rr == a) ? rr : r;
    case 'abs':
      return a.abs();
    case 'sign':
      return a.isNaN ? a : (a > 0 ? 1 : (a < 0 ? -1 : 0));
    case 'floor':
      return a.floorToDouble();
    case 'ceil':
      return a.ceilToDouble();
    case 'round':
      return a.roundToDouble();
    case 'trunc':
      return a.truncateToDouble();
    case 'frac':
      return a - a.floorToDouble();
    case 'fact':
      return sp.factorial(a);
    case 'gamma':
      return sp.gamma(a);
    case 'erf':
      return sp.erf(a);
    case 'erfc':
      return sp.erfc(a);
    case 're':
      return a;
    case 'im':
      return 0;
    case 'arg':
      return a >= 0 ? 0 : _fromRad(m.pi, deg);
    case 'conj':
      return a;
    case 'isprime':
      return a == a.roundToDouble() && a < 9e15 && sp.isPrime(a.toInt()) ? 1 : 0;
    case 'deg':
      // 30° → valeur en unité courante
      return deg ? a : a * m.pi / 180;
    case 'rad':
      return deg ? a * 180 / m.pi : a;
  }
  throw MathError('Fonction inconnue : $name', 'Unknown function: $name');
}

double apply2(String name, double a, double b, bool deg) {
  switch (name) {
    case 'root':
      // root(n, x) : racine n-ième de x
      if (a == 0) return double.nan;
      if (b < 0) {
        if (a == a.roundToDouble() && a.toInt().isOdd) {
          return -m.pow(-b, 1 / a).toDouble();
        }
        return double.nan;
      }
      final r = m.pow(b, 1 / a).toDouble();
      final rr = r.roundToDouble();
      if (a == a.roundToDouble() && m.pow(rr, a) == b) return rr;
      return r;
    case 'mod':
      if (b == 0) return double.nan;
      return a - b * (a / b).floorToDouble();
    case 'gcd':
      return sp.gcdD(a, b);
    case 'lcm':
      return sp.lcmD(a, b);
    case 'min':
      return m.min(a, b);
    case 'max':
      return m.max(a, b);
    case 'hypot':
      return m.sqrt(a * a + b * b);
    case 'atan2':
      return _fromRad(m.atan2(a, b), deg);
    case 'nCr':
      return sp.nCr(a, b);
    case 'nPr':
      return sp.nPr(a, b);
    case 'beta':
      return sp.beta(a, b);
    case 'log':
      // log(x, b) : logarithme de base b
      return m.log(a) / m.log(b);
    case 'round':
      final p = m.pow(10, b.round()).toDouble();
      return (a * p).roundToDouble() / p;
    case 'poissonpdf':
      if (b != b.roundToDouble() || b < 0) return 0;
      return m.exp(b * m.log(a) - a - sp.lgamma(b + 1));
    case 'poissoncdf':
      var s = 0.0;
      for (var k = 0; k <= b.floor(); k++) {
        s += m.exp(k * m.log(a) - a - sp.lgamma(k + 1.0));
      }
      return m.min(1, s);
  }
  throw MathError('Fonction inconnue : $name', 'Unknown function: $name');
}

double binom(String name, double n, double p, double k) {
  double pdf(double k) {
    if (k != k.roundToDouble() || k < 0 || k > n) return 0;
    if (p == 0) return k == 0 ? 1 : 0;
    if (p == 1) return k == n ? 1 : 0;
    return m.exp(sp.lgamma(n + 1) - sp.lgamma(k + 1) - sp.lgamma(n - k + 1) +
        k * m.log(p) + (n - k) * m.log(1 - p));
  }

  if (name == 'binompdf') return pdf(k);
  var s = 0.0;
  for (var j = 0; j <= m.min(k, n).floor(); j++) {
    s += pdf(j.toDouble());
  }
  return m.min(1, s);
}

double listFunction(String name, List<double> v) {
  switch (name) {
    case 'count':
      return v.length.toDouble();
    case 'total':
      return v.fold(0.0, (a, b) => a + b);
    case 'mean':
      return v.fold(0.0, (a, b) => a + b) / v.length;
    case 'median':
      final s = [...v]..sort();
      final n = s.length;
      return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
    case 'var':
    case 'varp':
    case 'stdev':
    case 'stdevp':
      final n = v.length;
      final mean = v.fold(0.0, (a, b) => a + b) / n;
      final ss = v.fold(0.0, (a, b) => a + (b - mean) * (b - mean));
      final sample = name == 'var' || name == 'stdev';
      if (sample && n < 2) return double.nan;
      final variance = ss / (sample ? n - 1 : n);
      return name.startsWith('var') ? variance : m.sqrt(variance);
    case 'min':
      return v.reduce(m.min);
    case 'max':
      return v.reduce(m.max);
    case 'gcd':
      return v.reduce(sp.gcdD);
    case 'lcm':
      return v.reduce(sp.lcmD);
  }
  return double.nan;
}

// ======================================================================
// Évaluation complexe
// ======================================================================

/// Évalue [e] dans ℂ (i = unité imaginaire).
Complex evaluateComplex(Expr e, [MathContext ctx = const MathContext()]) {
  Complex ev(Expr e, int depth) {
    if (depth > 64) {
      throw const MathError('Définition récursive', 'Recursive definition');
    }
    switch (e) {
      case Num(:final value):
        return Complex(value);
      case Sym(:final name):
        switch (name) {
          case 'i':
            return Complex.i;
          case 'pi':
            return const Complex(m.pi);
          case 'e':
            return const Complex(m.e);
          case 'tau':
            return const Complex(2 * m.pi);
          case 'phi':
            return const Complex(phi);
        }
        final p = ctx.params[name];
        if (p != null) return Complex(p);
        throw MathError('Variable inconnue : $name', 'Unknown variable: $name');
      case Neg(:final e):
        return -ev(e, depth);
      case Bin(:final op, :final a, :final b):
        final x = ev(a, depth), y = ev(b, depth);
        return switch (op) {
          Op.add => x + y,
          Op.sub => x - y,
          Op.mul => x * y,
          Op.div => x / y,
          Op.pow => x.pow(y),
        };
      case Call(:final name, :final args):
        final def = ctx.functions[name];
        if (def != null && def.params.length == args.length) {
          return ev(
            substitute(def.body, {
              for (var i = 0; i < args.length; i++) def.params[i]: args[i],
            }),
            depth + 1,
          );
        }
        if (args.length == 2) {
          final a = ev(args[0], depth), b = ev(args[1], depth);
          if (name == 'root') return b.pow(const Complex(1) / a);
          if (a.isReal && b.isReal) {
            return Complex(apply2(name, a.re, b.re, ctx.degrees));
          }
          throw MathError('$name : arguments réels attendus', '$name: real arguments expected');
        }
        if (args.length != 1) {
          // fonctions réelles à plusieurs arguments
          return Complex(evaluate(e, ctx));
        }
        final z = ev(args[0], depth);
        Complex rad(Complex z) => ctx.degrees ? z.scale(m.pi / 180) : z;
        Complex unrad(Complex z) => ctx.degrees ? z.scale(180 / m.pi) : z;
        switch (name) {
          case 'sqrt':
            return z.sqrt();
          case 'cbrt':
            if (z.isReal) return Complex(apply1('cbrt', z.re, false));
            return z.pow(const Complex(1 / 3));
          case 'exp':
            return z.exp();
          case 'ln':
            return z.log();
          case 'log':
          case 'log10':
            return z.log().scale(1 / m.ln10);
          case 'log2':
            return z.log().scale(1 / m.ln2);
          case 'abs':
            return Complex(z.abs);
          case 'arg':
            return Complex(ctx.degrees ? z.arg * 180 / m.pi : z.arg);
          case 'conj':
            return z.conj;
          case 're':
            return Complex(z.re);
          case 'im':
            return Complex(z.im);
          case 'sin':
            return rad(z).sin();
          case 'cos':
            return rad(z).cos();
          case 'tan':
            return rad(z).tan();
          case 'asin':
            return unrad(z.asin());
          case 'acos':
            return unrad(z.acos());
          case 'atan':
            return unrad(z.atan());
          case 'sinh':
            return z.sinh();
          case 'cosh':
            return z.cosh();
          case 'tanh':
            return z.tanh();
        }
        if (z.isReal) return Complex(apply1(name, z.re, ctx.degrees));
        throw MathError(
            '$name non défini pour un complexe', '$name undefined for complex input');
      case Tuple():
      case ListExpr():
        throw const MathError('Expression non numérique', 'Not a number');
    }
  }

  return ev(e, 0);
}
