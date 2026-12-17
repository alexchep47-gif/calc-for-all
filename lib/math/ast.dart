/// Arbre syntaxique des expressions mathématiques de Calc For All.
///
/// Pur Dart (aucune dépendance Flutter) : testable avec `flutter test`.
library;

enum Op { add, sub, mul, div, pow }

/// Erreur mathématique bilingue, levée par le parseur et les évaluateurs.
class MathError implements Exception {
  final String fr;
  final String en;
  final int? position;
  const MathError(this.fr, this.en, [this.position]);

  String message(bool french) => french ? fr : en;

  @override
  String toString() => fr;
}

sealed class Expr {
  const Expr();

  /// Noms de symboles libres (variables) utilisés.
  Set<String> get symbols {
    final out = <String>{};
    _collect(this, out, <String>{});
    return out;
  }

  /// Noms de fonctions appelées.
  Set<String> get calls {
    final out = <String>{};
    void walk(Expr e) {
      switch (e) {
        case Call(:final name, :final args):
          out.add(name);
          args.forEach(walk);
        case Bin(:final a, :final b):
          walk(a);
          walk(b);
        case Neg(:final e):
          walk(e);
        case Tuple(:final items):
          items.forEach(walk);
        case ListExpr(:final items):
          items.forEach(walk);
        case Num() || Sym():
          break;
      }
    }

    walk(this);
    return out;
  }

  bool dependsOn(String v) => symbols.contains(v);

  @override
  String toString() => debug(this);
}

const _boundOps = {'sum', 'prod', 'int', 'diff'};

void _collect(Expr e, Set<String> out, Set<String> bound) {
  switch (e) {
    case Num():
      break;
    case Sym(:final name):
      if (!bound.contains(name)) out.add(name);
    case Neg(:final e):
      _collect(e, out, bound);
    case Bin(:final a, :final b):
      _collect(a, out, bound);
      _collect(b, out, bound);
    case Call(:final name, :final args):
      if (_boundOps.contains(name) && args.length >= 2 && args[1] is Sym) {
        final v = (args[1] as Sym).name;
        _collect(args[0], out, {...bound, v});
        for (final a in args.skip(2)) {
          _collect(a, out, bound);
        }
      } else {
        for (final a in args) {
          _collect(a, out, bound);
        }
      }
    case Tuple(:final items):
      for (final a in items) {
        _collect(a, out, bound);
      }
    case ListExpr(:final items):
      for (final a in items) {
        _collect(a, out, bound);
      }
  }
}

final class Num extends Expr {
  final double value;
  const Num(this.value);
}

final class Sym extends Expr {
  final String name;
  const Sym(this.name);
}

final class Neg extends Expr {
  final Expr e;
  const Neg(this.e);
}

final class Bin extends Expr {
  final Op op;
  final Expr a;
  final Expr b;
  const Bin(this.op, this.a, this.b);
}

final class Call extends Expr {
  final String name;
  final List<Expr> args;
  const Call(this.name, this.args);
}

/// (a, b) : point ou courbe paramétrique.
final class Tuple extends Expr {
  final List<Expr> items;
  const Tuple(this.items);
}

/// [a, b, c] : liste.
final class ListExpr extends Expr {
  final List<Expr> items;
  const ListExpr(this.items);
}

// ---------- constructeurs pratiques ----------
Expr add(Expr a, Expr b) => Bin(Op.add, a, b);
Expr sub(Expr a, Expr b) => Bin(Op.sub, a, b);
Expr mul(Expr a, Expr b) => Bin(Op.mul, a, b);
Expr div(Expr a, Expr b) => Bin(Op.div, a, b);
Expr pow(Expr a, Expr b) => Bin(Op.pow, a, b);
Expr numE(num v) => Num(v.toDouble());
Expr call(String n, Expr a) => Call(n, [a]);

bool isNum(Expr e, [double? v]) =>
    e is Num && (v == null || e.value == v);

/// Égalité structurelle.
bool same(Expr a, Expr b) => debug(a) == debug(b);

/// Représentation canonique non ambiguë (clé de hachage / tests).
String debug(Expr e) => switch (e) {
      Num(:final value) => _numKey(value),
      Sym(:final name) => name,
      Neg(:final e) => '(-${debug(e)})',
      Bin(:final op, :final a, :final b) =>
        '(${debug(a)}${const ['+', '-', '*', '/', '^'][op.index]}${debug(b)})',
      Call(:final name, :final args) =>
        '$name(${args.map(debug).join(',')})',
      Tuple(:final items) => '(${items.map(debug).join(',')})',
      ListExpr(:final items) => '[${items.map(debug).join(',')}]',
    };

String _numKey(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e15) return v.toInt().toString();
  return v.toString();
}

/// Substitue des symboles par des expressions.
Expr substitute(Expr e, Map<String, Expr> map) {
  if (map.isEmpty) return e;
  return switch (e) {
    Num() => e,
    Sym(:final name) => map[name] ?? e,
    Neg(:final e) => Neg(substitute(e, map)),
    Bin(:final op, :final a, :final b) =>
      Bin(op, substitute(a, map), substitute(b, map)),
    Call(:final name, :final args) => _substCall(name, args, map),
    Tuple(:final items) =>
      Tuple([for (final i in items) substitute(i, map)]),
    ListExpr(:final items) =>
      ListExpr([for (final i in items) substitute(i, map)]),
  };
}

Expr _substCall(String name, List<Expr> args, Map<String, Expr> map) {
  if (_boundOps.contains(name) && args.length >= 2 && args[1] is Sym) {
    final v = (args[1] as Sym).name;
    final inner = Map.of(map)..remove(v);
    return Call(name, [
      substitute(args[0], inner),
      args[1],
      for (final a in args.skip(2)) substitute(a, map),
    ]);
  }
  return Call(name, [for (final a in args) substitute(a, map)]);
}
