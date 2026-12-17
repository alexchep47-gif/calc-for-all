import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/history.dart';
import '../../core/settings.dart';
import '../../math/exact.dart';
import '../../math/linalg.dart';
import '../../math/printer.dart';
import '../../math/solver.dart';
import '../../widgets/common.dart';
import '../../widgets/matrix_editor.dart';

/// Matrices en fractions exactes : opérations, déterminant, inverse,
/// rang, échelonnement (FE/FER) avec étapes, noyau, valeurs propres.
class MatricesScreen extends StatefulWidget {
  const MatricesScreen({super.key});

  @override
  State<MatricesScreen> createState() => _MatricesScreenState();
}

class _MatricesScreenState extends State<MatricesScreen> {
  int ra = 3, ca = 3, rb = 3, cb = 3;
  final _ka = GlobalKey<MatrixEditorState>();
  final _kb = GlobalKey<MatrixEditorState>();
  final _pow = TextEditingController(text: '2');
  List<List<String>>? _initA = const [
    ['2', '1', '0'],
    ['1', '3', '1'],
    ['0', '1', '4'],
  ];
  List<List<String>>? _initB = const [
    ['1', '0', '0'],
    ['0', '1', '0'],
    ['0', '0', '1'],
  ];
  Widget? _result;
  String? _error;

  @override
  void dispose() {
    _pow.dispose();
    super.dispose();
  }

  RMatrix? _read(GlobalKey<MatrixEditorState> k, String name, bool fr) {
    final (m, bad) = k.currentState!.read();
    if (m == null) {
      _error = fr
          ? 'Matrice $name : cellule invalide (ligne ${bad!.$1 + 1}, colonne ${bad.$2 + 1}). Utilisez un entier, un décimal ou une fraction.'
          : 'Matrix $name: invalid cell (row ${bad!.$1 + 1}, column ${bad.$2 + 1}). Use an integer, decimal or fraction.';
    }
    return m;
  }

  void _op(String op) {
    final fr = context.read<Settings>().fr;
    setState(() {
      _error = null;
      _result = null;
      final a = _read(_ka, 'A', fr);
      if (a == null) return;
      RMatrix? b;
      if (const {'add', 'sub', 'mul', 'mulBA'}.contains(op)) {
        b = _read(_kb, 'B', fr);
        if (b == null) return;
      }
      try {
        _result = _compute(op, a, b, fr);
      } on ArgumentError catch (e) {
        _error = '${e.message}';
      } catch (e) {
        _error = fr ? 'Opération impossible : $e' : 'Operation failed: $e';
      }
    });
  }

  Widget _matrixCard(String title, RMatrix m, {List<String> steps = const [], List<Widget> extra = const []}) {
    return SectionCard(
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [MatrixDisplay(m), ...extra, StepsView(steps)],
      ),
    );
  }

  Widget _compute(String op, RMatrix a, RMatrix? b, bool fr) {
    final hist = context.read<HistoryStore>();
    String sq() => fr ? 'La matrice doit être carrée (n×n).' : 'The matrix must be square (n×n).';
    switch (op) {
      case 'det':
        if (!a.isSquare) throw ArgumentError(sq());
        final d = a.determinant;
        hist.add('matrices', 'det(A)', formatRational(d));
        return SectionCard(
          title: 'det(A)',
          child: ResultRow(label: 'det(A)', value: formatRational(d) + (d.isInteger ? '' : '  ≈ ${formatNumber(d.toDouble())}'), emphasize: true),
        );
      case 'inv':
        if (!a.isSquare) throw ArgumentError(sq());
        final inv = a.inverse;
        if (inv == null) {
          throw ArgumentError(fr ? 'A n\'est pas inversible (det(A) = 0).' : 'A is not invertible (det(A) = 0).');
        }
        final n = a.rows;
        final aug = RMatrix([for (var i = 0; i < n; i++) [...a.a[i], ...RMatrix.identity(n).a[i]]]);
        final (_, steps, _) = aug.echelon();
        return _matrixCard('A⁻¹', inv, steps: [fr ? 'Gauss-Jordan sur (A | I)' : 'Gauss-Jordan on (A | I)', ...steps]);
      case 'tr':
        return _matrixCard('ᵗA', a.transpose);
      case 'ref':
      case 'rref':
        final (r, steps, rank) = a.echelon(reduced: op == 'rref');
        return _matrixCard(op == 'rref' ? (fr ? 'Forme échelonnée réduite (FER)' : 'Reduced row echelon form (RREF)') : (fr ? 'Forme échelonnée (FE)' : 'Row echelon form (REF)'), r,
            steps: steps, extra: [ResultRow(label: fr ? 'Rang' : 'Rank', value: '$rank')]);
      case 'rank':
        final rk = a.rank;
        return SectionCard(title: fr ? 'Rang' : 'Rank', child: ResultRow(label: 'rg(A)', value: '$rk', emphasize: true));
      case 'trace':
        if (!a.isSquare) throw ArgumentError(sq());
        return SectionCard(title: 'Trace', child: ResultRow(label: 'tr(A)', value: formatRational(a.trace), emphasize: true));
      case 'pow':
        if (!a.isSquare) throw ArgumentError(sq());
        final k = int.tryParse(_pow.text.trim());
        if (k == null || k.abs() > 64) throw ArgumentError(fr ? 'Exposant entier entre −64 et 64 attendu.' : 'Integer exponent between −64 and 64 expected.');
        return _matrixCard('A${superscript('$k')}', a.power(k));
      case 'add':
        return _matrixCard('A + B', a + b!);
      case 'sub':
        return _matrixCard('A − B', a - b!);
      case 'mul':
        return _matrixCard('A × B', a * b!);
      case 'mulBA':
        return _matrixCard('B × A', b! * a);
      case 'kernel':
        final ker = a.kernel;
        return SectionCard(
          title: fr ? 'Noyau Ker(A)' : 'Kernel Ker(A)',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (ker.isEmpty) Text(fr ? 'Ker(A) = {0} (A injective).' : 'Ker(A) = {0} (A is injective).'),
              for (final v in ker) MatrixDisplay(RMatrix([for (final x in v) [x]])),
              ResultRow(label: fr ? 'dim Ker(A)' : 'dim Ker(A)', value: '${ker.length}'),
            ],
          ),
        );
      case 'eig':
        if (!a.isSquare) throw ArgumentError(sq());
        final cp = a.characteristicPolynomial; // plus haut degré → constant
        final coeffsAsc = [for (final c in cp.reversed) c.toDouble()];
        final ps = solvePolynomial(coeffsAsc, french: fr);
        final vals = <Widget>[];
        for (final r in ps.roots) {
          vals.add(ResultRow(
            label: 'λ${r.multiplicity > 1 ? ' (×${r.multiplicity})' : ''}',
            value: r.exact + (r.isReal && r.exact != formatNumber(r.value.re) ? '  ≈ ${formatNumber(r.value.re, digits: 8)}' : ''),
          ));
          // vecteurs propres exacts pour les valeurs propres rationnelles
          if (r.isReal) {
            final lam = niceRationalR(r.value.re);
            if (lam != null) {
              final m = a - RMatrix.identity(a.rows).scale(lam);
              for (final v in m.kernel) {
                vals.add(Padding(
                  padding: const EdgeInsets.only(left: 24, bottom: 8),
                  child: MatrixDisplay(RMatrix([for (final x in v) [x]])),
                ));
              }
            }
          }
        }
        final poly = polyToString(coeffsAsc, 'λ');
        hist.add('matrices', fr ? 'valeurs propres de A' : 'eigenvalues of A', ps.roots.map((r) => r.exact).join(' ; '));
        return SectionCard(
          title: fr ? 'Éléments propres' : 'Eigen decomposition',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ResultRow(label: 'χ(λ) = det(λI − A)', value: poly),
              const Divider(),
              ...vals,
              Text(
                fr
                    ? 'Valeurs propres exactes par le polynôme caractéristique (Faddeev–LeVerrier) ; vecteurs propres exacts = base de Ker(A − λI).'
                    : 'Exact eigenvalues from the characteristic polynomial (Faddeev–LeVerrier); exact eigenvectors = basis of Ker(A − λI).',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        );
    }
    throw ArgumentError(op);
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    Widget opBtn(String op, String label, {bool tonal = true}) => tonal
        ? FilledButton.tonal(onPressed: () => _op(op), child: Text(label))
        : FilledButton(onPressed: () => _op(op), child: Text(label));
    return ModuleScaffold(
      title: fr ? 'Matrices' : 'Matrices',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionCard(
            title: 'A',
            trailing: Wrap(children: [
              DimPicker(label: fr ? 'Lignes' : 'Rows', value: ra, onChanged: (v) => setState(() { ra = v; _initA = null; })),
              DimPicker(label: fr ? 'Col.' : 'Cols', value: ca, onChanged: (v) => setState(() { ca = v; _initA = null; })),
            ]),
            child: MatrixEditor(key: _ka, rows: ra, cols: ca, initial: _initA),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              opBtn('det', 'det(A)', tonal: false),
              opBtn('inv', 'A⁻¹', tonal: false),
              opBtn('rref', fr ? 'FER' : 'RREF'),
              opBtn('ref', fr ? 'FE' : 'REF'),
              opBtn('rank', fr ? 'Rang' : 'Rank'),
              opBtn('tr', 'ᵗA'),
              opBtn('trace', 'Trace'),
              opBtn('kernel', 'Ker(A)'),
              opBtn('eig', fr ? 'Valeurs propres' : 'Eigenvalues'),
              Row(mainAxisSize: MainAxisSize.min, children: [
                opBtn('pow', 'Aⁿ'),
                const SizedBox(width: 6),
                SizedBox(width: 64, child: TextField(controller: _pow, textAlign: TextAlign.center, decoration: const InputDecoration(labelText: 'n', isDense: true))),
              ]),
            ],
          ),
          const SizedBox(height: 16),
          SectionCard(
            title: 'B',
            trailing: Wrap(children: [
              DimPicker(label: fr ? 'Lignes' : 'Rows', value: rb, onChanged: (v) => setState(() { rb = v; _initB = null; })),
              DimPicker(label: fr ? 'Col.' : 'Cols', value: cb, onChanged: (v) => setState(() { cb = v; _initB = null; })),
            ]),
            child: MatrixEditor(key: _kb, rows: rb, cols: cb, initial: _initB),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              opBtn('add', 'A + B'),
              opBtn('sub', 'A − B'),
              opBtn('mul', 'A × B'),
              opBtn('mulBA', 'B × A'),
            ],
          ),
          const SizedBox(height: 16),
          if (_error != null) ErrorNote(_error!),
          ?_result,
        ],
      ),
    );
  }
}

/// Fraction exacte « simple » d'un réel (dénominateur ≤ 1000), sinon null.
Rational? niceRationalR(double v) {
  final r = rationalFromDouble(v);
  if (r == null) return null;
  for (var q = 1; q <= 1000; q++) {
    final p = (v * q).roundToDouble();
    if ((p / q - v).abs() < 1e-9 * (v.abs() > 1 ? v.abs() : 1)) {
      return Rational(BigInt.from(p.toInt()), BigInt.from(q));
    }
  }
  return null;
}
