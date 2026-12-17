/// Dérivation symbolique (règles de somme, produit, quotient, puissance,
/// chaîne) pour toutes les fonctions usuelles.
library;

import 'dart:math' as m;

import 'ast.dart';

/// d/dv [e] (non simplifiée : passer le résultat à `simplify`).
Expr differentiate(Expr e, [String v = 'x']) {
  if (!e.dependsOn(v)) return const Num(0);
  switch (e) {
    case Num():
      return const Num(0);
    case Sym(:final name):
      return Num(name == v ? 1 : 0);
    case Neg(:final e):
      return Neg(differentiate(e, v));
    case Bin(:final op, :final a, :final b):
      final da = differentiate(a, v), db = differentiate(b, v);
      switch (op) {
        case Op.add:
          return add(da, db);
        case Op.sub:
          return sub(da, db);
        case Op.mul:
          if (!a.dependsOn(v)) return mul(a, db);
          if (!b.dependsOn(v)) return mul(da, b);
          return add(mul(da, b), mul(a, db));
        case Op.div:
          if (!b.dependsOn(v)) return div(da, b);
          if (!a.dependsOn(v)) {
            // (k/u)' = -k u'/u²
            return Neg(div(mul(a, db), pow(b, const Num(2))));
          }
          return div(sub(mul(da, b), mul(a, db)), pow(b, const Num(2)));
        case Op.pow:
          if (!b.dependsOn(v)) {
            // (u^n)' = n u^(n-1) u'
            return mul(mul(b, pow(a, sub(b, const Num(1)))), da);
          }
          if (!a.dependsOn(v)) {
            // (a^u)' = a^u ln(a) u'
            if (a is Sym && a.name == 'e') return mul(e, db);
            return mul(mul(e, Call('ln', [a])), db);
          }
          // (u^w)' = u^w (w' ln u + w u'/u)
          return mul(e, add(mul(db, Call('ln', [a])), div(mul(b, da), a)));
      }
    case Call(:final name, :final args):
      return _dCall(name, args, v);
    case Tuple(:final items):
      return Tuple([for (final i in items) differentiate(i, v)]);
    case ListExpr(:final items):
      return ListExpr([for (final i in items) differentiate(i, v)]);
  }
}

Expr _dCall(String name, List<Expr> args, String v) {
  if (args.length == 1) {
    final u = args[0];
    final du = differentiate(u, v);
    final g = _outer(name, u);
    if (g == null) {
      throw MathError(
        'Dérivée de $name non disponible',
        'Derivative of $name unavailable',
      );
    }
    if (du is Num && du.value == 1) return g;
    return mul(g, du);
  }
  if (name == 'root' && args.length == 2) {
    // root(n, u) = u^(1/n)
    return differentiate(pow(args[1], div(const Num(1), args[0])), v);
  }
  if (name == 'log' && args.length == 2) {
    return differentiate(div(Call('ln', [args[0]]), Call('ln', [args[1]])), v);
  }
  if (name.startsWith('log_') && args.length == 1) {
    final b = double.tryParse(name.substring(4)) ?? m.e;
    return div(differentiate(args[0], v), mul(args[0], Num(m.log(b))));
  }
  throw MathError('Dérivée de $name non disponible', 'Derivative of $name unavailable');
}

Expr _sq(Expr u) => pow(u, const Num(2));

/// g'(u) pour g = name.
Expr? _outer(String name, Expr u) {
  const one = Num(1);
  switch (name) {
    case 'sin':
      return Call('cos', [u]);
    case 'cos':
      return Neg(Call('sin', [u]));
    case 'tan':
      return add(one, _sq(Call('tan', [u])));
    case 'sec':
      return mul(Call('sec', [u]), Call('tan', [u]));
    case 'csc':
      return Neg(mul(Call('csc', [u]), Call('cot', [u])));
    case 'cot':
      return Neg(add(one, _sq(Call('cot', [u]))));
    case 'asin':
      return div(one, Call('sqrt', [sub(one, _sq(u))]));
    case 'acos':
      return Neg(div(one, Call('sqrt', [sub(one, _sq(u))])));
    case 'atan':
      return div(one, add(one, _sq(u)));
    case 'acot':
      return Neg(div(one, add(one, _sq(u))));
    case 'asec':
      return div(one, mul(Call('abs', [u]), Call('sqrt', [sub(_sq(u), one)])));
    case 'acsc':
      return Neg(div(one, mul(Call('abs', [u]), Call('sqrt', [sub(_sq(u), one)]))));
    case 'sinh':
      return Call('cosh', [u]);
    case 'cosh':
      return Call('sinh', [u]);
    case 'tanh':
      return sub(one, _sq(Call('tanh', [u])));
    case 'coth':
      return sub(one, _sq(Call('coth', [u])));
    case 'sech':
      return Neg(mul(Call('sech', [u]), Call('tanh', [u])));
    case 'csch':
      return Neg(mul(Call('csch', [u]), Call('coth', [u])));
    case 'asinh':
      return div(one, Call('sqrt', [add(_sq(u), one)]));
    case 'acosh':
      return div(one, Call('sqrt', [sub(_sq(u), one)]));
    case 'atanh':
      return div(one, sub(one, _sq(u)));
    case 'exp':
      return Call('exp', [u]);
    case 'ln':
      return div(one, u);
    case 'log':
    case 'log10':
      return div(one, mul(u, const Call('ln', [Num(10)])));
    case 'log2':
      return div(one, mul(u, const Call('ln', [Num(2)])));
    case 'sqrt':
      return div(one, mul(const Num(2), Call('sqrt', [u])));
    case 'cbrt':
      return div(one, mul(const Num(3), _sq(Call('cbrt', [u]))));
    case 'abs':
      return Call('sign', [u]);
    case 'sign':
    case 'floor':
    case 'ceil':
    case 'round':
    case 'trunc':
      return const Num(0);
    case 'frac':
      return one;
    case 'erf':
      return mul(div(const Num(2), const Call('sqrt', [Sym('pi')])),
          Call('exp', [Neg(_sq(u))]));
    case 'erfc':
      return Neg(mul(div(const Num(2), const Call('sqrt', [Sym('pi')])),
          Call('exp', [Neg(_sq(u))])));
    case 'deg':
      return div(const Sym('pi'), const Num(180));
  }
  return null;
}
