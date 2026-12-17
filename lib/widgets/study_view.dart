import 'package:flutter/material.dart';

import '../math/printer.dart';
import '../math/study.dart';
import 'common.dart';

/// Affichage complet d'une étude de fonction.
class StudyView extends StatelessWidget {
  final FunctionStudy s;
  const StudyView(this.s, {super.key});

  static List<String> asLines(FunctionStudy s, bool fr) {
    String pt(double x, double y) => '(${exactForm(x)} ; ${exactForm(y)})';
    return [
      'f(x) = ${pretty(s.f)}',
      if (s.d1 != null) "f'(x) = ${pretty(s.d1!)}",
      if (s.d2 != null) "f''(x) = ${pretty(s.d2!)}",
      '${fr ? 'Domaine' : 'Domain'} : ${s.domain}',
      '${fr ? 'Parité' : 'Parity'} : ${_parity(s.parity, fr)}',
      if (s.period != null) '${fr ? 'Période' : 'Period'} : ${exactForm(s.period!)}',
      if (s.yIntercept != null) '${fr ? 'Ordonnée à l\'origine' : 'y-intercept'} : f(0) = ${exactForm(s.yIntercept!)}',
      '${fr ? 'Zéros' : 'Zeros'} : ${s.roots.isEmpty ? (fr ? 'aucun' : 'none') : s.roots.map(exactForm).join(' ; ')}',
      for (final c in s.extrema)
        '${c.kind == 'max' ? (fr ? 'Maximum local' : 'Local maximum') : c.kind == 'min' ? (fr ? 'Minimum local' : 'Local minimum') : (fr ? 'Point stationnaire' : 'Stationary point')} : ${pt(c.x, c.y)}',
      for (final p in s.inflections) '${fr ? 'Point d\'inflexion' : 'Inflection point'} : ${pt(p.$1, p.$2)}',
      for (final a in s.asymptotes) '${fr ? 'Asymptote' : 'Asymptote'} ${_asymKind(a.kind, fr)} : ${a.describe()}',
      '${fr ? 'Limite en −∞' : 'Limit at −∞'} : ${formatLimit(s.limNegInf)}',
      '${fr ? 'Limite en +∞' : 'Limit at +∞'} : ${formatLimit(s.limPosInf)}',
    ];
  }

  static String _parity(Parity p, bool fr) => switch (p) {
        Parity.even => fr ? 'paire (courbe symétrique par rapport à l\'axe des ordonnées)' : 'even (symmetric about the y-axis)',
        Parity.odd => fr ? 'impaire (symétrique par rapport à l\'origine)' : 'odd (symmetric about the origin)',
        Parity.none => fr ? 'ni paire ni impaire' : 'neither even nor odd',
      };

  static String _asymKind(String k, bool fr) => switch (k) {
        'vertical' => fr ? 'verticale' : 'vertical',
        'horizontal' => fr ? 'horizontale' : 'horizontal',
        _ => fr ? 'oblique' : 'oblique',
      };

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final theme = Theme.of(context);
    String pt(double x, double y) => '(${exactForm(x)} ; ${exactForm(y)})';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResultRow(label: 'f(x)', value: pretty(s.f), tex: toTex(s.f)),
        if (s.d1 != null) ResultRow(label: "f'(x)", value: pretty(s.d1!), tex: toTex(s.d1!)),
        if (s.d2 != null) ResultRow(label: "f''(x)", value: pretty(s.d2!), tex: toTex(s.d2!)),
        const Divider(height: 24),
        ResultRow(label: fr ? 'Domaine' : 'Domain', value: s.domain),
        ResultRow(label: fr ? 'Parité' : 'Parity', value: _parity(s.parity, fr)),
        if (s.period != null) ResultRow(label: fr ? 'Période' : 'Period', value: exactForm(s.period!)),
        if (s.yIntercept != null) ResultRow(label: 'f(0)', value: exactForm(s.yIntercept!)),
        ResultRow(
          label: fr ? 'Zéros' : 'Zeros',
          value: s.roots.isEmpty ? (fr ? 'aucun' : 'none') : s.roots.map(exactForm).join(' ; '),
        ),
        for (final c in s.extrema)
          ResultRow(
            label: c.kind == 'max' ? (fr ? 'Maximum local' : 'Local max') : c.kind == 'min' ? (fr ? 'Minimum local' : 'Local min') : (fr ? 'Pt stationnaire' : 'Stationary'),
            value: pt(c.x, c.y),
          ),
        for (final p in s.inflections) ResultRow(label: fr ? 'Inflexion' : 'Inflection', value: pt(p.$1, p.$2)),
        for (final a in s.asymptotes) ResultRow(label: '${fr ? 'Asymptote' : 'Asymptote'} ${_asymKind(a.kind, fr)}', value: a.describe()),
        ResultRow(label: fr ? 'Limite en −∞' : 'Limit −∞', value: formatLimit(s.limNegInf)),
        ResultRow(label: fr ? 'Limite en +∞' : 'Limit +∞', value: formatLimit(s.limPosInf)),
        const SizedBox(height: 16),
        Text(fr ? 'Tableau de variations' : 'Variation table', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        VariationTable(s),
        const SizedBox(height: 16),
        Text(fr ? 'Tableau de signes' : 'Sign table', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        SignTable(s),
      ],
    );
  }
}

String _xLabel(double x) => x.isInfinite ? (x > 0 ? '+∞' : '−∞') : exactForm(x);

class VariationTable extends StatelessWidget {
  final FunctionStudy s;
  const VariationTable(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final border = theme.colorScheme.outlineVariant;
    final t = s.table;
    if (t.isEmpty) return const SizedBox.shrink();
    final xs = <Widget>[], fs = <Widget>[], ds = <Widget>[];
    for (var i = 0; i < t.length; i++) {
      final p = t[i];
      xs.add(_cell(Text(_xLabel(p.x), textAlign: TextAlign.center)));
      // position verticale de la valeur : haut si on y arrive en montant
      final before = i > 0 ? s.arrows[i - 1] : 0;
      final after = i < s.arrows.length ? s.arrows[i] : 0;
      Alignment al;
      if (p.y == null) {
        al = Alignment.center;
      } else if ((before == 1 || after == -1) && !(before == -1 || after == 1)) {
        al = Alignment.topCenter;
      } else if ((before == -1 || after == 1) && !(before == 1 || after == -1)) {
        al = Alignment.bottomCenter;
      } else {
        al = Alignment.center;
      }
      fs.add(SizedBox(
        height: 84,
        child: Align(
          alignment: al,
          child: Text(p.label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      ));
      ds.add(_cell(Text(_derivSign(i), textAlign: TextAlign.center)));
      if (i < s.arrows.length) {
        final a = s.arrows[i];
        xs.add(_cell(const SizedBox()));
        ds.add(_cell(Text(a == 1 ? '+' : (a == -1 ? '−' : '0'), textAlign: TextAlign.center)));
        fs.add(SizedBox(
          height: 84,
          child: Center(
            child: Transform.rotate(
              angle: a == 1 ? -0.6 : (a == -1 ? 0.6 : 0),
              child: Icon(Icons.arrow_right_alt_rounded,
                  size: 36, color: a == 1 ? const Color(0xFF1F9D55) : (a == -1 ? const Color(0xFFD64545) : null)),
            ),
          ),
        ));
      }
    }
    final cols = xs.length;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        border: TableBorder.all(color: border),
        defaultColumnWidth: const IntrinsicColumnWidth(),
        columnWidths: const {0: FixedColumnWidth(56)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(children: [_head('x'), for (var i = 0; i < cols; i++) _pad(xs[i])]),
          TableRow(children: [_head("f'(x)"), for (var i = 0; i < cols; i++) _pad(ds[i])]),
          TableRow(children: [_head('f(x)'), for (var i = 0; i < cols; i++) _pad(fs[i])]),
        ],
      ),
    );
  }

  String _derivSign(int i) {
    final p = s.table[i];
    if (p.y == null || p.x.isInfinite) return p.y == null && !p.x.isInfinite ? '‖' : '';
    for (final c in s.extrema) {
      if ((c.x - p.x).abs() < 1e-9) return '0';
    }
    return '';
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.all(8),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700), textAlign: TextAlign.center),
      );
  Widget _cell(Widget w) => ConstrainedBox(constraints: const BoxConstraints(minWidth: 44), child: w);
  Widget _pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), child: w);
}

class SignTable extends StatelessWidget {
  final FunctionStudy s;
  const SignTable(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final border = Theme.of(context).colorScheme.outlineVariant;
    final pts = [double.negativeInfinity, ...s.signPoints, double.infinity];
    final xs = <Widget>[], fs = <Widget>[];
    for (var i = 0; i < pts.length; i++) {
      xs.add(Text(_xLabel(pts[i]), textAlign: TextAlign.center));
      final x = pts[i];
      fs.add(Text(
        x.isInfinite ? '' : (s.excluded.any((e) => (e - x).abs() < 1e-9) ? '‖' : '0'),
        textAlign: TextAlign.center,
      ));
      if (i < s.signs.length) {
        final sg = s.signs[i];
        xs.add(const SizedBox());
        fs.add(Text(sg == 1 ? '+' : (sg == -1 ? '−' : '∄'),
            textAlign: TextAlign.center,
            style: TextStyle(
                fontWeight: FontWeight.w700,
                color: sg == 1 ? const Color(0xFF1F9D55) : (sg == -1 ? const Color(0xFFD64545) : null))));
      }
    }
    Widget pad(Widget w) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: ConstrainedBox(constraints: const BoxConstraints(minWidth: 28), child: w));
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        border: TableBorder.all(color: border),
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(children: [pad(const Text('x', style: TextStyle(fontWeight: FontWeight.w700))), for (final w in xs) pad(w)]),
          TableRow(children: [pad(const Text('f(x)', style: TextStyle(fontWeight: FontWeight.w700))), for (final w in fs) pad(w)]),
        ],
      ),
    );
  }
}
