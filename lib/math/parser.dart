/// Parseur d'expressions : priorités correctes, multiplication implicite,
/// fonctions sans parenthèses (sin 2x), valeur absolue |x|, factorielle,
/// pourcentage, degrés, indices (a_1, log_2), puissances de fonctions
/// (sin²x, sin^2(x), sin^-1(x)), listes et couples.
///
/// Priorités (de la plus faible à la plus forte) :
///   + −  <  × ÷  <  − unaire  <  produit implicite  <  ^ (associatif à droite)
///   <  postfixes (! % °)
/// Le produit implicite lie plus fort que la division (1/2x = 1/(2x)),
/// comme sur les calculatrices de lycée.
library;

import 'ast.dart';

enum _T { num, id, op, lp, rp, lb, rb, comma, bar, end }

class _Tok {
  final _T t;
  final String s;
  final int pos;
  const _Tok(this.t, this.s, this.pos);
  @override
  String toString() => s;
}

/// Fonctions reconnues (nom canonique).
const Set<String> kFunctions = {
  'sin', 'cos', 'tan', 'sec', 'csc', 'cot',
  'asin', 'acos', 'atan', 'asec', 'acsc', 'acot', 'atan2',
  'sinh', 'cosh', 'tanh', 'asinh', 'acosh', 'atanh', 'coth', 'sech', 'csch',
  'exp', 'ln', 'log', 'log2', 'log10',
  'sqrt', 'cbrt', 'root', 'abs', 'sign', 'floor', 'ceil', 'round', 'trunc',
  'frac', 'mod', 'gcd', 'lcm', 'min', 'max', 'hypot',
  'fact', 'gamma', 'beta', 'erf', 'erfc', 'nCr', 'nPr',
  're', 'im', 'arg', 'conj',
  'mean', 'median', 'stdev', 'stdevp', 'var', 'varp', 'total', 'count',
  'sum', 'prod', 'int', 'diff', 'rand', 'randint',
  'normalpdf', 'normalcdf', 'binompdf', 'binomcdf', 'poissonpdf', 'poissoncdf',
  'isprime', 'deg', 'rad',
};

/// Alias → nom canonique.
const Map<String, String> kAliases = {
  'arcsin': 'asin', 'arccos': 'acos', 'arctan': 'atan', 'arccot': 'acot',
  'arcsec': 'asec', 'arccsc': 'acsc', 'arcotan': 'acot',
  'sh': 'sinh', 'ch': 'cosh', 'th': 'tanh',
  'argsh': 'asinh', 'argch': 'acosh', 'argth': 'atanh',
  'arsinh': 'asinh', 'arcosh': 'acosh', 'artanh': 'atanh',
  'arcsinh': 'asinh', 'arccosh': 'acosh', 'arctanh': 'atanh',
  'cotan': 'cot', 'tg': 'tan', 'cosec': 'csc',
  'sgn': 'sign', 'signum': 'sign', 'factorial': 'fact',
  'binom': 'nCr', 'ncr': 'nCr', 'npr': 'nPr', 'comb': 'nCr', 'perm': 'nPr',
  'pgcd': 'gcd', 'ppcm': 'lcm', 'moyenne': 'mean', 'mediane': 'median',
  'ent': 'floor', 'partent': 'floor',
  'integral': 'int', 'integrale': 'int', 'somme': 'sum', 'produit': 'prod',
  'derivee': 'diff', 'nthroot': 'root', 'racine': 'sqrt',
  'ceiling': 'ceil', 'std': 'stdev', 'variance': 'var',
};

/// Constantes multi-lettres et lettres grecques reconnues.
const Map<String, String> kNamedSymbols = {
  'pi': 'pi', 'π': 'pi', 'Π': 'pi',
  'tau': 'tau', 'τ': 'tau',
  'phi': 'phi', 'φ': 'phi', 'ϕ': 'phi',
  'inf': 'inf', 'infinity': 'inf', '∞': 'inf',
  'theta': 'θ', 'θ': 'θ',
  'alpha': 'α', 'beta': 'β', 'lambda': 'λ', 'mu': 'μ', 'sigma': 'σ',
  'rho': 'ρ', 'omega': 'ω', 'delta': 'δ', 'epsilon': 'ε',
  'ans': 'ans', 'Ans': 'ans', 'ANS': 'ans',
};

/// Constantes mathématiques (évaluées comme des nombres).
const Set<String> kConstants = {'pi', 'tau', 'phi', 'e', 'inf', 'i'};

class ParseOptions {
  /// Noms de fonctions définies par l'utilisateur (f, g, h…).
  final Set<String> userFunctions;

  /// Noms multi-lettres de variables autorisés (rares).
  final Set<String> extraNames;

  const ParseOptions({this.userFunctions = const {}, this.extraNames = const {}});
}

/// Analyse [input] et renvoie l'arbre.
Expr parse(String input, [ParseOptions options = const ParseOptions()]) {
  final tokens = _Lexer(input, options).run();
  final p = _Parser(tokens, options);
  final e = p.parseTop();
  if (p.peek.t != _T.end) {
    throw MathError(
      'Symbole inattendu « ${p.peek.s} »',
      'Unexpected symbol "${p.peek.s}"',
      p.peek.pos,
    );
  }
  return e;
}

/// Version tolérante : renvoie null si l'expression est invalide.
Expr? tryParse(String input, [ParseOptions options = const ParseOptions()]) {
  try {
    return parse(input, options);
  } on MathError {
    return null;
  }
}

/// Normalisation des caractères (claviers, copier-coller, OCR).
String normalizeInput(String s) {
  const map = {
    '×': '*', '·': '*', '⋅': '*', '∙': '*', '÷': '/', '∕': '/',
    '−': '-', '–': '-', '—': '-', '＋': '+',
    '√': 'sqrt', '∛': 'cbrt', '½': '(1/2)', '¼': '(1/4)', '¾': '(3/4)',
    '\u00A0': ' ', '′': "'", '’': "'", '≤': '<=', '≥': '>=', '≠': '!=',
    '［': '[', '］': ']', '（': '(', '）': ')',
  };
  final b = StringBuffer();
  var i = 0;
  while (i < s.length) {
    // suite d'exposants : x¹² → x^(12), eˣ⁺¹ → e^(x+1)
    if (_sup.containsKey(s[i])) {
      final run = StringBuffer();
      while (i < s.length && _sup.containsKey(s[i])) {
        run.write(_sup[s[i]]);
        i++;
      }
      final r = run.toString();
      b.write(r.length == 1 ? '^$r' : '^($r)');
      continue;
    }
    final c = s[i];
    b.write(map[c] ?? c);
    i++;
  }
  return _decimalComma(b.toString());
}

const _sup = {
  '⁰': '0', '¹': '1', '²': '2', '³': '3', '⁴': '4', '⁵': '5', '⁶': '6', '⁷': '7', '⁸': '8', '⁹': '9',
  '⁺': '+', '⁻': '-', '⁽': '(', '⁾': ')', 'ˣ': 'x', 'ʸ': 'y', 'ⁿ': 'n', 'ᵗ': 't', 'ᵏ': 'k',
};

/// Virgule décimale française : « 2,5 » → « 2.5 », seulement hors parenthèses
/// et crochets (où la virgule sépare des arguments, des coordonnées ou des listes).
String _decimalComma(String s) {
  if (!s.contains(',')) return s;
  final b = StringBuffer();
  var depth = 0;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == '(' || c == '[' || c == '{') depth++;
    if (c == ')' || c == ']' || c == '}') depth--;
    if (c == ',' && depth == 0 && i > 0 && i + 1 < s.length &&
        _isDigit(s.codeUnitAt(i - 1)) && _isDigit(s.codeUnitAt(i + 1))) {
      b.write('.');
    } else {
      b.write(c);
    }
  }
  return b.toString();
}

bool _isDigit(int u) => u >= 48 && u <= 57;

final _letter = RegExp(r'\p{L}', unicode: true);
final _digit = RegExp(r'[0-9]');

class _Lexer {
  final String src;
  final ParseOptions opt;
  _Lexer(String input, this.opt) : src = normalizeInput(input);

  List<_Tok> run() {
    final out = <_Tok>[];
    var i = 0;
    while (i < src.length) {
      final c = src[i];
      if (c == ' ' || c == '\t' || c == '\n') {
        i++;
        continue;
      }
      if (_digit.hasMatch(c) ||
          (c == '.' && i + 1 < src.length && _digit.hasMatch(src[i + 1]))) {
        final start = i;
        while (i < src.length && _digit.hasMatch(src[i])) {
          i++;
        }
        if (i < src.length && src[i] == '.') {
          i++;
          while (i < src.length && _digit.hasMatch(src[i])) {
            i++;
          }
        }
        // Notation scientifique 1.2E-5 (E majuscule seulement : e = constante)
        if (i + 1 < src.length &&
            src[i] == 'E' &&
            (_digit.hasMatch(src[i + 1]) ||
                ((src[i + 1] == '-' || src[i + 1] == '+') &&
                    i + 2 < src.length &&
                    _digit.hasMatch(src[i + 2])))) {
          i += 2;
          while (i < src.length && _digit.hasMatch(src[i])) {
            i++;
          }
        }
        out.add(_Tok(_T.num, src.substring(start, i), start));
        continue;
      }
      if (_letter.hasMatch(c)) {
        final start = i;
        while (i < src.length && _letter.hasMatch(src[i])) {
          i++;
        }
        var word = src.substring(start, i);
        // Indice : a_1, x_n, log_2
        String? subscript;
        if (i + 1 < src.length && src[i] == '_') {
          var j = i + 1;
          if (src[j] == '{') {
            final close = src.indexOf('}', j);
            if (close > j) {
              subscript = src.substring(j + 1, close);
              j = close + 1;
            }
          } else {
            final s0 = j;
            while (j < src.length &&
                (_digit.hasMatch(src[j]) || _letter.hasMatch(src[j]))) {
              j++;
            }
            if (j > s0) subscript = src.substring(s0, j);
          }
          if (subscript != null) i = j;
        }
        _splitWord(word, subscript, start, out);
        continue;
      }
      const singles = {
        '+': _T.op, '-': _T.op, '*': _T.op, '/': _T.op, '^': _T.op,
        '!': _T.op, '%': _T.op, '°': _T.op, "'": _T.op,
        '(': _T.lp, ')': _T.rp, '[': _T.lb, ']': _T.rb, '{': _T.lp, '}': _T.rp,
        ',': _T.comma, ';': _T.comma, '|': _T.bar,
      };
      final t = singles[c];
      if (t != null) {
        // ** = ^
        if (c == '*' && i + 1 < src.length && src[i + 1] == '*') {
          out.add(_Tok(_T.op, '^', i));
          i += 2;
          continue;
        }
        out.add(_Tok(t, c, i));
        i++;
        continue;
      }
      throw MathError('Caractère non reconnu « $c »', 'Unknown character "$c"', i);
    }
    out.add(_Tok(_T.end, '', src.length));
    return out;
  }

  /// Découpe un mot de lettres : « sinx » → sin x, « xy » → x y,
  /// « pix » → pi x. Plus longue correspondance d'abord.
  void _splitWord(String word, String? subscript, int pos, List<_Tok> out) {
    var i = 0;
    while (i < word.length) {
      String? match;
      String? kind;
      // plus longue correspondance
      for (var len = word.length - i; len >= 2; len--) {
        final w = word.substring(i, i + len);
        if (kFunctions.contains(w) ||
            kAliases.containsKey(w) ||
            opt.userFunctions.contains(w)) {
          match = w;
          kind = 'f';
          break;
        }
        if (kNamedSymbols.containsKey(w) || opt.extraNames.contains(w)) {
          match = w;
          kind = 's';
          break;
        }
      }
      if (match == null) {
        final ch = word[i];
        if (opt.userFunctions.contains(ch)) {
          match = ch;
          kind = 'f';
        } else {
          match = ch;
          kind = 's';
        }
      }
      i += match.length;
      final last = i >= word.length;
      if (kind == 'f') {
        var name = kAliases[match] ?? match;
        if (last && subscript != null && name == 'log') {
          name = 'log_$subscript';
          subscript = null;
        }
        out.add(_Tok(_T.id, 'f:$name', pos));
      } else {
        var name = kNamedSymbols[match] ?? match;
        if (last && subscript != null) {
          name = '${name}_$subscript';
          subscript = null;
        }
        out.add(_Tok(_T.id, 's:$name', pos));
      }
    }
  }
}

class _Parser {
  final List<_Tok> toks;
  final ParseOptions opt;
  int k = 0;
  int absDepth = 0;
  _Parser(this.toks, this.opt);

  _Tok get peek => toks[k];
  _Tok next() => toks[k++];
  bool isOp(String s) => peek.t == _T.op && peek.s == s;

  void expect(_T t, String what) {
    if (peek.t != t) {
      throw MathError(
        '« $what » attendu',
        '"$what" expected',
        peek.pos,
      );
    }
    k++;
  }

  /// Niveau haut : couples (a, b) acceptés sans parenthèses ? Non :
  /// seulement dans des parenthèses. Ici une expression simple.
  Expr parseTop() {
    if (peek.t == _T.end) {
      throw const MathError('Expression vide', 'Empty expression');
    }
    return additive();
  }

  Expr additive() {
    var e = multiplicative();
    while (peek.t == _T.op && (peek.s == '+' || peek.s == '-')) {
      final op = next().s;
      final r = multiplicative();
      e = Bin(op == '+' ? Op.add : Op.sub, e, r);
    }
    return e;
  }

  Expr multiplicative() {
    var e = unary();
    while (peek.t == _T.op && (peek.s == '*' || peek.s == '/')) {
      final op = next().s;
      final r = unary();
      e = Bin(op == '*' ? Op.mul : Op.div, e, r);
    }
    return e;
  }

  Expr unary() {
    if (isOp('-')) {
      next();
      return Neg(unary());
    }
    if (isOp('+')) {
      next();
      return unary();
    }
    return implicit();
  }

  bool get startsAtom {
    switch (peek.t) {
      case _T.num:
      case _T.id:
      case _T.lp:
      case _T.lb:
        return true;
      case _T.bar:
        return absDepth == 0;
      default:
        return false;
    }
  }

  Expr implicit() {
    var e = power();
    while (startsAtom) {
      e = Bin(Op.mul, e, power());
    }
    return e;
  }

  Expr power() {
    final base = postfix();
    if (isOp('^')) {
      next();
      // exposant : unaire autorisé (2^-3), associatif à droite
      final exp = _exponent();
      return Bin(Op.pow, base, exp);
    }
    return base;
  }

  Expr _exponent() {
    if (isOp('-')) {
      next();
      return Neg(_exponent());
    }
    if (isOp('+')) {
      next();
      return _exponent();
    }
    return power();
  }

  Expr postfix() {
    var e = atom();
    while (peek.t == _T.op) {
      if (peek.s == '!') {
        next();
        e = Call('fact', [e]);
      } else if (peek.s == '%') {
        next();
        e = Bin(Op.div, e, const Num(100));
      } else if (peek.s == '°') {
        next();
        e = Call('deg', [e]);
      } else {
        break;
      }
    }
    return e;
  }

  Expr atom() {
    final t = peek;
    switch (t.t) {
      case _T.num:
        next();
        final v = double.tryParse(t.s.replaceAll('E', 'e'));
        if (v == null) {
          throw MathError('Nombre invalide « ${t.s} »', 'Invalid number "${t.s}"', t.pos);
        }
        return Num(v);
      case _T.lp:
        next();
        final items = <Expr>[additive()];
        while (peek.t == _T.comma) {
          next();
          items.add(additive());
        }
        expect(_T.rp, ')');
        return items.length == 1 ? items.first : Tuple(items);
      case _T.lb:
        next();
        final items = <Expr>[];
        if (peek.t != _T.rb) {
          items.add(additive());
          while (peek.t == _T.comma) {
            next();
            items.add(additive());
          }
        }
        expect(_T.rb, ']');
        return ListExpr(items);
      case _T.bar:
        next();
        absDepth++;
        final inner = additive();
        absDepth--;
        expect(_T.bar, '|');
        return Call('abs', [inner]);
      case _T.id:
        next();
        if (t.s.startsWith('s:')) return Sym(t.s.substring(2));
        return _function(t.s.substring(2), t);
      default:
        throw MathError(
          t.t == _T.end ? 'Expression incomplète' : 'Symbole inattendu « ${t.s} »',
          t.t == _T.end ? 'Incomplete expression' : 'Unexpected symbol "${t.s}"',
          t.pos,
        );
    }
  }

  Expr _function(String name, _Tok t) {
    // dérivées de fonctions utilisateur : f'(x), f''(x)
    var primes = 0;
    while (isOp("'")) {
      next();
      primes++;
    }
    // puissance de fonction : sin^2(x), sin²x, sin^-1(x)
    Expr? fnPower;
    if (isOp('^')) {
      next();
      fnPower = _exponent();
    }
    List<Expr> args;
    if (peek.t == _T.lp) {
      next();
      args = <Expr>[];
      if (peek.t != _T.rp) {
        args.add(additive());
        while (peek.t == _T.comma) {
          next();
          args.add(additive());
        }
      }
      expect(_T.rp, ')');
    } else if (name == 'rand') {
      args = const [];
    } else {
      // fonction sans parenthèses : sin 2x, ln x, √x
      if (!startsAtom && !isOp('-')) {
        throw MathError(
          'Argument attendu après $name',
          'Argument expected after $name',
          peek.pos,
        );
      }
      args = [_bareArgument()];
    }
    final fullName = name + "'" * primes;
    if (fnPower != null) {
      // sin^-1(x) = arcsin(x)
      if (fnPower is Neg && fnPower.e is Num && (fnPower.e as Num).value == 1) {
        const inv = {
          'sin': 'asin', 'cos': 'acos', 'tan': 'atan', 'sinh': 'asinh',
          'cosh': 'acosh', 'tanh': 'atanh', 'cot': 'acot', 'sec': 'asec',
          'csc': 'acsc',
        };
        final i = inv[name];
        if (i != null) return Call(i, args);
      }
      return Bin(Op.pow, Call(fullName, args), fnPower);
    }
    return Call(fullName, args);
  }

  /// Argument d'une fonction sans parenthèses : produit implicite de
  /// puissances, qui s'arrête devant une autre fonction (sin x cos x).
  Expr _bareArgument() {
    if (isOp('-')) {
      next();
      return Neg(_bareArgument());
    }
    var e = power();
    while (startsAtom && !(peek.t == _T.id && peek.s.startsWith('f:'))) {
      e = Bin(Op.mul, e, power());
    }
    return e;
  }
}
