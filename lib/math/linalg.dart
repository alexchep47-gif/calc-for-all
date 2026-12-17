/// Algèbre linéaire exacte (fractions) + valeurs propres numériques
/// (décomposition de la bibliothèque `data`, algorithme de Hessenberg/QR).
library;

import 'dart:math' as m;

import 'package:data/data.dart' as data;

import 'complex.dart';
import 'exact.dart';

class RMatrix {
  final int rows, cols;
  final List<List<Rational>> a;

  RMatrix(this.a)
      : rows = a.length,
        cols = a.isEmpty ? 0 : a.first.length;

  factory RMatrix.zero(int r, int c) =>
      RMatrix(List.generate(r, (_) => List.filled(c, Rational.zero)));
  factory RMatrix.identity(int n) => RMatrix(List.generate(
      n, (i) => List.generate(n, (j) => i == j ? Rational.one : Rational.zero)));

  RMatrix copy() => RMatrix([for (final r in a) [...r]]);
  bool get isSquare => rows == cols;

  Rational at(int i, int j) => a[i][j];

  RMatrix operator +(RMatrix o) {
    _same(o);
    return RMatrix(List.generate(rows, (i) => List.generate(cols, (j) => a[i][j] + o.a[i][j])));
  }

  RMatrix operator -(RMatrix o) {
    _same(o);
    return RMatrix(List.generate(rows, (i) => List.generate(cols, (j) => a[i][j] - o.a[i][j])));
  }

  RMatrix operator *(RMatrix o) {
    if (cols != o.rows) {
      throw ArgumentError('Dimensions incompatibles ($rows×$cols)·(${o.rows}×${o.cols})');
    }
    return RMatrix(List.generate(rows, (i) => List.generate(o.cols, (j) {
          var s = Rational.zero;
          for (var k = 0; k < cols; k++) {
            s += a[i][k] * o.a[k][j];
          }
          return s;
        })));
  }

  RMatrix scale(Rational k) =>
      RMatrix([for (final r in a) [for (final v in r) v * k]]);

  RMatrix get transpose =>
      RMatrix(List.generate(cols, (j) => List.generate(rows, (i) => a[i][j])));

  void _same(RMatrix o) {
    if (rows != o.rows || cols != o.cols) {
      throw ArgumentError('Dimensions différentes ($rows×$cols) et (${o.rows}×${o.cols})');
    }
  }

  Rational get trace {
    var s = Rational.zero;
    for (var i = 0; i < m.min(rows, cols); i++) {
      s += a[i][i];
    }
    return s;
  }

  /// Déterminant par élimination de Gauss (exacte).
  Rational get determinant {
    if (!isSquare) throw ArgumentError('Matrice non carrée');
    final b = copy().a;
    final n = rows;
    var det = Rational.one;
    for (var c = 0; c < n; c++) {
      var p = c;
      while (p < n && b[p][c] == Rational.zero) {
        p++;
      }
      if (p == n) return Rational.zero;
      if (p != c) {
        final t = b[p];
        b[p] = b[c];
        b[c] = t;
        det = -det;
      }
      det *= b[c][c];
      for (var r = c + 1; r < n; r++) {
        final f = b[r][c] / b[c][c];
        if (f == Rational.zero) continue;
        for (var k = c; k < n; k++) {
          b[r][k] -= f * b[c][k];
        }
      }
    }
    return det;
  }

  /// Échelonnée (réduite si [reduced]) avec la liste des opérations.
  (RMatrix, List<String>, int rank) echelon({bool reduced = true}) {
    final b = copy().a;
    final steps = <String>[];
    var row = 0;
    final pivots = <int>[];
    for (var c = 0; c < cols && row < rows; c++) {
      var p = row;
      while (p < rows && b[p][c] == Rational.zero) {
        p++;
      }
      if (p == rows) continue;
      if (p != row) {
        final t = b[p];
        b[p] = b[row];
        b[row] = t;
        steps.add('L${row + 1} ↔ L${p + 1}');
      }
      if (reduced && b[row][c] != Rational.one) {
        final inv = b[row][c].inverse;
        for (var k = 0; k < cols; k++) {
          b[row][k] *= inv;
        }
        steps.add('L${row + 1} ← ${formatRational(inv)}·L${row + 1}');
      }
      for (var r = reduced ? 0 : row + 1; r < rows; r++) {
        if (r == row || b[r][c] == Rational.zero) continue;
        final f = b[r][c] / b[row][c];
        for (var k = 0; k < cols; k++) {
          b[r][k] -= f * b[row][k];
        }
        steps.add('L${r + 1} ← L${r + 1} ${f.signum < 0 ? '+' : '−'} ${formatRational(f.abs())}·L${row + 1}');
      }
      pivots.add(c);
      row++;
    }
    return (RMatrix(b), steps, pivots.length);
  }

  int get rank => echelon(reduced: false).$3;

  /// Inverse par Gauss-Jordan, null si singulière.
  RMatrix? get inverse {
    if (!isSquare) return null;
    final n = rows;
    final aug = RMatrix([
      for (var i = 0; i < n; i++) [...a[i], ...RMatrix.identity(n).a[i]],
    ]);
    final (r, _, rank) = aug.echelon();
    for (var i = 0; i < n; i++) {
      if (r.a[i][i] != Rational.one) return null;
    }
    if (rank < n) return null;
    return RMatrix([for (var i = 0; i < n; i++) r.a[i].sublist(n)]);
  }

  RMatrix power(int k) {
    if (!isSquare) throw ArgumentError('Matrice non carrée');
    if (k < 0) {
      final inv = inverse;
      if (inv == null) throw ArgumentError('Matrice non inversible');
      return inv.power(-k);
    }
    var r = RMatrix.identity(rows);
    var b = this;
    while (k > 0) {
      if (k & 1 == 1) r = r * b;
      b = b * b;
      k >>= 1;
    }
    return r;
  }

  /// Base du noyau (vecteurs colonnes).
  List<List<Rational>> get kernel {
    final (r, _, _) = echelon();
    final pivotCols = <int>[];
    for (var i = 0; i < rows; i++) {
      for (var j = 0; j < cols; j++) {
        if (r.a[i][j] != Rational.zero) {
          pivotCols.add(j);
          break;
        }
      }
    }
    final free = [for (var j = 0; j < cols; j++) if (!pivotCols.contains(j)) j];
    return [
      for (final f in free)
        List.generate(cols, (j) {
          if (j == f) return Rational.one;
          final pi = pivotCols.indexOf(j);
          if (pi < 0) return Rational.zero;
          return -r.a[pi][f];
        }),
    ];
  }

  /// Polynôme caractéristique det(λI − A) (Faddeev–LeVerrier, exact).
  /// Coefficients du plus haut degré au terme constant.
  List<Rational> get characteristicPolynomial {
    final n = rows;
    final coeffs = <Rational>[Rational.one];
    var mk = RMatrix.zero(n, n);
    final id = RMatrix.identity(n);
    for (var k = 1; k <= n; k++) {
      mk = this * mk + id.scale(coeffs.last);
      final ck = -(this * mk).trace * Rational.fromInt(1, k);
      coeffs.add(ck);
    }
    return coeffs;
  }

  List<List<double>> toDoubles() => [for (final r in a) [for (final v in r) v.toDouble()]];

  /// Valeurs propres (complexes) — bibliothèque `data`.
  List<Complex> eigenvalues() {
    final mat = data.Matrix<double>.fromRows(data.DataType.float, toDoubles());
    final eig = mat.eigenvalue;
    final re = eig.realEigenvalues, im = eig.imagEigenvalues;
    return [for (var i = 0; i < re.length; i++) Complex(re[i], im[i]).cleaned(1e-10)];
  }

  /// Vecteurs propres réels (colonnes de V).
  List<List<double>> eigenvectors() {
    final mat = data.Matrix<double>.fromRows(data.DataType.float, toDoubles());
    final v = mat.eigenvalue.V;
    return [
      for (var j = 0; j < v.colCount; j++)
        [for (var i = 0; i < v.rowCount; i++) v.get(i, j)],
    ];
  }
}

enum SystemKind { unique, infinite, none }

class LinearSystemResult {
  final SystemKind kind;
  final List<Rational>? solution;
  final List<String> parametric;
  final List<String> steps;
  final RMatrix reduced;
  const LinearSystemResult(this.kind, this.solution, this.parametric, this.steps, this.reduced);
}

/// Résout A·X = B (matrice augmentée), en exact.
LinearSystemResult solveLinear(RMatrix a, List<Rational> b, List<String> names) {
  final aug = RMatrix([
    for (var i = 0; i < a.rows; i++) [...a.a[i], b[i]],
  ]);
  final (r, steps, _) = aug.echelon();
  final n = a.cols;
  // incompatibilité : ligne 0 … 0 | c≠0
  for (final row in r.a) {
    final allZero = row.take(n).every((v) => v == Rational.zero);
    if (allZero && row[n] != Rational.zero) {
      return LinearSystemResult(SystemKind.none, null, const [], steps, r);
    }
  }
  final pivotOf = <int, int>{};
  for (var i = 0; i < r.rows; i++) {
    for (var j = 0; j < n; j++) {
      if (r.a[i][j] != Rational.zero) {
        pivotOf[j] = i;
        break;
      }
    }
  }
  if (pivotOf.length == n) {
    return LinearSystemResult(
      SystemKind.unique,
      [for (var j = 0; j < n; j++) r.a[pivotOf[j]!][n]],
      const [],
      steps,
      r,
    );
  }
  final free = [for (var j = 0; j < n; j++) if (!pivotOf.containsKey(j)) j];
  final lines = <String>[];
  for (var j = 0; j < n; j++) {
    if (!pivotOf.containsKey(j)) {
      lines.add('${names[j]} ∈ ℝ (libre)');
      continue;
    }
    final i = pivotOf[j]!;
    final buf = StringBuffer('${names[j]} = ${formatRational(r.a[i][n])}');
    for (final f in free) {
      final c = -r.a[i][f];
      if (c == Rational.zero) continue;
      buf.write(c.signum < 0 ? ' − ' : ' + ');
      final abs = c.abs();
      buf.write(abs == Rational.one ? names[f] : '${formatRational(abs)}${names[f]}');
    }
    lines.add(buf.toString());
  }
  return LinearSystemResult(SystemKind.infinite, null, lines, steps, r);
}

/// Lecture d'une cellule : « 3 », « -1/2 », « 0.25 », « 1 1/2 ».
Rational? parseRationalCell(String s) {
  var t = s.trim().replaceAll('−', '-').replaceAll(',', '.').replaceAll(' ', '');
  if (t.isEmpty) return Rational.zero;
  final r = Rational.tryParse(t);
  if (r != null) return r;
  if (t.contains('/')) {
    final p = t.split('/');
    if (p.length == 2) {
      final a = Rational.tryParse(p[0]), b = Rational.tryParse(p[1]);
      if (a != null && b != null && b != Rational.zero) return a / b;
    }
  }
  return null;
}
