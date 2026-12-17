/// Simplification algébrique : forme canonique « somme de termes »
/// (coefficient × produit de facteurs^exposants), regroupement des termes
/// semblables, des puissances, mise au même dénominateur, constantes
/// évaluées quand le résultat est exact.
library;

import 'dart:math' as m;

import 'ast.dart';
import 'evaluator.dart' show apply1, apply2;

/// Simplifie sans développer les puissances de sommes.
Expr simplify(Expr e) => _Simplifier(expandPowers: false).run(e);

/// Développe complètement (puissances entières de sommes comprises).
Expr expand(Expr e) => _Simplifier(expandPowers: true).run(e);

// ---------------------------------------------------------------------------

class _Factor {
  final Expr base;
  double exp;
  _Factor(this.base, this.exp);
}

class _Term {
  double coef;
  final Map<String, _Factor> f;
  _Term(this.coef, [Map<String, _Factor>? f]) : f = f ?? {};

  _Term copy() => _Term(coef, {for (final e in f.entries) e.key: _Factor(e.value.base, e.value.exp)});

  String get key {
    final keys = f.keys.toList()..sort();
    return keys.map((k) => '$k^${f[k]!.exp}').join('*');
  }

  _Term times(_Term o) {
    final r = copy();
    r.coef *= o.coef;
    for (final e in o.f.entries) {
      final cur = r.f[e.key];
      if (cur == null) {
        r.f[e.key] = _Factor(e.value.base, e.value.exp);
      } else {
        cur.exp += e.value.exp;
        if (cur.exp.abs() < 1e-14) r.f.remove(e.key);
      }
    }
    return r;
  }

  _Term? inverse() {
    if (coef == 0) return null;
    return _Term(1 / coef, {for (final e in f.entries) e.key: _Factor(e.value.base, -e.value.exp)});
  }

  _Term? raise(double n) {
    final c = m.pow(coef, n).toDouble();
    if (!c.isFinite) return null;
    if (coef < 0 && n != n.roundToDouble()) return null;
    return _Term(c, {for (final e in f.entries) e.key: _Factor(e.value.base, e.value.exp * n)});
  }
}

typedef _Poly = Map<String, _Term>;

class _Simplifier {
  final bool expandPowers;
  _Simplifier({required this.expandPowers});

  Expr run(Expr e) {
    try {
      return _s(e);
    } catch (_) {
      return e;
    }
  }

  Expr _s(Expr e) {
    switch (e) {
      case Num() || Sym():
        return e;
      case Neg() || Bin():
        if (e is Bin && e.op == Op.pow) {
          final b = _s(e.a), x = _s(e.b);
          return _fromPoly(_powPoly(b, x));
        }
        return _fromPoly(_toPoly(e));
      case Call(:final name, :final args):
        return _call(name, [for (final a in args) _s(a)]);
      case Tuple(:final items):
        return Tuple([for (final i in items) _s(i)]);
      case ListExpr(:final items):
        return ListExpr([for (final i in items) _s(i)]);
    }
  }

  // ----- fonctions -----
  Expr _call(String name, List<Expr> args) {
    if (args.length == 1) {
      final u = args[0];
      // identités
      if (name == 'ln' && u is Call && u.name == 'exp') return u.args[0];
      if (name == 'exp' && u is Call && u.name == 'ln') return u.args[0];
      if (name == 'ln' && u is Sym && u.name == 'e') return const Num(1);
      if (name == 'ln' && isNum(u, 1)) return const Num(0);
      if (name == 'exp' && isNum(u, 0)) return const Num(1);
      if (name == 'abs' && u is Call && u.name == 'abs') return u;
      if (name == 'sqrt' && u is Bin && u.op == Op.pow && isNum(u.b, 2)) {
        return Call('abs', [u.a]);
      }
      if (name == 'sqrt' && u is Num) {
        final r = _sqrtSimplify(u.value);
        if (r != null) return r;
      }
      if (name == 'sqrt') return _fromPoly(_powPoly(u, const Num(0.5)));
      if (name == 'exp') {
        // exp(u) conservé tel quel (affiché e^u)
      }
    }
    final folded = _foldNumeric(name, args);
    if (folded != null) return folded;
    return Call(name, args);
  }

  /// √n = k√r avec r sans facteur carré.
  Expr? _sqrtSimplify(double n) {
    if (n < 0 || n != n.roundToDouble() || n > 1e12) return null;
    final v = n.toInt();
    final root = m.sqrt(v).round();
    if (root * root == v) return Num(root.toDouble());
    var k = 1, r = v;
    for (var d = 2; d * d <= r; d++) {
      while (r % (d * d) == 0) {
        r ~/= d * d;
        k *= d;
      }
    }
    if (k == 1) return null;
    return Bin(Op.mul, Num(k.toDouble()), Call('sqrt', [Num(r.toDouble())]));
  }

  /// Évalue une fonction à arguments constants si le résultat est « exact ».
  Expr? _foldNumeric(String name, List<Expr> args) {
    if (args.any((a) => a.symbols.any((s) => s != 'pi' && s != 'e'))) return null;
    const allowed = {
      'sin', 'cos', 'tan', 'ln', 'log', 'log10', 'log2', 'exp', 'abs', 'floor',
      'ceil', 'round', 'sign', 'fact', 'nCr', 'nPr', 'gcd', 'lcm', 'mod', 'min',
      'max', 'asin', 'acos', 'atan', 'cbrt', 'root', 'sinh', 'cosh', 'tanh',
    };
    if (!allowed.contains(name)) return null;
    try {
      final vals = [for (final a in args) _numValue(a)];
      if (vals.any((v) => v == null)) return null;
      final double r = vals.length == 1
          ? apply1(name, vals[0]!, false)
          : vals.length == 2
              ? apply2(name, vals[0]!, vals[1]!, false)
              : double.nan;
      if (!r.isFinite) return null;
      final c = _niceRational(r);
      if (c != null) return _ratExpr(c.$1, c.$2);
      return null;
    } catch (_) {
      return null;
    }
  }

  double? _numValue(Expr e) {
    switch (e) {
      case Num(:final value):
        return value;
      case Sym(:final name):
        return name == 'pi' ? m.pi : (name == 'e' ? m.e : null);
      case Neg(:final e):
        final v = _numValue(e);
        return v == null ? null : -v;
      case Bin(:final op, :final a, :final b):
        final x = _numValue(a), y = _numValue(b);
        if (x == null || y == null) return null;
        return switch (op) {
          Op.add => x + y,
          Op.sub => x - y,
          Op.mul => x * y,
          Op.div => x / y,
          Op.pow => m.pow(x, y).toDouble(),
        };
      case Call(:final name, :final args):
        final vs = [for (final a in args) _numValue(a)];
        if (vs.any((v) => v == null)) return null;
        if (vs.length == 1) return apply1(name, vs[0]!, false);
        if (vs.length == 2) return apply2(name, vs[0]!, vs[1]!, false);
        return null;
      default:
        return null;
    }
  }

  // ----- polynômes généralisés -----
  _Poly _toPoly(Expr e) {
    switch (e) {
      case Num(:final value):
        return value == 0 ? {} : {'': _Term(value)};
      case Neg(:final e):
        return _scale(_toPoly(e), -1);
      case Bin(:final op, :final a, :final b):
        switch (op) {
          case Op.add:
            return _addP(_toPoly(a), _toPoly(b));
          case Op.sub:
            return _addP(_toPoly(a), _scale(_toPoly(b), -1));
          case Op.mul:
            return _mulP(_toPoly(a), _toPoly(b));
          case Op.div:
            final pb = _toPoly(b);
            if (pb.length == 1) {
              final inv = pb.values.first.inverse();
              if (inv != null) return _mulP(_toPoly(a), {inv.key: inv});
            }
            if (pb.isEmpty) return _atom(Bin(Op.div, _s(a), const Num(0)));
            final den = _fromPoly(pb);
            return _mulP(_toPoly(a), _single(den, -1));
          case Op.pow:
            return _powPoly(_s(a), _s(b));
        }
      case Sym():
        return _single(e, 1);
      case Call():
        final s = _s(e);
        if (s is Call) return _single(s, 1);
        return _toPoly(s);
      default:
        return _atom(e);
    }
  }

  _Poly _powPoly(Expr base, Expr exp) {
    if (exp is Num || (exp is Neg && exp.e is Num) || _isNumFrac(exp)) {
      final n = _numValue(exp)!;
      if (n == 0) return {'': _Term(1)};
      if (n == 1) return _toPoly(base);
      final pb = _toPoly(base);
      if (pb.isEmpty) return n > 0 ? {} : _atom(Bin(Op.pow, base, exp));
      if (pb.length == 1) {
        final t = pb.values.first;
        // coefficient numérique pur : on garde √2, ∛3… exacts
        if (t.f.isEmpty && n != n.roundToDouble()) {
          final v = m.pow(t.coef, n).toDouble();
          final nice = _niceRational(v);
          if (nice != null) return {'': _Term(v)};
          if (t.coef > 0 && t.coef == t.coef.roundToDouble() && n == 0.5) {
            final r = _sqrtSimplify(t.coef);
            if (r != null) return _toPoly(r);
          }
          return _single(Num(t.coef), n);
        }
        final raised = (n == n.roundToDouble() || t.coef > 0) ? t.raise(n) : null;
        if (raised != null) return {raised.key: raised};
      } else if (expandPowers && n == n.roundToDouble() && n > 1 && n <= 12) {
        var r = pb;
        for (var i = 1; i < n; i++) {
          r = _mulP(r, pb, force: true);
        }
        return r;
      }
      return _single(_fromPoly(pb), n);
    }
    // e^u
    if (base is Sym && base.name == 'e') return _single(Call('exp', [exp]), 1);
    return _atom(Bin(Op.pow, base, exp));
  }

  bool _isNumFrac(Expr e) {
    if (e is Neg) return _isNumFrac(e.e);
    return e is Bin && e.op == Op.div && e.a is Num && e.b is Num;
  }

  _Poly _single(Expr base, double exp) {
    if (base is Num) {
      if (exp == 1) return {'': _Term(base.value)};
    }
    final k = debug(base);
    final t = _Term(1, {k: _Factor(base, exp)});
    return {t.key: t};
  }

  _Poly _atom(Expr e) => _single(e, 1);

  _Poly _scale(_Poly p, double k) => {
        for (final e in p.entries) e.key: (e.value.copy()..coef *= k),
      };

  _Poly _addP(_Poly a, _Poly b) {
    final r = {for (final e in a.entries) e.key: e.value.copy()};
    for (final e in b.entries) {
      final cur = r[e.key];
      if (cur == null) {
        r[e.key] = e.value.copy();
      } else {
        cur.coef += e.value.coef;
        if (_clean(cur.coef) == 0) r.remove(e.key);
      }
    }
    return r;
  }

  _Poly _mulP(_Poly a, _Poly b, {bool force = false}) {
    if (a.isEmpty || b.isEmpty) return {};
    if (!force && a.length > 1 && b.length > 1 && a.length * b.length > 16) {
      return _mulP(_single(_fromPoly(a), 1), _single(_fromPoly(b), 1));
    }
    _Poly r = {};
    for (final x in a.values) {
      for (final y in b.values) {
        final t = x.times(y);
        r = _addP(r, {t.key: t});
      }
    }
    return r;
  }

  // ----- reconstruction -----
  Expr _fromPoly(_Poly p) {
    final terms = p.values.where((t) => _clean(t.coef) != 0).toList();
    if (terms.isEmpty) return const Num(0);

    // Mise au même dénominateur si tous les termes sont des fractions
    if (terms.length > 1 && terms.every((t) => t.f.values.any((f) => f.exp < 0))) {
      final lcd = <String, _Factor>{};
      for (final t in terms) {
        for (final e in t.f.entries) {
          if (e.value.exp < 0) {
            final cur = lcd[e.key];
            if (cur == null || -e.value.exp > cur.exp) {
              lcd[e.key] = _Factor(e.value.base, -e.value.exp);
            }
          }
        }
      }
      final denTerm = _Term(1, lcd);
      final numer = <String, _Term>{};
      for (final t in terms) {
        final nt = t.times(denTerm);
        numer[nt.key] = nt;
      }
      var numExpr = _fromPoly(numer);
      final denExpr = _termExpr(denTerm);
      if (numExpr is Neg) {
        return Neg(Bin(Op.div, numExpr.e, denExpr));
      }
      return Bin(Op.div, numExpr, denExpr);
    }

    terms.sort(_termOrder);
    // « 1 − x² » plutôt que « −x² + 1 »
    if (terms.length == 2 && _clean(terms[0].coef) < 0 && _clean(terms[1].coef) > 0) {
      terms.insert(0, terms.removeAt(1));
    }
    Expr? out;
    for (final t in terms) {
      final neg = _clean(t.coef) < 0;
      final te = _termExpr(neg ? (t.copy()..coef = -t.coef) : t);
      if (out == null) {
        out = neg ? Neg(te) : te;
      } else {
        out = Bin(neg ? Op.sub : Op.add, out, te);
      }
    }
    return out!;
  }

  int _termOrder(_Term a, _Term b) {
    final da = _degree(a), db = _degree(b);
    if (da != db) return db.compareTo(da);
    if (a.f.isEmpty != b.f.isEmpty) return a.f.isEmpty ? 1 : -1;
    return a.key.compareTo(b.key);
  }

  double _degree(_Term t) {
    var d = 0.0;
    for (final f in t.f.values) {
      if (f.base is Sym && (f.base as Sym).name != 'pi' && (f.base as Sym).name != 'e') {
        d += f.exp;
      } else if (f.base.symbols.isNotEmpty && f.base is! Sym) {
        d += 0.5 * f.exp;
      }
    }
    return d;
  }

  /// coef × facteurs, avec dénominateur explicite.
  Expr _termExpr(_Term t) {
    final coef = _clean(t.coef);
    final numF = <Expr>[];
    final denF = <Expr>[];
    final entries = t.f.values.toList()
      ..sort((a, b) => _factorRank(a.base).compareTo(_factorRank(b.base)));
    for (final f in entries) {
      if (f.exp > 0) {
        numF.add(_powExpr(f.base, f.exp));
      } else if (f.exp < 0) {
        denF.add(_powExpr(f.base, -f.exp));
      }
    }
    Expr? numerator;
    Expr? denominator;
    final r = _niceRational(coef);
    if (r != null) {
      final (p, q) = r;
      if (p != 1 || numF.isEmpty) numerator = Num(p.toDouble());
      if (q != 1) denominator = Num(q.toDouble());
    } else {
      numerator = Num(coef);
    }
    for (final f in numF) {
      numerator = numerator == null ? f : Bin(Op.mul, numerator, f);
    }
    for (final f in denF) {
      denominator = denominator == null ? f : Bin(Op.mul, denominator, f);
    }
    numerator ??= const Num(1);
    return denominator == null ? numerator : Bin(Op.div, numerator, denominator);
  }

  int _factorRank(Expr b) {
    if (b is Num) return 0;
    if (b is Sym) return (b.name == 'pi' || b.name == 'e') ? 1 : 2;
    if (b is Call) return 4;
    return 3;
  }

  Expr _powExpr(Expr base, double exp) {
    if (exp == 1) return base;
    if (exp == 0.5) return Call('sqrt', [base]);
    if (exp == exp.roundToDouble()) return Bin(Op.pow, base, Num(exp));
    final r = _niceRational(exp);
    if (r != null) {
      return Bin(Op.pow, base, Bin(Op.div, Num(r.$1.toDouble()), Num(r.$2.toDouble())));
    }
    return Bin(Op.pow, base, Num(exp));
  }
}

double _clean(double v) {
  if (v.abs() < 1e-13) return 0;
  final r = v.roundToDouble();
  if ((v - r).abs() < 1e-11 * m.max(1, v.abs())) return r;
  return v;
}

/// p/q « simple » (q ≤ 1000) proche de v, sinon null.
(int, int)? _niceRational(double v) {
  if (!v.isFinite) return null;
  if (v.abs() > 1e15) return null;
  final r = v.roundToDouble();
  if ((v - r).abs() < 1e-11 * m.max(1, v.abs())) return (r.toInt(), 1);
  // fractions continues
  var x = v.abs();
  var h0 = 1, h1 = 0, k0 = 0, k1 = 1;
  for (var i = 0; i < 20; i++) {
    final a = x.floor();
    final h2 = a * h0 + h1, k2 = a * k0 + k1;
    if (k2 > 1000) break;
    h1 = h0;
    h0 = h2;
    k1 = k0;
    k0 = k2;
    final approx = h0 / k0;
    if ((approx - v.abs()).abs() < 1e-11 * m.max(1, v.abs())) {
      return (v < 0 ? -h0 : h0, k0);
    }
    final frac = x - a;
    if (frac < 1e-15) break;
    x = 1 / frac;
  }
  return null;
}

/// Exposé pour les autres modules.
(int, int)? niceRational(double v) => _niceRational(v);

Expr _ratExpr(int p, int q) {
  if (q == 1) return p < 0 ? Neg(Num(-p.toDouble())) : Num(p.toDouble());
  final f = Bin(Op.div, Num(p.abs().toDouble()), Num(q.toDouble()));
  return p < 0 ? Neg(f) : f;
}

/// Coefficients [a0, a1, …, an] si [e] est un polynôme en [v], sinon null.
List<double>? polynomialCoefficients(Expr e, [String v = 'x']) {
  final ex = expand(e);
  final s = _Simplifier(expandPowers: true);
  final p = s._toPoly(ex);
  final coeffs = <int, double>{};
  for (final t in p.values) {
    var deg = 0;
    var coef = t.coef;
    for (final f in t.f.values) {
      if (f.base is Sym && (f.base as Sym).name == v) {
        if (f.exp < 0 || f.exp != f.exp.roundToDouble()) return null;
        deg += f.exp.toInt();
      } else if (f.base.dependsOn(v)) {
        return null;
      } else {
        // facteur constant (π, √2…)
        final val = s._numValue(f.base);
        if (val == null) return null;
        coef *= m.pow(val, f.exp);
      }
    }
    coeffs[deg] = (coeffs[deg] ?? 0) + coef;
  }
  if (coeffs.isEmpty) return [0];
  final n = coeffs.keys.reduce(m.max);
  if (n > 200) return null;
  return [for (var i = 0; i <= n; i++) _clean(coeffs[i] ?? 0)];
}
