/// Moteur de la calculatrice : évaluation exacte (fractions), formes
/// remarquables (π, √), décimal, complexe et calcul littéral.
library;

import '../../math/ast.dart';
import '../../math/complex.dart';
import '../../math/evaluator.dart';
import '../../math/exact.dart';
import '../../math/parser.dart';
import '../../math/printer.dart';
import '../../math/simplify.dart';
import '../../math/solver.dart' show formatComplex, formatComplexExact;

class CalcResult {
  final String? exact; // 7/12, 2√3, π/4…
  final String? decimal; // 0.5833333333
  final String? periodic; // 0.58(3)
  final String? mixed; // 1 1/2
  final String? symbolic; // x² + 2x + 1 (calcul littéral)
  final String? tex; // rendu de l'entrée
  final String? resultTex;
  final double? value;
  final Complex? complex;
  final MathError? error;
  final String? assigned; // nom de la variable affectée

  const CalcResult({
    this.exact,
    this.decimal,
    this.periodic,
    this.mixed,
    this.symbolic,
    this.tex,
    this.resultTex,
    this.value,
    this.complex,
    this.error,
    this.assigned,
  });

  bool get ok => error == null && (decimal != null || symbolic != null || complex != null);

  /// Texte principal à afficher / copier.
  String main(bool preferExact) {
    if (symbolic != null) return symbolic!;
    if (preferExact && exact != null) return exact!;
    return decimal ?? exact ?? '';
  }
}

class CalcEngine {
  final Map<String, double> vars = {};
  double? ans;

  CalcResult run(String input, {bool degrees = false, int digits = 10}) {
    var text = input.trim();
    if (text.isEmpty) return const CalcResult();
    String? assign;
    // affectation « a = 3 » (mémoire)
    final mm = RegExp(r'^([A-Za-zα-ωΑ-Ω](?:_[A-Za-z0-9]+)?)\s*(?:=|:=|→)\s*(.+)$').firstMatch(text);
    if (mm != null && !const {'x', 'y', 'e', 'i', 'pi', 'π'}.contains(mm[1])) {
      assign = mm[1];
      text = mm[2]!;
    }
    try {
      final e = parse(text);
      final params = {...vars, 'ans': ?ans};
      final ctx = MathContext(degrees: degrees, params: params, variables: const {});
      final tex = toTex(e);
      final free = e.symbols.where((s) => !params.containsKey(s) && !const {'pi', 'e', 'tau', 'phi', 'inf', 'i'}.contains(s)).toSet();

      // calcul littéral : variables libres → simplification / développement
      if (free.isNotEmpty) {
        final sub = substitute(e, {for (final p in params.entries) p.key: Num(p.value)});
        final s = simplify(sub);
        final ex = expand(sub);
        final best = pretty(ex).length <= pretty(s).length + 6 ? ex : s;
        return CalcResult(tex: tex, symbolic: pretty(best), resultTex: toTex(best));
      }

      // complexe
      if (e.symbols.contains('i')) {
        final z = evaluateComplex(e, ctx).cleaned(1e-13);
        if (!z.isFinite) throw const MathError('Résultat indéfini', 'Undefined result');
        if (z.isReal) {
          return _real(z.re, tex, e, params, degrees, digits, assign);
        }
        if (assign != null) {
          throw const MathError('Seules les valeurs réelles peuvent être mémorisées', 'Only real values can be stored');
        }
        return CalcResult(
          tex: tex,
          complex: z,
          exact: formatComplexExact(z),
          decimal: formatComplex(z, digits: digits),
        );
      }
      final v = evaluate(e, ctx);
      return _real(v, tex, e, params, degrees, digits, assign);
    } on MathError catch (err) {
      return CalcResult(error: err);
    } catch (err) {
      return const CalcResult(error: MathError('Expression invalide', 'Invalid expression'));
    }
  }

  CalcResult _real(double v, String tex, Expr e, Map<String, double> params, bool degrees, int digits,
      String? assign) {
    if (v.isNaN) {
      throw const MathError(
          'Résultat non défini dans ℝ (ex. racine d\'un négatif, log d\'un négatif, 0/0)',
          'Undefined in ℝ (e.g. root or log of a negative, 0/0)');
    }
    if (assign != null) vars[assign] = v;
    final dec = formatNumber(v, digits: digits);
    // fraction exacte si l'expression est rationnelle
    Rational? r;
    if (!degrees || !e.calls.any((c) => const {'sin', 'cos', 'tan'}.contains(c))) {
      r = evaluateExact(e, {for (final p in params.entries) p.key: ?rationalFromDouble(p.value)});
    }
    String? exact, periodic, mixed;
    if (r != null) {
      if (!r.isInteger) {
        exact = formatRational(r);
        periodic = decimalExpansion(r);
        if (r.abs() > Rational.one) mixed = formatRational(r, mixed: true);
      } else {
        exact = formatRational(r);
      }
    } else if (v.isFinite) {
      final ex = exactForm(v);
      if (ex != formatNumber(v)) exact = ex;
    }
    return CalcResult(
      tex: tex,
      value: v,
      exact: exact,
      decimal: dec,
      periodic: periodic != null && periodic != dec ? periodic : null,
      mixed: mixed,
      assigned: assign,
    );
  }
}
