/// Affichage des expressions :
///  * [pretty] : notation naturelle Unicode (3x² − 2x + 1, √x, |x|, eˣ)
///  * [toTex]  : LaTeX pour le rendu typographique (flutter_math_fork)
///  * [toInput]: syntaxe ASCII relisible par le parseur.
library;

import 'dart:math' as m;

import 'ast.dart';
import 'simplify.dart' show niceRational;

int _prec(Expr e) => switch (e) {
      Bin(op: Op.add) || Bin(op: Op.sub) => 1,
      Neg() => 2,
      Bin(op: Op.mul) || Bin(op: Op.div) => 3,
      Bin(op: Op.pow) => 5,
      Num(:final value) => value < 0 ? 2 : 9,
      Call(name: 'fact') => 6,
      _ => 9,
    };

// ============================== nombres ==================================

/// Format décimal lisible : 10 chiffres significatifs, notation
/// scientifique au-delà de 1e12, ×10ⁿ pour l'affichage.
String formatNumber(double v, {int digits = 10, bool unicode = true}) {
  if (v.isNaN) return unicode ? 'indéfini' : 'NaN';
  if (v.isInfinite) return v > 0 ? '∞' : '−∞';
  if (v == 0) return '0';
  final minus = unicode ? '−' : '-';
  final a = v.abs();
  String body;
  if (a >= 1e12 || a < 1e-6) {
    final s = a.toStringAsExponential(digits - 1);
    final parts = s.split('e');
    var mant = parts[0];
    if (mant.contains('.')) {
      mant = mant.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    final ex = int.parse(parts[1]);
    body = unicode ? '$mant×10${superscript(ex.toString())}' : '${mant}E$ex';
  } else {
    final r = v.roundToDouble();
    if (r == v && a < 1e15) {
      body = a.toInt().toString();
    } else {
      body = a.toStringAsPrecision(digits);
      if (body.contains('e')) {
        body = a.toString();
      }
      if (body.contains('.')) {
        body = body.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
      }
    }
  }
  return v < 0 ? '$minus$body' : body;
}

const _sup = {
  '0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴', '5': '⁵', '6': '⁶',
  '7': '⁷', '8': '⁸', '9': '⁹', '+': '⁺', '-': '⁻', '−': '⁻', '(': '⁽',
  ')': '⁾', 'n': 'ⁿ', 'x': 'ˣ', 'i': 'ⁱ', 'y': 'ʸ', 't': 'ᵗ', 'a': 'ᵃ',
  'b': 'ᵇ', 'c': 'ᶜ', 'k': 'ᵏ', 'm': 'ᵐ', 'p': 'ᵖ', '=': '⁼',
};
const _sub = {
  '0': '₀', '1': '₁', '2': '₂', '3': '₃', '4': '₄', '5': '₅', '6': '₆',
  '7': '₇', '8': '₈', '9': '₉', '+': '₊', '-': '₋', 'n': 'ₙ', 'k': 'ₖ',
  'i': 'ᵢ', 'a': 'ₐ', 'x': 'ₓ', 'p': 'ₚ', 'm': 'ₘ', 'e': 'ₑ', 'o': 'ₒ',
};

/// Convertit en exposant Unicode, ou null si impossible.
String? trySuperscript(String s) {
  final b = StringBuffer();
  for (final c in s.split('')) {
    final r = _sup[c];
    if (r == null) return null;
    b.write(r);
  }
  return b.toString();
}

String superscript(String s) => trySuperscript(s) ?? '^($s)';

String subscript(String s) {
  final b = StringBuffer();
  for (final c in s.split('')) {
    final r = _sub[c];
    if (r == null) return '_$s';
    b.write(r);
  }
  return b.toString();
}

String symbolName(String n) {
  switch (n) {
    case 'pi':
      return 'π';
    case 'tau':
      return 'τ';
    case 'phi':
      return 'φ';
    case 'inf':
      return '∞';
  }
  final i = n.indexOf('_');
  if (i > 0) return n.substring(0, i) + subscript(n.substring(i + 1));
  return n;
}

// ============================== Unicode ==================================

String pretty(Expr e) => _P().p(e);

class _P {
  String wrap(Expr e, int minPrec) {
    final s = p(e);
    return _prec(e) < minPrec ? '($s)' : s;
  }

  String p(Expr e) {
    switch (e) {
      case Num(:final value):
        final r = niceRational(value);
        if (r != null && r.$2 != 1 && r.$2 <= 100) {
          return value < 0 ? '−${r.$1.abs()}/${r.$2}' : '${r.$1}/${r.$2}';
        }
        return formatNumber(value);
      case Sym(:final name):
        return symbolName(name);
      case Neg(:final e):
        return '−${wrap(e, 3)}';
      case Bin(:final op, :final a, :final b):
        switch (op) {
          case Op.add:
            if (b is Neg) return '${p(a)} − ${wrap(b.e, 2)}';
            if (b is Num && b.value < 0) return '${p(a)} − ${p(Num(-b.value))}';
            return '${p(a)} + ${p(b)}';
          case Op.sub:
            return '${p(a)} − ${wrap(b, 2)}';
          case Op.mul:
            return _mul(a, b);
          case Op.div:
            final na = wrap(a, 3);
            // dénominateur : parenthèses si produit ou plus faible
            final nb = _prec(b) <= 3 || (b is Num && niceRational(b.value)?.$2 != 1)
                ? '(${p(b)})'
                : p(b);
            return '$na/$nb';
          case Op.pow:
            return _pow(a, b);
        }
      case Call(:final name, :final args):
        return _call(name, args);
      case Tuple(:final items):
        return '(${items.map(p).join(', ')})';
      case ListExpr(:final items):
        return '[${items.map(p).join(', ')}]';
    }
  }

  String _mul(Expr a, Expr b) {
    final sa = wrap(a, 3);
    final sb = wrap(b, 4);
    final rightIsNum = b is Num || (b is Bin && b.op == Op.pow && b.a is Num);
    final leftNumeric = a is Num;
    if (rightIsNum || b is Neg) return '$sa × $sb';
    if (leftNumeric) {
      if (sa.contains('/')) return '($sa)$sb';
      return '$sa$sb';
    }
    if (a is Call && a.name != 'abs' && a.name != 'sqrt') return '$sa·$sb';
    if (sb.startsWith('(') || sb.startsWith('|')) return '$sa$sb';
    // x sin(x) : espace fine pour la lisibilité
    if (b is Call && b.name != 'abs' && b.name != 'sqrt') return '$sa $sb';
    return '$sa$sb';
  }

  String _pow(Expr a, Expr b) {
    var base = wrap(a, 9);
    if (a is Num && a.value >= 0 && niceRational(a.value)?.$2 == 1) base = p(a);
    // x^(1/2) → √x
    String exp = _expString(b);
    final sup = trySuperscript(exp);
    if (sup != null) return '$base$sup';
    return '$base^(${p(b)})';
  }

  String _expString(Expr b) {
    if (b is Num) {
      final r = niceRational(b.value);
      if (r != null && r.$2 == 1) return r.$1.toString().replaceAll('-', '−');
      return p(b);
    }
    if (b is Neg && b.e is Num) return '−${_expString(b.e)}';
    if (b is Sym) return symbolName(b.name);
    return p(b).replaceAll(' ', '');
  }

  String _call(String name, List<Expr> args) {
    String arg0() => args.isEmpty ? '' : p(args[0]);
    switch (name) {
      case 'sqrt':
        final a = args[0];
        return (a is Num && a.value >= 0) || a is Sym ? '√${p(a)}' : '√(${arg0()})';
      case 'cbrt':
        final a = args[0];
        return a is Num || a is Sym ? '∛${p(a)}' : '∛(${arg0()})';
      case 'root':
        if (args.length == 2) {
          final idx = trySuperscript(p(args[0])) ?? '(${p(args[0])})';
          return '$idx√(${p(args[1])})';
        }
      case 'abs':
        return '|${arg0()}|';
      case 'fact':
        return '${wrap(args[0], 9)}!';
      case 'exp':
        final s = _expString(args[0]);
        final sup = trySuperscript(s);
        return sup != null ? 'e$sup' : 'e^(${arg0()})';
      case 'deg':
        return '${wrap(args[0], 9)}°';
      case 'floor':
        return '⌊${arg0()}⌋';
      case 'ceil':
        return '⌈${arg0()}⌉';
    }
    var n = name;
    if (n.startsWith('log_')) n = 'log${subscript(n.substring(4))}';
    if (n == 'log10') n = 'log';
    if (n == 'log2') n = 'log₂';
    return '$n(${args.map(p).join(', ')})';
  }
}

// =============================== TeX =====================================

String toTex(Expr e) => _Tex().t(e);

class _Tex {
  String wrap(Expr e, int minPrec) {
    final s = t(e);
    return _prec(e) < minPrec ? r'\left(' '$s' r'\right)' : s;
  }

  String num(double v) {
    final r = niceRational(v);
    if (r != null && r.$2 != 1 && r.$2 <= 100) {
      final f = '\\frac{${r.$1.abs()}}{${r.$2}}';
      return v < 0 ? '-$f' : f;
    }
    final s = formatNumber(v, unicode: false);
    final mm = RegExp(r'^(-?[\d.]+)E(-?\d+)$').firstMatch(s);
    if (mm != null) return '${mm[1]}\\times10^{${mm[2]}}';
    return s;
  }

  String sym(String n) {
    const greek = {
      'pi': r'\pi', 'tau': r'\tau', 'phi': r'\varphi', 'inf': r'\infty',
      'θ': r'\theta', 'α': r'\alpha', 'β': r'\beta', 'λ': r'\lambda',
      'μ': r'\mu', 'σ': r'\sigma', 'ρ': r'\rho', 'ω': r'\omega',
      'δ': r'\delta', 'ε': r'\varepsilon',
    };
    final i = n.indexOf('_');
    if (i > 0) return '${sym(n.substring(0, i))}_{${n.substring(i + 1)}}';
    if (n == 'ans') return r'\mathrm{Ans}';
    return greek[n] ?? n;
  }

  String t(Expr e) {
    switch (e) {
      case Num(:final value):
        return num(value);
      case Sym(:final name):
        return sym(name);
      case Neg(:final e):
        return '-${wrap(e, 3)}';
      case Bin(:final op, :final a, :final b):
        switch (op) {
          case Op.add:
            if (b is Neg) return '${t(a)}-${wrap(b.e, 2)}';
            return '${t(a)}+${t(b)}';
          case Op.sub:
            return '${t(a)}-${wrap(b, 2)}';
          case Op.mul:
            final sa = wrap(a, 3), sb = wrap(b, 4);
            if (b is Num || b is Neg || (b is Bin && b.op == Op.pow && b.a is Num)) {
              return '$sa\\times $sb';
            }
            if (a is Num) return '$sa $sb';
            return '$sa\\,$sb';
          case Op.div:
            return '\\frac{${t(a)}}{${t(b)}}';
          case Op.pow:
            final base = (_prec(a) >= 9 && !(a is Num && a.value < 0))
                ? t(a)
                : r'\left(' '${t(a)}' r'\right)';
            return '{$base}^{${t(b)}}';
        }
      case Call(:final name, :final args):
        return _call(name, args);
      case Tuple(:final items):
        return r'\left(' '${items.map(t).join(',\\ ')}' r'\right)';
      case ListExpr(:final items):
        return r'\left[' '${items.map(t).join(',\\ ')}' r'\right]';
    }
  }

  String _call(String name, List<Expr> args) {
    String a0() => t(args[0]);
    String paren(String s) => r'\left(' '$s' r'\right)';
    const ops = {
      'sin', 'cos', 'tan', 'sec', 'csc', 'cot', 'sinh', 'cosh', 'tanh', 'coth',
      'exp', 'ln', 'log', 'arg', 'gcd', 'min', 'max', 'det',
    };
    switch (name) {
      case 'sqrt':
        return '\\sqrt{${a0()}}';
      case 'cbrt':
        return '\\sqrt[3]{${a0()}}';
      case 'root':
        if (args.length == 2) return '\\sqrt[${t(args[0])}]{${t(args[1])}}';
      case 'abs':
        return r'\left|' '${a0()}' r'\right|';
      case 'fact':
        return '${wrap(args[0], 9)}!';
      case 'exp':
        return 'e^{${a0()}}';
      case 'floor':
        return r'\left\lfloor ' '${a0()}' r'\right\rfloor';
      case 'ceil':
        return r'\left\lceil ' '${a0()}' r'\right\rceil';
      case 'deg':
        return '${wrap(args[0], 9)}^{\\circ}';
      case 'asin':
      case 'acos':
      case 'atan':
        return '\\arc${name.substring(1)}${paren(a0())}';
      case 'nCr':
        if (args.length == 2) return '\\binom{${t(args[0])}}{${t(args[1])}}';
      case 'sum':
      case 'prod':
        if (args.length == 4) {
          final op = name == 'sum' ? r'\sum' : r'\prod';
          return '${op}_{${t(args[1])}=${t(args[2])}}^{${t(args[3])}}${wrap(args[0], 3)}';
        }
      case 'int':
        if (args.length == 4) {
          return '\\int_{${t(args[2])}}^{${t(args[3])}}${t(args[0])}\\,d${t(args[1])}';
        }
      case 'log10':
        return '\\log${paren(a0())}';
      case 'log2':
        return '\\log_{2}${paren(a0())}';
    }
    if (name.startsWith('log_')) {
      return '\\log_{${name.substring(4)}}${paren(args.map(t).join(','))}';
    }
    final body = paren(args.map(t).join(',\\,'));
    if (ops.contains(name)) return '\\$name$body';
    final base = name.replaceAll("'", "'");
    return '\\operatorname{${base.replaceAll("'", '')}}${"'" * (name.length - name.replaceAll("'", '').length)}$body';
  }
}

// ============================= ASCII =====================================

/// Syntaxe relisible par le parseur (explicite, sans ambiguïté).
String toInput(Expr e) {
  String w(Expr e, int minPrec) {
    final s = toInput(e);
    return _prec(e) < minPrec ? '($s)' : s;
  }

  switch (e) {
    case Num(:final value):
      final r = niceRational(value);
      if (r != null && r.$2 != 1) return '(${r.$1}/${r.$2})';
      if (value < 0) return '(${_numIn(value)})';
      return _numIn(value);
    case Sym(:final name):
      return name;
    case Neg(:final e):
      return '-${w(e, 3)}';
    case Bin(:final op, :final a, :final b):
      return switch (op) {
        Op.add => '${toInput(a)}+${toInput(b)}',
        Op.sub => '${toInput(a)}-${w(b, 2)}',
        Op.mul => '${w(a, 3)}*${w(b, 4)}',
        Op.div => '${w(a, 3)}/${w(b, 4)}',
        Op.pow => '${w(a, 9)}^${w(b, 9)}',
      };
    case Call(:final name, :final args):
      return '$name(${args.map(toInput).join(',')})';
    case Tuple(:final items):
      return '(${items.map(toInput).join(',')})';
    case ListExpr(:final items):
      return '[${items.map(toInput).join(',')}]';
  }
}

String _numIn(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e15) return v.toInt().toString();
  final s = v.toString();
  return s.replaceAll('e', 'E');
}

/// Affiche un réel de façon « exacte » si possible : 3/4, 2√3, π/6,
/// √2/2, 3π/4… sinon décimal.
String exactForm(double v) {
  if (!v.isFinite) return formatNumber(v);
  final r = niceRational(v);
  if (r != null) return r.$2 == 1 ? formatNumber(v) : _frac(r.$1, r.$2, '');
  // multiples rationnels de π
  final rp = niceRational(v / m.pi);
  if (rp != null && rp.$2 <= 24 && rp.$1.abs() <= 1000) return _frac(rp.$1, rp.$2, 'π');
  // a√b / c
  for (final b in [2, 3, 5, 6, 7, 10, 11, 13, 14, 15, 17, 19, 21, 22, 23, 26, 29, 30]) {
    final rr = niceRational(v / m.sqrt(b));
    if (rr != null && rr.$2 <= 50 && rr.$1.abs() <= 1000) {
      return _frac(rr.$1, rr.$2, '√$b');
    }
  }
  // (a + b√c)/d
  for (final c in [2, 3, 5]) {
    for (var d = 1; d <= 12; d++) {
      for (var b = -12; b <= 12; b++) {
        if (b == 0) continue;
        final a = v * d - b * m.sqrt(c);
        final ar = a.roundToDouble();
        if ((a - ar).abs() < 1e-9 && ar.abs() <= 100) {
          final ai = ar.toInt();
          final bs = b.abs() == 1 ? '√$c' : '${b.abs()}√$c';
          final num = ai == 0
              ? (b < 0 ? '−$bs' : bs)
              : '$ai ${b < 0 ? '−' : '+'} $bs';
          if (d == 1) return num.replaceAll('-', '−');
          return '(${num.replaceAll('-', '−')})/$d';
        }
      }
    }
  }
  // ln
  return formatNumber(v);
}

String _frac(int p, int q, String unit) {
  final sign = p < 0 ? '−' : '';
  final a = p.abs();
  final numer = unit.isEmpty ? '$a' : (a == 1 ? unit : '$a$unit');
  return q == 1 ? '$sign$numer' : '$sign$numer/$q';
}
