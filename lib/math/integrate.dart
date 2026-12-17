/// Intégration symbolique : linéarité, table de primitives, changement de
/// variable affine et général (u = g(x), recherche de g'), intégration par
/// parties (polynôme × trig/exp, logarithmes, fonctions réciproques),
/// fractions rationnelles (décomposition en éléments simples), linéarisation
/// sin²/cos². Chaque primitive est VÉRIFIÉE par dérivation numérique : une
/// réponse fausse n'est jamais affichée.
library;

import 'dart:math' as m;

import 'ast.dart';
import 'derivative.dart';
import 'evaluator.dart';
import 'printer.dart';
import 'simplify.dart';
import 'solver.dart';

class IntegrationResult {
  final Expr? primitive;
  final List<String> steps;
  final String method;
  const IntegrationResult(this.primitive, this.steps, this.method);
}

IntegrationResult integrateSymbolic(Expr f, {String v = 'x', bool french = true}) {
  final it = _Integrator(v, french);
  final fs = simplify(f);
  Expr? r;
  try {
    r = it.integ(fs, 0);
  } catch (_) {
    r = null;
  }
  if (r != null) {
    r = _dropPositiveAbs(simplify(r), v);
    if (!_verify(fs, r, v)) {
      it.steps.add(french
          ? 'Vérification échouée : résultat rejeté.'
          : 'Verification failed: result rejected.');
      r = null;
    }
  }
  if (r == null) {
    it.steps.add(french
        ? 'Pas de primitive élémentaire trouvée : utilisez l\'intégrale numérique.'
        : 'No elementary antiderivative found: use the numeric integral.');
  }
  final method = it.methods.isEmpty ? '' : it.methods.toSet().join(', ');
  return IntegrationResult(r, it.steps, method);
}

/// ln|u| → ln(u) quand u > 0 partout (ex. x² + 1).
Expr _dropPositiveAbs(Expr e, String v) {
  bool alwaysPositive(Expr u) {
    try {
      final f = compile(u, MathContext(variables: {v}));
      final env = Env();
      for (var x = -50.0; x <= 50; x += 0.37) {
        if (v == 'x') {
          env.x = x;
        } else {
          env.v[v] = x;
        }
        final y = f(env);
        if (!(y > 0)) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Expr walk(Expr e) => switch (e) {
        Call(name: 'abs', :final args) when args.length == 1 && alwaysPositive(args[0]) =>
          walk(args[0]),
        Call(:final name, :final args) => Call(name, [for (final a in args) walk(a)]),
        Bin(:final op, :final a, :final b) => Bin(op, walk(a), walk(b)),
        Neg(:final e) => Neg(walk(e)),
        _ => e,
      };
  return walk(e);
}

bool _verify(Expr f, Expr big, String v) {
  try {
    final ctx = MathContext(variables: {v});
    final ff = compile(f, ctx);
    final fd = compile(simplify(differentiate(big, v)), ctx);
    final env = Env();
    var checked = 0;
    for (final x in [0.37, 0.81, 1.23, 1.77, 2.31, -0.43, -1.19, 2.93, 0.11, 3.47]) {
      if (v == 'x') {
        env.x = x;
      } else {
        env.v[v] = x;
      }
      final a = ff(env), b = fd(env);
      if (!a.isFinite || !b.isFinite) continue;
      checked++;
      if ((a - b).abs() > 1e-6 * m.max(1, a.abs())) return false;
    }
    return checked >= 3;
  } catch (_) {
    return false;
  }
}

class _Integrator {
  final String v;
  final bool fr;
  final steps = <String>[];
  final methods = <String>[];
  _Integrator(this.v, this.fr);

  Sym get x => Sym(v);
  String t(String a, String b) => fr ? a : b;

  bool dep(Expr e) => e.dependsOn(v);

  Expr? integ(Expr f, int depth) {
    if (depth > 8) return null;
    f = simplify(f);
    if (!dep(f)) return mul(f, x);

    // linéarité
    if (f is Bin && (f.op == Op.add || f.op == Op.sub)) {
      if (depth == 0) {
        steps.add(t('Linéarité : on intègre terme à terme.', 'Linearity: integrate term by term.'));
        methods.add(t('linéarité', 'linearity'));
      }
      final a = integ(f.a, depth + 1), b = integ(f.b, depth + 1);
      if (a == null || b == null) return null;
      return Bin(f.op, a, b);
    }
    if (f is Neg) {
      final a = integ(f.e, depth + 1);
      return a == null ? null : Neg(a);
    }

    // constante en facteur
    final (c, g) = _splitConstant(f);
    if (c != null) {
      final r = integ(g, depth + 1);
      return r == null ? null : mul(c, r);
    }

    final direct = _table(g);
    if (direct != null) {
      if (depth == 0) methods.add(t('primitive usuelle', 'standard antiderivative'));
      return direct;
    }

    final lin = _linearSubst(g);
    if (lin != null) return lin;

    final trig = _trigPowers(g, depth);
    if (trig != null) return trig;

    final rat = _rational(g);
    if (rat != null) return rat;

    final sub = _substitution(g, depth);
    if (sub != null) return sub;

    final parts = _byParts(g, depth);
    if (parts != null) return parts;

    // développement (polynômes, produits)
    final ex = expand(g);
    if (debug(ex) != debug(g) && ex is Bin && (ex.op == Op.add || ex.op == Op.sub)) {
      return integ(ex, depth + 1);
    }
    return null;
  }

  /// f = c · g avec c indépendant de v.
  (Expr?, Expr) _splitConstant(Expr f) {
    final consts = <Expr>[];
    final rest = <Expr>[];
    final dens = <Expr>[];
    void walk(Expr e, bool inDen) {
      if (e is Bin && e.op == Op.mul) {
        walk(e.a, inDen);
        walk(e.b, inDen);
      } else if (e is Bin && e.op == Op.div) {
        walk(e.a, inDen);
        walk(e.b, !inDen);
      } else if (!dep(e)) {
        consts.add(inDen ? div(const Num(1), e) : e);
      } else if (inDen) {
        dens.add(e);
      } else {
        rest.add(e);
      }
    }

    walk(f, false);
    if (consts.isEmpty) return (null, f);
    Expr c = consts.reduce(mul);
    Expr g = rest.isEmpty ? const Num(1) : rest.reduce(mul);
    if (dens.isNotEmpty) g = div(g, dens.reduce(mul));
    c = simplify(c);
    if (isNum(c, 1)) return (null, f);
    return (c, simplify(g));
  }

  /// Primitive immédiate en x.
  Expr? _table(Expr g) {
    final xx = x;
    if (g is Sym && g.name == v) return div(pow(xx, const Num(2)), const Num(2));
    if (g is Bin && g.op == Op.pow && g.a is Sym && (g.a as Sym).name == v && !dep(g.b)) {
      final n = g.b;
      if (_isMinusOne(n)) return Call('ln', [Call('abs', [xx])]);
      final n1 = simplify(add(n, const Num(1)));
      return div(pow(xx, n1), n1);
    }
    if (g is Bin && g.op == Op.div && !dep(g.a) && g.b is Sym && (g.b as Sym).name == v) {
      return mul(g.a, Call('ln', [Call('abs', [xx])]));
    }
    // e^(−a x²) : fonction d'erreur
    if (g is Call && g.name == 'exp') {
      final c = polynomialCoefficients(g.args[0], v);
      if (c != null && c.length == 3 && c[1] == 0 && c[2] < 0) {
        final a = -c[2];
        final sa = m.sqrt(a);
        Expr r = mul(div(const Call('sqrt', [Sym('pi')]), Num(2 * sa)), Call('erf', [mul(Num(sa), xx)]));
        if (c[0] != 0) r = mul(Call('exp', [Num(c[0])]), r);
        steps.add(t('Fonction d\'erreur : ∫ e^(−t²) dt = (√π/2)·erf(t)',
            'Error function: ∫ e^(−t²) dt = (√π/2)·erf(t)'));
        return r;
      }
    }
    // a^x
    if (g is Bin && g.op == Op.pow && !dep(g.a) && g.b is Sym && (g.b as Sym).name == v) {
      return div(g, Call('ln', [g.a]));
    }
    return null;
  }

  bool _isMinusOne(Expr n) =>
      (n is Num && n.value == -1) || (n is Neg && n.e is Num && (n.e as Num).value == 1);

  /// u = a x + b : ∫ F(u) dx = (1/a) ∫ F(u) du
  Expr? _linearSubst(Expr g) {
    Expr? u;
    Expr Function(Expr u)? prim;
    if (g is Call && g.args.length == 1) {
      u = g.args[0];
      prim = _primOf(g.name);
    } else if (g is Bin && g.op == Op.pow && dep(g.a) && !dep(g.b)) {
      u = g.a;
      final n = g.b;
      prim = (u) {
        if (_isMinusOne(n)) return Call('ln', [Call('abs', [u])]);
        final n1 = simplify(add(n, const Num(1)));
        return div(pow(u, n1), n1);
      };
    } else if (g is Bin && g.op == Op.div && !dep(g.a) && dep(g.b)) {
      // k / u
      final den = g.b;
      if (den is Bin && den.op == Op.pow && !dep(den.b)) {
        final n = simplify(Neg(den.b));
        u = den.a;
        prim = (u) {
          if (_isMinusOne(n)) return mul(g.a, Call('ln', [Call('abs', [u])]));
          final n1 = simplify(add(n, const Num(1)));
          return mul(g.a, div(pow(u, n1), n1));
        };
      } else if (den is Call && den.name == 'sqrt') {
        u = den.args[0];
        prim = (u) => mul(mul(const Num(2), g.a), Call('sqrt', [u]));
      } else {
        u = den;
        prim = (u) => mul(g.a, Call('ln', [Call('abs', [u])]));
      }
    } else if (g is Bin && g.op == Op.pow && !dep(g.a) && dep(g.b)) {
      // a^u
      u = g.b;
      final base = g.a;
      prim = (u) => div(pow(base, u), Call('ln', [base]));
    }
    if (u == null || prim == null) return null;
    final du = simplify(differentiate(u, v));
    if (dep(du) || isNum(du, 0)) return null;
    final isX = u is Sym && u.name == v;
    if (!isX) {
      steps.add(t('Changement de variable affine : u = ${pretty(u)}, du = ${pretty(du)} dx',
          'Linear substitution: u = ${pretty(u)}, du = ${pretty(du)} dx'));
      methods.add(t('changement de variable', 'substitution'));
    }
    final p = prim(u);
    return isNum(du, 1) ? p : div(p, du);
  }

  /// Primitive de F(u) (en u).
  Expr Function(Expr u)? _primOf(String name) {
    switch (name) {
      case 'sin':
        return (u) => Neg(Call('cos', [u]));
      case 'cos':
        return (u) => Call('sin', [u]);
      case 'tan':
        return (u) => Neg(Call('ln', [Call('abs', [Call('cos', [u])])]));
      case 'cot':
        return (u) => Call('ln', [Call('abs', [Call('sin', [u])])]);
      case 'exp':
        return (u) => Call('exp', [u]);
      case 'sinh':
        return (u) => Call('cosh', [u]);
      case 'cosh':
        return (u) => Call('sinh', [u]);
      case 'tanh':
        return (u) => Call('ln', [Call('cosh', [u])]);
      case 'sqrt':
        return (u) => mul(div(const Num(2), const Num(3)), pow(u, div(const Num(3), const Num(2))));
      case 'cbrt':
        return (u) => mul(div(const Num(3), const Num(4)), pow(u, div(const Num(4), const Num(3))));
      case 'ln':
        return (u) => sub(mul(u, Call('ln', [u])), u);
      case 'log':
      case 'log10':
        return (u) => div(sub(mul(u, Call('ln', [u])), u), const Call('ln', [Num(10)]));
      case 'sec':
        return (u) => Call('ln', [Call('abs', [add(Call('sec', [u]), Call('tan', [u]))])]);
      case 'csc':
        return (u) => Neg(Call('ln', [Call('abs', [add(Call('csc', [u]), Call('cot', [u]))])]));
      case 'atan':
        return (u) => sub(mul(u, Call('atan', [u])), div(Call('ln', [add(pow(u, const Num(2)), const Num(1))]), const Num(2)));
      case 'asin':
        return (u) => add(mul(u, Call('asin', [u])), Call('sqrt', [sub(const Num(1), pow(u, const Num(2)))]));
      case 'acos':
        return (u) => sub(mul(u, Call('acos', [u])), Call('sqrt', [sub(const Num(1), pow(u, const Num(2)))]));
      case 'abs':
        return (u) => div(mul(u, Call('abs', [u])), const Num(2));
    }
    return null;
  }

  /// sin²(u), cos²(u), tan²(u), sin(u)cos(u) — linéarisation.
  Expr? _trigPowers(Expr g, int depth) {
    if (g is Bin && g.op == Op.pow && isNum(g.b, 2) && g.a is Call) {
      final c = g.a as Call;
      final u = c.args.first;
      Expr? lin;
      if (c.name == 'sin') {
        lin = div(sub(const Num(1), Call('cos', [mul(const Num(2), u)])), const Num(2));
      } else if (c.name == 'cos') {
        lin = div(add(const Num(1), Call('cos', [mul(const Num(2), u)])), const Num(2));
      } else if (c.name == 'tan') {
        lin = sub(pow(Call('sec', [u]), const Num(2)), const Num(1));
        // ∫ sec²(u) = tan(u)/u'
        final du = simplify(differentiate(u, v));
        if (dep(du)) return null;
        steps.add(t('tan² = 1/cos² − 1', 'tan² = sec² − 1'));
        return sub(div(Call('tan', [u]), du), x);
      } else if (c.name == 'sec') {
        final du = simplify(differentiate(u, v));
        if (dep(du)) return null;
        return div(Call('tan', [u]), du);
      }
      if (lin != null) {
        steps.add(t('Linéarisation : ${pretty(g)} = ${pretty(simplify(lin))}',
            'Power reduction: ${pretty(g)} = ${pretty(simplify(lin))}'));
        methods.add(t('linéarisation', 'power reduction'));
        return integ(lin, depth + 1);
      }
    }
    // 1/cos²(u)
    if (g is Bin && g.op == Op.div && isNum(g.a, 1) && g.b is Bin) {
      final b = g.b as Bin;
      if (b.op == Op.pow && isNum(b.b, 2) && b.a is Call && (b.a as Call).name == 'cos') {
        final u = (b.a as Call).args.first;
        final du = simplify(differentiate(u, v));
        if (dep(du)) return null;
        return div(Call('tan', [u]), du);
      }
    }
    // e^{ax} sin(bx) / cos(bx)
    if (g is Bin && g.op == Op.mul) {
      final pair = [g.a, g.b];
      for (var i = 0; i < 2; i++) {
        final e = pair[i], s = pair[1 - i];
        if (e is Call && e.name == 'exp' && s is Call && (s.name == 'sin' || s.name == 'cos')) {
          final a = simplify(differentiate(e.args.first, v));
          final b = simplify(differentiate(s.args.first, v));
          if (dep(a) || dep(b)) continue;
          if (!_isLinear(e.args.first) || !_isLinear(s.args.first)) continue;
          final den = add(pow(a, const Num(2)), pow(b, const Num(2)));
          final u = s.args.first;
          final inner = s.name == 'sin'
              ? sub(mul(a, Call('sin', [u])), mul(b, Call('cos', [u])))
              : add(mul(a, Call('cos', [u])), mul(b, Call('sin', [u])));
          steps.add(t('Double intégration par parties (forme cyclique).',
              'Integration by parts twice (cyclic form).'));
          methods.add(t('intégration par parties', 'integration by parts'));
          return div(mul(e, inner), den);
        }
      }
    }
    return null;
  }

  bool _isLinear(Expr u) {
    final d = simplify(differentiate(u, v));
    return !dep(d);
  }

  /// Fractions rationnelles P/Q.
  Expr? _rational(Expr g) {
    Expr numer, denom;
    if (g is Bin && g.op == Op.div) {
      numer = g.a;
      denom = g.b;
    } else if (g is Bin && g.op == Op.pow && (g.b is Num) && (g.b as Num).value < 0) {
      numer = const Num(1);
      denom = pow(g.a, Num(-(g.b as Num).value));
    } else {
      return null;
    }
    final p = polynomialCoefficients(numer, v);
    final q = polynomialCoefficients(denom, v);
    if (p == null || q == null || q.length < 2) return null;
    // division euclidienne
    final (quot, rem) = _polyDiv(p, q);
    Expr result = const Num(0);
    final xx = x;
    if (quot.any((c) => c != 0)) {
      for (var i = 0; i < quot.length; i++) {
        if (quot[i] == 0) continue;
        result = add(result, mul(Num(quot[i] / (i + 1)), pow(xx, Num(i + 1.0))));
      }
      steps.add(t('Division euclidienne : partie entière ${polyToString(quot, v)}',
          'Polynomial division: quotient ${polyToString(quot, v)}'));
    }
    if (rem.every((c) => c.abs() < 1e-14)) return result;
    final degQ = q.length - 1;
    if (degQ == 1) {
      // r/(ax+b)
      final r0 = rem[0];
      result = add(result, mul(Num(r0 / q[1]), Call('ln', [Call('abs', [_polyExpr(q)])])));
      return result;
    }
    if (degQ == 2) {
      final a = q[2], b = q[1], c = q[0];
      final r1 = rem.length > 1 ? rem[1] : 0.0, r0 = rem[0];
      final delta = b * b - 4 * a * c;
      // r1 x + r0 = (r1/(2a))(2ax + b) + (r0 − r1 b/(2a))
      final k1 = r1 / (2 * a);
      final k0 = r0 - r1 * b / (2 * a);
      if (k1 != 0) {
        result = add(result, mul(Num(k1), Call('ln', [Call('abs', [_polyExpr(q)])])));
      }
      if (k0.abs() > 1e-14) {
        if (delta < -1e-14) {
          final s = m.sqrt(-delta);
          // ∫ k0/(ax²+bx+c) = 2k0/√(−Δ) · atan((2ax + b)/√(−Δ))
          final sExpr = _sqrtExpr(-delta);
          result = add(
              result,
              mul(div(Num(2 * k0), sExpr),
                  Call('atan', [div(add(mul(Num(2 * a), xx), Num(b)), sExpr)])));
          if (s.isNaN) return null;
          steps.add(t('Dénominateur irréductible (Δ < 0) → arctangente.',
              'Irreducible denominator (Δ < 0) → arctangent.'));
        } else if (delta.abs() <= 1e-14) {
          final r = -b / (2 * a);
          result = add(result, Neg(div(Num(k0 / a), sub(xx, Num(r)))));
        } else {
          final s = m.sqrt(delta);
          final x1 = (-b - s) / (2 * a), x2 = (-b + s) / (2 * a);
          // k0/(a(x−x1)(x−x2)) = A/(x−x1) + B/(x−x2)
          final aa = k0 / (a * (x1 - x2)), bb = -aa;
          result = add(result, mul(Num(aa), Call('ln', [Call('abs', [sub(xx, Num(exactSnap(x1)))])])));
          result = add(result, mul(Num(bb), Call('ln', [Call('abs', [sub(xx, Num(exactSnap(x2)))])])));
          steps.add(t('Décomposition en éléments simples (racines ${exactForm(x1)} et ${exactForm(x2)}).',
              'Partial fractions (roots ${exactForm(x1)} and ${exactForm(x2)}).'));
        }
      }
      methods.add(t('fraction rationnelle', 'rational function'));
      return result;
    }
    // degré ≥ 3 : racines réelles simples seulement
    final sol = solvePolynomial(q);
    if (sol.roots.any((r) => !r.isReal || r.multiplicity > 1)) return null;
    final dq = [for (var i = 1; i < q.length; i++) q[i] * i];
    for (final r in sol.roots) {
      final xr = r.value.re;
      final pr = _horner(rem, xr), dqr = _horner(dq, xr);
      final coef = pr / dqr;
      result = add(result, mul(Num(coef), Call('ln', [Call('abs', [sub(xx, Num(exactSnap(xr)))])])));
    }
    steps.add(t('Décomposition en éléments simples (résidus).', 'Partial fractions (residues).'));
    methods.add(t('fraction rationnelle', 'rational function'));
    return result;
  }

  Expr _sqrtExpr(double v) {
    final r = v.roundToDouble();
    if ((v - r).abs() < 1e-12) {
      final s = m.sqrt(r);
      if (s == s.roundToDouble()) return Num(s);
      return simplify(Call('sqrt', [Num(r)]));
    }
    return Num(m.sqrt(v));
  }

  double _horner(List<double> c, double x) {
    var r = 0.0;
    for (var i = c.length - 1; i >= 0; i--) {
      r = r * x + c[i];
    }
    return r;
  }

  Expr _polyExpr(List<double> c) {
    Expr e = const Num(0);
    for (var i = c.length - 1; i >= 0; i--) {
      if (c[i] == 0) continue;
      e = add(e, mul(Num(c[i]), pow(x, Num(i.toDouble()))));
    }
    return simplify(e);
  }

  (List<double>, List<double>) _polyDiv(List<double> p, List<double> q) {
    final r = [...p];
    final dq = q.length - 1;
    if (p.length - 1 < dq) return ([0], r);
    final quot = List<double>.filled(p.length - dq, 0);
    for (var i = p.length - 1; i >= dq; i--) {
      final c = r[i] / q[dq];
      quot[i - dq] = c;
      for (var j = 0; j <= dq; j++) {
        r[i - dq + j] -= c * q[j];
      }
    }
    return (quot, r.sublist(0, dq));
  }

  /// Changement de variable u = g(x) : on cherche f = F(g(x))·g'(x).
  Expr? _substitution(Expr f, int depth) {
    final candidates = <Expr>[];
    void walk(Expr e) {
      switch (e) {
        case Call(:final args):
          for (final a in args) {
            if (dep(a) && a is! Sym) candidates.add(a);
            walk(a);
          }
          if (dep(e) && e.args.length == 1) candidates.add(e);
        case Bin(:final op, :final a, :final b):
          if (op == Op.pow && dep(a) && a is! Sym) candidates.add(a);
          if (op == Op.div && dep(b) && b is! Sym) candidates.add(b);
          if (op == Op.pow && dep(b)) candidates.add(b);
          walk(a);
          walk(b);
        case Neg(:final e):
          walk(e);
        default:
          break;
      }
    }

    walk(f);
    const uName = '__u';
    for (final u in candidates) {
      final du = simplify(differentiate(u, v));
      if (isNum(du, 0)) continue;
      final q = simplify(div(f, du));
      final key = debug(u);
      // remplace u par U dans q
      Expr replace(Expr e) {
        if (debug(e) == key) return const Sym(uName);
        return switch (e) {
          Neg(:final e) => Neg(replace(e)),
          Bin(:final op, :final a, :final b) => Bin(op, replace(a), replace(b)),
          Call(:final name, :final args) => Call(name, [for (final a in args) replace(a)]),
          _ => e,
        };
      }

      var qu = replace(q);
      if (qu.dependsOn(v)) {
        // essai : exprimer x en fonction de u pour u affine ? non : on teste
        // la version développée
        qu = replace(simplify(expand(q)));
        if (qu.dependsOn(v)) continue;
      }
      final inner = _Integrator(uName, fr);
      final r = inner.integ(qu, depth + 1);
      if (r == null) continue;
      steps.add(t('Changement de variable : u = ${pretty(u)}, du = ${pretty(du)} dx',
          'Substitution: u = ${pretty(u)}, du = ${pretty(du)} dx'));
      steps.add(t('On obtient ∫ ${pretty(qu).replaceAll('__u', 'u')} du',
          'We get ∫ ${pretty(qu).replaceAll('__u', 'u')} du'));
      methods.add(t('changement de variable', 'substitution'));
      return substitute(r, {uName: u});
    }
    return null;
  }

  /// Intégration par parties : ∫ u dv = uv − ∫ v du.
  Expr? _byParts(Expr f, int depth) {
    final factors = <Expr>[];
    void flat(Expr e) {
      if (e is Bin && e.op == Op.mul) {
        flat(e.a);
        flat(e.b);
      } else {
        factors.add(e);
      }
    }

    flat(f);
    bool isPolyFactor(Expr e) => polynomialCoefficients(e, v) != null && dep(e);
    bool isLogInv(Expr e) =>
        e is Call && const {'ln', 'log', 'atan', 'asin', 'acos', 'log10'}.contains(e.name);

    // LIATE : u = logarithme / réciproque, sinon polynôme
    Expr? u;
    final logs = factors.where(isLogInv).toList();
    if (logs.isNotEmpty) {
      u = logs.first;
    } else {
      final polys = factors.where(isPolyFactor).toList();
      if (polys.isNotEmpty && factors.length > 1) u = polys.first;
    }
    if (u == null) return null;
    final rest = [...factors]..remove(u);
    final dvExpr = rest.isEmpty ? const Num(1) : rest.reduce(mul);
    final vv = _Integrator(v, fr).integ(dvExpr, depth + 1);
    if (vv == null) return null;
    final du = simplify(differentiate(u, v));
    final inner = simplify(mul(vv, du));
    final rest2 = integ(inner, depth + 1);
    if (rest2 == null) return null;
    steps.add(t('Intégration par parties : u = ${pretty(u)}, dv = ${pretty(dvExpr)} dx',
        'Integration by parts: u = ${pretty(u)}, dv = ${pretty(dvExpr)} dx'));
    methods.add(t('intégration par parties', 'integration by parts'));
    return sub(mul(u, vv), rest2);
  }
}
