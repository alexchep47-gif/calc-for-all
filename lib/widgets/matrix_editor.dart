import 'package:flutter/material.dart';

import '../math/exact.dart';
import '../math/linalg.dart';
import 'common.dart';

/// Éditeur de matrice (cellules : entiers, décimaux, fractions).
class MatrixEditor extends StatefulWidget {
  final int rows, cols;
  final List<List<String>>? initial;
  final ValueChanged<List<List<String>>>? onChanged;
  final List<String>? columnLabels;
  final int? separatorBeforeCol; // trait vertical (matrice augmentée)
  const MatrixEditor({
    super.key,
    required this.rows,
    required this.cols,
    this.initial,
    this.onChanged,
    this.columnLabels,
    this.separatorBeforeCol,
  });

  @override
  State<MatrixEditor> createState() => MatrixEditorState();
}

class MatrixEditorState extends State<MatrixEditor> {
  late List<List<TextEditingController>> _c;

  @override
  void initState() {
    super.initState();
    _build();
  }

  void _build() {
    _c = List.generate(widget.rows, (i) => List.generate(widget.cols, (j) {
          final v = widget.initial != null && i < widget.initial!.length && j < widget.initial![i].length
              ? widget.initial![i][j]
              : '0';
          return TextEditingController(text: v);
        }));
  }

  @override
  void didUpdateWidget(covariant MatrixEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rows != widget.rows || oldWidget.cols != widget.cols || oldWidget.initial != widget.initial) {
      final prev = values;
      for (final r in _c) {
        for (final c in r) {
          c.dispose();
        }
      }
      _c = List.generate(widget.rows, (i) => List.generate(widget.cols, (j) {
            String v = '0';
            if (oldWidget.initial != widget.initial && widget.initial != null) {
              if (i < widget.initial!.length && j < widget.initial![i].length) v = widget.initial![i][j];
            } else if (i < prev.length && j < prev[i].length) {
              v = prev[i][j];
            }
            return TextEditingController(text: v);
          }));
    }
  }

  @override
  void dispose() {
    for (final r in _c) {
      for (final c in r) {
        c.dispose();
      }
    }
    super.dispose();
  }

  List<List<String>> get values => [for (final r in _c) [for (final c in r) c.text]];

  /// Matrice exacte ou (ligne, colonne) de la première cellule invalide.
  (RMatrix?, (int, int)?) read() {
    final rows = <List<Rational>>[];
    for (var i = 0; i < _c.length; i++) {
      final row = <Rational>[];
      for (var j = 0; j < _c[i].length; j++) {
        final v = parseRationalCell(_c[i][j].text);
        if (v == null) return (null, (i, j));
        row.add(v);
      }
      rows.add(row);
    }
    return (RMatrix(rows), null);
  }

  void fill(List<List<String>> v) {
    for (var i = 0; i < _c.length && i < v.length; i++) {
      for (var j = 0; j < _c[i].length && j < v[i].length; j++) {
        _c[i][j].text = v[i][j];
      }
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.columnLabels != null)
            Row(children: [
              for (var j = 0; j < widget.cols; j++)
                Container(
                  width: 72,
                  margin: EdgeInsets.only(left: j == widget.separatorBeforeCol ? 14 : 3, right: 3),
                  alignment: Alignment.center,
                  child: Text(widget.columnLabels![j], style: theme.textTheme.bodySmall),
                ),
            ]),
          for (var i = 0; i < widget.rows; i++)
            Row(
              children: [
                for (var j = 0; j < widget.cols; j++) ...[
                  if (j == widget.separatorBeforeCol)
                    Container(width: 2, height: 40, color: theme.colorScheme.outline, margin: const EdgeInsets.symmetric(horizontal: 4)),
                  Container(
                    width: 72,
                    margin: const EdgeInsets.all(3),
                    child: TextField(
                      controller: _c[i][j],
                      textAlign: TextAlign.center,
                      keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                      decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 12)),
                      onTap: () => _c[i][j].selection = TextSelection(baseOffset: 0, extentOffset: _c[i][j].text.length),
                      onChanged: (_) => widget.onChanged?.call(values),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

/// TeX d'une matrice exacte.
String matrixTex(RMatrix m, {int? augmentedAt}) {
  String cell(Rational r) {
    if (r.isInteger) return r.numerator.toString();
    final neg = r.numerator.isNegative;
    return '${neg ? '-' : ''}\\frac{${r.numerator.abs()}}{${r.denominator}}';
  }

  final colSpec = augmentedAt == null
      ? List.filled(m.cols, 'c').join()
      : '${List.filled(augmentedAt, 'c').join()}|${List.filled(m.cols - augmentedAt, 'c').join()}';
  final body = m.a.map((r) => r.map(cell).join(' & ')).join(r' \\ ');
  return '\\left(\\begin{array}{$colSpec}$body\\end{array}\\right)';
}

/// Texte d'une matrice (copie).
String matrixText(RMatrix m) => m.a.map((r) => r.map((v) => formatRational(v, unicodeMinus: false)).join('\t')).join('\n');

class MatrixDisplay extends StatelessWidget {
  final RMatrix m;
  final int? augmentedAt;
  const MatrixDisplay(this.m, {super.key, this.augmentedAt});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: MathView(matrixTex(m, augmentedAt: augmentedAt), fallback: matrixText(m))),
        CopyButton(text: matrixText(m)),
      ],
    );
  }
}

/// Sélecteur de dimension compact.
class DimPicker extends StatelessWidget {
  final String label;
  final int value, min, max;
  final ValueChanged<int> onChanged;
  const DimPicker({super.key, required this.label, required this.value, this.min = 1, this.max = 8, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        IconButton(
          tooltip: '−',
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        Text('$value', style: Theme.of(context).textTheme.titleMedium),
        IconButton(
          tooltip: '+',
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}
