/// Modèle du grapheur : chaque ligne saisie est analysée et classée
/// (fonction, courbe verticale, polaire, paramétrique, point, courbe
/// implicite, inégalité, définition de fonction, curseur, valeur).
library;

import 'dart:math' as m;

import '../math/ast.dart';
import '../math/evaluator.dart';
import '../math/parser.dart';
import '../math/printer.dart';
import '../math/simplify.dart';

enum PlotKind {
  empty,
  functionX, // y = f(x)
  functionY, // x = g(y)
  polar, // r = f(θ)
  parametric, // (x(t), y(t))
  point, // (a, b)
  implicit, // F(x, y) = G(x, y)
  inequality, // relation stricte/large
  definition, // f(x) = … (tracée aussi si une seule variable x)
  slider, // a = 3
  value, // 2 + 3 → = 5
  error,
}

/// Couleurs façon « palette Desmos-like » mais propres à l'application.
const List<int> kCurveColors = [
  0xFFD9473A, // rouge
  0xFF2D70B3, // bleu
  0xFF388C46, // vert
  0xFF7D4BC2, // violet
  0xFFF08A24, // orange
  0xFF111111, // noir
  0xFF0FA5A5, // sarcelle
  0xFFE64980, // rose
];

class SliderSpec {
  double value;
  double min;
  double max;
  double step;
  SliderSpec(this.value, {this.min = -10, this.max = 10, this.step = 0});
}

/// Ligne du grapheur.
class GraphItem {
  final int id;
  String text;
  int color;
  bool visible;
  SliderSpec? slider;
  bool dashed;
  double tMin, tMax; // paramétrique / polaire

  // --- analyse ---
  PlotKind kind = PlotKind.empty;
  String? errorFr, errorEn;
  Expr? lhs, rhs, body;
  String relation = '='; // = < <= > >=
  String? defName;
  List<String> defParams = const [];
  Set<String> missing = const {}; // paramètres libres sans curseur
  String? valueText; // pour PlotKind.value
  List<(String, double?, double?)> restrictions = const [];

  GraphItem({
    required this.id,
    required this.text,
    required this.color,
    this.visible = true,
    this.slider,
    this.dashed = false,
    this.tMin = 0,
    this.tMax = 2 * m.pi,
  });

  bool get isPlottable =>
      visible &&
      const {
        PlotKind.functionX,
        PlotKind.functionY,
        PlotKind.polar,
        PlotKind.parametric,
        PlotKind.point,
        PlotKind.implicit,
        PlotKind.inequality,
        PlotKind.definition,
      }.contains(kind) &&
      missing.isEmpty;

  String error(bool french) => (french ? errorFr : errorEn) ?? '';

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'color': color,
        'visible': visible,
        if (slider != null)
          'slider': [slider!.value, slider!.min, slider!.max, slider!.step],
        'tMin': tMin,
        'tMax': tMax,
      };

  factory GraphItem.fromJson(Map<String, dynamic> j) {
    final s = j['slider'] as List?;
    return GraphItem(
      id: j['id'] as int,
      text: j['text'] as String,
      color: j['color'] as int,
      visible: j['visible'] as bool? ?? true,
      slider: s == null
          ? null
          : SliderSpec((s[0] as num).toDouble(),
              min: (s[1] as num).toDouble(),
              max: (s[2] as num).toDouble(),
              step: (s[3] as num).toDouble()),
      tMin: (j['tMin'] as num?)?.toDouble() ?? 0,
      tMax: (j['tMax'] as num?)?.toDouble() ?? 2 * m.pi,
    );
  }
}

const _reserved = {'x', 'y', 't', 'θ', 'r', 'pi', 'tau', 'e', 'phi', 'inf', 'i', 'ans'};

/// Découpe le texte sur la relation principale (hors parenthèses).
(String, String, String)? splitRelation(String s) {
  var depth = 0;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == '(' || c == '[' || c == '{') depth++;
    if (c == ')' || c == ']' || c == '}') depth--;
    if (depth != 0) continue;
    if (c == '<' || c == '>' || c == '≤' || c == '≥' || c == '=') {
      var op = c;
      var len = 1;
      if ((c == '<' || c == '>') && i + 1 < s.length && s[i + 1] == '=') {
        op = '$c=';
        len = 2;
      }
      if (c == '≤') op = '<=';
      if (c == '≥') op = '>=';
      return (s.substring(0, i), op, s.substring(i + len));
    }
  }
  return null;
}

/// Restrictions « {0 < x < 2} » ou « {x > 0, y < 3} » en fin de ligne.
(String, List<(String, double?, double?)>) _extractRestrictions(String s, ParseOptions opt,
    MathContext ctx) {
  final t = s.trimRight();
  if (!t.endsWith('}')) return (s, const []);
  final open = t.lastIndexOf('{');
  if (open < 0) return (s, const []);
  final inner = t.substring(open + 1, t.length - 1);
  final out = <(String, double?, double?)>[];
  for (final part in inner.split(',')) {
    // chaînes a < x < b
    final tokens = part.split(RegExp(r'(<=|>=|<|>|≤|≥)'));
    final ops = RegExp(r'(<=|>=|<|>|≤|≥)').allMatches(part).map((mm) => mm[0]!).toList();
    if (tokens.length == 3 && ops.length == 2) {
      final v = tokens[1].trim();
      final a = evaluate(parse(tokens[0], opt), ctx);
      final b = evaluate(parse(tokens[2], opt), ctx);
      final asc = ops[0].startsWith('<') || ops[0] == '≤';
      out.add((v, asc ? a : b, asc ? b : a));
    } else if (tokens.length == 2 && ops.length == 1) {
      final l = tokens[0].trim(), r = tokens[1].trim();
      final less = ops[0].startsWith('<') || ops[0] == '≤';
      if (const {'x', 'y', 't', 'θ', 'r'}.contains(l)) {
        final v = evaluate(parse(r, opt), ctx);
        out.add((l, less ? null : v, less ? v : null));
      } else {
        final v = evaluate(parse(l, opt), ctx);
        out.add((r, less ? v : null, less ? null : v));
      }
    }
  }
  return (t.substring(0, open), out);
}

/// Analyse toutes les lignes (définitions de fonctions et curseurs d'abord).
class GraphAnalysis {
  final Map<String, double> params;
  final Map<String, FunctionDef> functions;
  final bool degrees;
  GraphAnalysis(this.params, this.functions, this.degrees);

  MathContext ctx(Set<String> vars) =>
      MathContext(degrees: degrees, params: params, functions: functions, variables: vars);
}

GraphAnalysis analyzeAll(List<GraphItem> items, {bool degrees = false}) {
  final params = <String, double>{};
  final functions = <String, FunctionDef>{};

  // 1. repérer les noms de fonctions définies f(x) = …
  final userFns = <String>{};
  for (final it in items) {
    final mm = RegExp(r'^\s*([A-Za-zα-ω])\s*\(\s*([A-Za-zθ](\s*,\s*[A-Za-zθ])*)\s*\)\s*=').firstMatch(it.text);
    if (mm != null && mm[1] != 'x' && mm[1] != 'y' && mm[1] != 'r') userFns.add(mm[1]!);
  }
  final opt = ParseOptions(userFunctions: userFns);

  // 2. curseurs (a = nombre)
  for (final it in items) {
    final mm = RegExp(r'^\s*([A-Za-zα-ωΑ-Ω](?:_[A-Za-z0-9]+)?)\s*=\s*(.+)$').firstMatch(it.text);
    if (mm == null) continue;
    final name = mm[1]!;
    if (_reserved.contains(name) || userFns.contains(name)) continue;
    final e = tryParse(mm[2]!, opt);
    if (e == null) continue;
    final syms = e.symbols.where((s) => !const {'pi', 'e', 'tau', 'phi'}.contains(s));
    if (syms.isNotEmpty) continue;
    try {
      final v = evaluate(e, MathContext(degrees: degrees));
      if (!v.isFinite) continue;
      final isLiteral = e is Num || (e is Neg && e.e is Num);
      if (isLiteral) {
        it.slider ??= SliderSpec(v,
            min: v < -10 ? v * 2 : -10, max: v > 10 ? v * 2 : 10);
        it.slider!.value = v;
        if (v < it.slider!.min) it.slider!.min = v;
        if (v > it.slider!.max) it.slider!.max = v;
      } else {
        it.slider = null;
      }
      params[name] = v;
      it.kind = isLiteral ? PlotKind.slider : PlotKind.value;
      it.defName = name;
      it.valueText = isLiteral ? null : formatNumber(v);
    } catch (_) {}
  }

  // 3. définitions de fonctions
  for (final it in items) {
    final mm = RegExp(r'^\s*([A-Za-zα-ω])\s*\(\s*([A-Za-zθ](?:\s*,\s*[A-Za-zθ])*)\s*\)\s*=(.*)$')
        .firstMatch(it.text);
    if (mm == null || !userFns.contains(mm[1])) continue;
    final body = tryParse(mm[3]!, opt);
    if (body == null) continue;
    final ps = mm[2]!.split(',').map((s) => s.trim()).toList();
    functions[mm[1]!] = FunctionDef(mm[1]!, ps, body);
  }

  final analysis = GraphAnalysis(params, functions, degrees);
  for (final it in items) {
    _analyzeOne(it, analysis, opt);
  }
  return analysis;
}

void _setError(GraphItem it, MathError e) {
  it.kind = PlotKind.error;
  it.errorFr = e.fr;
  it.errorEn = e.en;
}

void _analyzeOne(GraphItem it, GraphAnalysis a, ParseOptions opt) {
  it.errorFr = null;
  it.errorEn = null;
  it.missing = const {};
  it.restrictions = const [];
  it.lhs = it.rhs = it.body = null;
  final raw = it.text.trim();
  if (raw.isEmpty) {
    it.kind = PlotKind.empty;
    return;
  }
  if (it.kind == PlotKind.slider && a.params.containsKey(it.defName)) {
    it.slider!.value = a.params[it.defName]!;
    return;
  }
  if (it.kind == PlotKind.value && a.params.containsKey(it.defName)) return;
  it.kind = PlotKind.empty;
  it.slider = null;

  try {
    final (textNoR, restr) = _extractRestrictions(raw, opt, a.ctx(const {}));
    it.restrictions = restr;
    final rel = splitRelation(textNoR);
    Set<String> free(Expr e, Set<String> vars) => e.symbols
        .where((s) =>
            !vars.contains(s) &&
            !a.params.containsKey(s) &&
            !const {'pi', 'e', 'tau', 'phi', 'inf'}.contains(s))
        .toSet();

    if (rel == null) {
      final e = parse(textNoR, opt);
      if (e is Tuple && e.items.length == 2) {
        final usesT = e.items.any((i) => i.dependsOn('t'));
        it.lhs = e;
        it.kind = usesT ? PlotKind.parametric : PlotKind.point;
        it.missing = free(e, usesT ? {'t'} : {});
        if (it.missing.isEmpty) compile(e.items[0], a.ctx({'t'}));
        return;
      }
      final syms = e.symbols;
      if (syms.contains('y') && !syms.contains('x')) {
        it.kind = PlotKind.functionY;
        it.body = e;
      } else if (syms.contains('x') || e.calls.any(a.functions.containsKey)) {
        it.kind = PlotKind.functionX;
        it.body = e;
        if (syms.contains('y')) {
          it.kind = PlotKind.implicit;
          it.lhs = e;
          it.rhs = const Num(0);
          it.relation = '=';
        }
      } else if (syms.contains('θ')) {
        it.kind = PlotKind.polar;
        it.body = e;
      } else {
        // simple valeur
        it.missing = free(e, {});
        if (it.missing.isEmpty) {
          final v = evaluate(e, a.ctx({}));
          it.kind = PlotKind.value;
          it.valueText = exactForm(v) == formatNumber(v)
              ? formatNumber(v)
              : '${exactForm(v)} ≈ ${formatNumber(v)}';
        } else {
          it.kind = PlotKind.value;
          it.valueText = null;
        }
        return;
      }
      final vars = {'x', 'y', 'θ'};
      it.missing = free(e, vars);
      if (it.missing.isEmpty) compile(e, a.ctx(vars));
      return;
    }

    final (ls, op, rs) = rel;
    // définition de fonction f(x) = …
    final defM = RegExp(r'^\s*([A-Za-zα-ω])\s*\(\s*([A-Za-zθ](?:\s*,\s*[A-Za-zθ])*)\s*\)\s*$').firstMatch(ls);
    if (op == '=' && defM != null && a.functions.containsKey(defM[1])) {
      final def = a.functions[defM[1]]!;
      it.kind = PlotKind.definition;
      it.defName = def.name;
      it.defParams = def.params;
      it.body = def.body;
      it.missing = free(def.body, def.params.toSet());
      if (def.params.length != 1 || def.params.first != 'x') {
        // f(t) … : non tracée, mais valide
        it.kind = PlotKind.value;
        it.valueText = null;
      }
      return;
    }
    final l = parse(ls, opt), r = parse(rs, opt);
    it.lhs = l;
    it.rhs = r;
    it.relation = op;
    final lName = l is Sym ? l.name : null;
    final vars = {'x', 'y', 'θ', 'r'};

    if (lName == 'y' && !r.dependsOn('y')) {
      it.kind = op == '=' ? PlotKind.functionX : PlotKind.inequality;
      it.body = r;
    } else if (lName == 'x' && !r.dependsOn('x') && op == '=') {
      it.kind = PlotKind.functionY;
      it.body = r;
    } else if (r is Sym && r.name == 'y' && !l.dependsOn('y') && op == '=') {
      it.kind = PlotKind.functionX;
      it.body = l;
    } else if (lName == 'r' && op == '=') {
      it.kind = PlotKind.polar;
      it.body = r;
    } else {
      it.kind = op == '=' ? PlotKind.implicit : PlotKind.inequality;
      if (lName == 'x' && !r.dependsOn('x') && !r.dependsOn('y')) {
        // x > 3 : inégalité verticale
        it.kind = PlotKind.inequality;
      }
    }
    it.missing = {...free(l, vars), ...free(r, vars)};
    if (it.missing.isEmpty) {
      compile(l, a.ctx(vars));
      compile(r, a.ctx(vars));
    }
  } on MathError catch (e) {
    _setError(it, e);
  } catch (e) {
    _setError(it, MathError('Expression invalide', 'Invalid expression: $e'));
  }
}

/// Fonction réelle y = f(x) compilée pour une ligne (avec restrictions).
double Function(double)? compileXFunction(GraphItem it, GraphAnalysis a) {
  Expr? body;
  if (it.kind == PlotKind.functionX || it.kind == PlotKind.inequality) body = it.body;
  if (it.kind == PlotKind.definition) body = it.body;
  if (body == null) return null;
  try {
    final f = compile(body, a.ctx({'x'}));
    final env = Env();
    final restr = it.restrictions.where((r) => r.$1 == 'x').toList();
    return (x) {
      for (final (_, lo, hi) in restr) {
        if (lo != null && x < lo) return double.nan;
        if (hi != null && x > hi) return double.nan;
      }
      env.x = x;
      return f(env);
    };
  } catch (_) {
    return null;
  }
}

/// Expression y = f(x) simplifiée (pour l'étude ou la dérivée).
Expr? xExpression(GraphItem it, GraphAnalysis a) {
  if (it.body == null) return null;
  if (it.kind == PlotKind.functionX || it.kind == PlotKind.definition) {
    // inline des fonctions utilisateur et des paramètres
    return simplify(substitute(_inline(it.body!, a), {
      for (final p in a.params.entries) p.key: Num(p.value),
    }));
  }
  return null;
}

Expr _inline(Expr e, GraphAnalysis ga, [int depth = 0]) {
  if (depth > 20) return e;
  switch (e) {
    case Call(:final name, :final args):
      final def = ga.functions[name];
      final inArgs = [for (final x in args) _inline(x, ga, depth + 1)];
      if (def != null && def.params.length == args.length) {
        return _inline(
            substitute(def.body, {for (var i = 0; i < args.length; i++) def.params[i]: inArgs[i]}),
            ga,
            depth + 1);
      }
      return Call(name, inArgs);
    case Bin(:final op, :final a, :final b):
      return Bin(op, _inline(a, ga, depth + 1), _inline(b, ga, depth + 1));
    case Neg(:final e):
      return Neg(_inline(e, ga, depth + 1));
    default:
      return e;
  }
}
