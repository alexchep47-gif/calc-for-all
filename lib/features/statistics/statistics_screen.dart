import 'dart:math' as m;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/history.dart';
import '../../core/modules.dart';
import '../../math/printer.dart';
import '../../math/stats.dart';
import '../../core/settings.dart';
import '../../widgets/common.dart';

/// Statistiques : série simple (avec effectifs), séries groupées en classes,
/// statistiques à deux variables et régressions (dont Mayer).
class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

/// Liste « 1, 2, 3 » ou « 1 2 3 » ou « 1;2;3 » (virgule décimale « 1,5 » acceptée si séparée par ; ou espace).
List<double>? parseNumbers(String s) {
  final t = s.trim();
  if (t.isEmpty) return const [];
  final useSemicolonOrSpace = t.contains(';') || (t.contains(' ') && !t.contains(', '));
  final tokens = useSemicolonOrSpace
      ? t.split(RegExp(r'[;\s]+'))
      : t.split(RegExp(r',\s*|\s+'));
  final out = <double>[];
  for (final tok in tokens) {
    if (tok.trim().isEmpty) continue;
    final v = readNumber(tok.trim().replaceAll(',', '.'));
    if (v == null) return null;
    out.add(v);
  }
  return out;
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  /// Calcul de l'exemple à l'ouverture (sans l'ajouter à l'historique).
  bool _auto = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _auto = true;
      _run();
      _auto = false;
    });
  }

  int _tab = 0;
  final _values = TextEditingController(text: '12, 15, 11, 18, 15, 14, 20, 15, 13, 17');
  final _counts = TextEditingController();
  final _classes = TextEditingController(text: '0-10: 4\n10-20: 9\n20-30: 15\n30-40: 8\n40-50: 4');
  final _x = TextEditingController(text: '1, 2, 3, 4, 5, 6, 7, 8');
  final _y = TextEditingController(text: '2.1, 3.9, 6.2, 7.8, 10.1, 12.2, 13.8, 16.1');
  final _predictAt = TextEditingController();
  RegressionKind _kind = RegressionKind.linear;
  Widget? _out;
  String? _error;

  @override
  void dispose() {
    for (final c in [_values, _counts, _classes, _x, _y, _predictAt]) {
      c.dispose();
    }
    super.dispose();
  }

  String _f(double v) => formatNumber(v, digits: 8);

  void _run() {
    final fr = context.read<Settings>().fr;
    setState(() {
      _error = null;
      _out = null;
      try {
        switch (_tab) {
          case 0:
            _one(fr);
          case 1:
            _grouped(fr);
          case 2:
            _two(fr);
        }
      } on ArgumentError catch (e) {
        _error = '${e.message}';
      }
    });
  }

  void _one(bool fr) {
    final v = parseNumbers(_values.text);
    if (v == null || v.isEmpty) {
      _error = fr ? 'Série invalide : séparez les valeurs par des virgules, des espaces ou des points-virgules.' : 'Invalid series: separate values with commas, spaces or semicolons.';
      return;
    }
    List<double>? w;
    if (_counts.text.trim().isNotEmpty) {
      w = parseNumbers(_counts.text);
      if (w == null || w.length != v.length) {
        _error = fr ? 'Il faut autant d\'effectifs (${w?.length ?? 0}) que de valeurs (${v.length}).' : 'Counts (${w?.length ?? 0}) must match values (${v.length}).';
        return;
      }
      if (w.any((x) => x < 0)) {
        _error = fr ? 'Les effectifs doivent être positifs.' : 'Counts must be non-negative.';
        return;
      }
    }
    final d = describe(v, w);
    if (!_auto) context.read<HistoryStore>().add('statistics', _values.text, 'x̄ = ${_f(d.mean)}, σ = ${_f(d.sd)}');
    _out = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _descriptiveCard(d, fr),
        SectionCard(
          title: fr ? 'Diagramme en boîte' : 'Box plot',
          child: SizedBox(height: 110, child: CustomPaint(painter: _BoxPainter(d, Theme.of(context)))),
        ),
        SectionCard(
          title: fr ? 'Diagramme en bâtons' : 'Bar chart',
          child: SizedBox(height: 200, child: CustomPaint(painter: _BarsPainter(v, w, Theme.of(context)))),
        ),
      ],
    );
  }

  Widget _descriptiveCard(Descriptive d, bool fr, {String? extraLabel, String? extraValue}) {
    return SectionCard(
      title: fr ? 'Indicateurs' : 'Summary',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ResultRow(label: fr ? 'Effectif N' : 'Count N', value: '${d.n}'),
          ResultRow(label: fr ? 'Moyenne x̄' : 'Mean x̄', value: _f(d.mean), emphasize: true),
          ResultRow(label: fr ? 'Médiane' : 'Median', value: _f(d.median)),
          if (extraLabel != null) ResultRow(label: extraLabel, value: extraValue!),
          ResultRow(label: 'Q1 / Q3', value: '${_f(d.q1)} / ${_f(d.q3)}'),
          ResultRow(label: fr ? 'Écart interquartile' : 'IQR', value: _f(d.iqr)),
          ResultRow(label: 'Min / Max', value: '${_f(d.min)} / ${_f(d.max)}'),
          ResultRow(label: fr ? 'Étendue' : 'Range', value: _f(d.range)),
          ResultRow(label: fr ? 'Mode(s)' : 'Mode(s)', value: d.modes.isEmpty ? (fr ? 'aucun' : 'none') : d.modes.map(_f).join(' ; ')),
          ResultRow(label: fr ? 'Variance V' : 'Variance V', value: _f(d.variance)),
          ResultRow(label: fr ? 'Écart type σ' : 'Std dev σ', value: _f(d.sd)),
          ResultRow(label: fr ? 'Écart type s (n−1)' : 'Sample sd s (n−1)', value: d.sampleSd.isNaN ? '—' : _f(d.sampleSd)),
          ResultRow(label: fr ? 'Somme Σx' : 'Sum Σx', value: _f(d.sum)),
          ResultRow(label: fr ? 'Coef. de variation' : 'Coef. of variation', value: d.cv.isNaN ? '—' : '${formatNumber(d.cv * 100, digits: 4)} %'),
          if (d.n >= 2 && !d.sampleSd.isNaN) ...[
            const Divider(),
            () {
              final (lo, hi) = meanInterval(d.mean, d.sampleSd, d.n);
              return ResultRow(label: fr ? 'IC 95 % de la moyenne' : '95 % CI of the mean', value: '[${_f(lo)} ; ${_f(hi)}]');
            }(),
          ],
          Text(fr ? 'Quartiles selon la convention française (plus petite valeur couvrant 25 % / 75 % de l\'effectif).' : 'Quartiles use the French convention (smallest value covering 25 % / 75 % of the count).',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  void _grouped(bool fr) {
    final classes = <(double, double)>[];
    final counts = <double>[];
    for (final line in _classes.text.split('\n')) {
      final l = line.trim();
      if (l.isEmpty) continue;
      final mm = RegExp(r'^[\[\]]?\s*(-?[\d.,]+)\s*(?:-|;|à|to)\s*(-?[\d.,]+)\s*[\[\]]?\s*[:=]\s*([\d.,]+)$').firstMatch(l);
      if (mm == null) {
        _error = fr ? 'Ligne invalide : « $l ». Format attendu : « 10-20: 9 » ou « [10;20[ : 9 ».' : 'Invalid line: “$l”. Expected “10-20: 9” or “[10;20[ : 9”.';
        return;
      }
      final a = double.parse(mm[1]!.replaceAll(',', '.')), b = double.parse(mm[2]!.replaceAll(',', '.'));
      if (b <= a) {
        _error = fr ? 'Classe vide ou inversée : « $l ».' : 'Empty or reversed class: “$l”.';
        return;
      }
      classes.add((a, b));
      counts.add(double.parse(mm[3]!.replaceAll(',', '.')));
    }
    if (classes.isEmpty) {
      _error = fr ? 'Aucune classe saisie.' : 'No class entered.';
      return;
    }
    final g = describeGrouped(classes, counts);
    final mc = classes[g.modalClass];
    _out = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _descriptiveCard(g.byCenters, fr,
            extraLabel: fr ? 'Médiane (interpolée)' : 'Median (interpolated)', extraValue: _f(g.interpolatedMedian)),
        SectionCard(
          title: fr ? 'Classe modale' : 'Modal class',
          child: Text('[${_f(mc.$1)} ; ${_f(mc.$2)}[', style: Theme.of(context).textTheme.titleMedium),
        ),
        SectionCard(
          title: fr ? 'Histogramme' : 'Histogram',
          child: SizedBox(height: 200, child: CustomPaint(painter: _HistPainter(classes, counts, Theme.of(context)))),
        ),
      ],
    );
  }

  void _two(bool fr) {
    final x = parseNumbers(_x.text), y = parseNumbers(_y.text);
    if (x == null || y == null || x.isEmpty) {
      _error = fr ? 'Listes invalides.' : 'Invalid lists.';
      return;
    }
    if (x.length != y.length) {
      _error = fr ? 'x a ${x.length} valeurs mais y en a ${y.length}.' : 'x has ${x.length} values but y has ${y.length}.';
      return;
    }
    if (x.length < 2) {
      _error = fr ? 'Au moins 2 points sont nécessaires.' : 'At least 2 points are needed.';
      return;
    }
    final all = <Regression>[];
    for (final k in RegressionKind.values) {
      final r = regress(x, y, k);
      if (r != null) all.add(r);
    }
    final sel = all.where((r) => r.kind == _kind).firstOrNull;
    final best = all.where((r) => r.kind != RegressionKind.mayer).fold<Regression?>(null, (b, r) => b == null || r.r2 > b.r2 + 1e-9 ? r : b);
    final cov = covariance(x, y);
    final pAt = readNumber(_predictAt.text);
    if (sel != null && !_auto) context.read<HistoryStore>().add('statistics', 'regression ${_kind.name}', sel.formula);
    _out = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: fr ? 'Ajustement' : 'Fit',
          trailing: sel == null
              ? null
              : TextButton.icon(
                  onPressed: () => openInGraph(context, [
                    'y = ${sel.expression}',
                    for (var i = 0; i < m.min(x.length, 60); i++) '(${x[i]}, ${y[i]})',
                  ]),
                  icon: const Icon(Icons.show_chart_rounded),
                  label: Text(fr ? 'Grapheur' : 'Grapher'),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sel == null)
                ErrorNote(fr ? 'Ce modèle ne s\'applique pas à ces données.' : 'This model does not apply to these data.',
                    hint: fr ? 'Les modèles exponentiel/puissance/log exigent des valeurs strictement positives.' : 'Exponential/power/log models need strictly positive values.')
              else ...[
                ResultRow(label: fr ? 'Équation' : 'Equation', value: sel.formula, emphasize: true),
                ResultRow(label: 'R²', value: formatNumber(sel.r2, digits: 6)),
                if (sel.r != null) ResultRow(label: fr ? 'Corrélation r' : 'Correlation r', value: formatNumber(sel.r!, digits: 6)),
                if (pAt != null) ResultRow(label: fr ? 'Prévision y(${_f(pAt)})' : 'Prediction y(${_f(pAt)})', value: _f(sel.predict(pAt))),
              ],
              ResultRow(label: fr ? 'Covariance' : 'Covariance', value: _f(cov)),
              if (best != null)
                Text('${fr ? 'Meilleur modèle (R²)' : 'Best model (R²)'} : ${_kindName(best.kind, fr)} — R² = ${formatNumber(best.r2, digits: 5)}',
                    style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        SectionCard(
          title: fr ? 'Nuage de points' : 'Scatter plot',
          child: SizedBox(height: 260, child: CustomPaint(painter: _ScatterPainter(x, y, sel?.predict, Theme.of(context)))),
        ),
        SectionCard(
          title: fr ? 'Comparaison des modèles' : 'Model comparison',
          child: Column(children: [
            for (final r in all)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(_kindName(r.kind, fr)),
                subtitle: Text(r.formula),
                trailing: Text('R² = ${formatNumber(r.r2, digits: 4)}'),
                selected: r.kind == _kind,
                onTap: () {
                  _kind = r.kind;
                  _run();
                },
              ),
          ]),
        ),
      ],
    );
  }

  String _kindName(RegressionKind k, bool fr) => switch (k) {
        RegressionKind.linear => fr ? 'Affine (moindres carrés)' : 'Linear (least squares)',
        RegressionKind.mayer => fr ? 'Affine (méthode de Mayer)' : 'Linear (Mayer method)',
        RegressionKind.quadratic => fr ? 'Polynomiale degré 2' : 'Quadratic',
        RegressionKind.cubic => fr ? 'Polynomiale degré 3' : 'Cubic',
        RegressionKind.exponential => fr ? 'Exponentielle' : 'Exponential',
        RegressionKind.power => fr ? 'Puissance' : 'Power',
        RegressionKind.logarithmic => fr ? 'Logarithmique' : 'Logarithmic',
      };

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    return ModuleScaffold(
      title: fr ? 'Statistiques' : 'Statistics',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<int>(
            segments: [
              ButtonSegment(value: 0, label: Text(fr ? '1 variable' : '1 variable')),
              ButtonSegment(value: 1, label: Text(fr ? 'Classes' : 'Classes')),
              ButtonSegment(value: 2, label: Text(fr ? '2 variables' : '2 variables')),
            ],
            selected: {_tab},
            onSelectionChanged: (v) => setState(() {
              _tab = v.first;
              _out = null;
              _error = null;
            }),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_tab == 0) ...[
                  TextField(controller: _values, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: fr ? 'Valeurs xᵢ' : 'Values xᵢ')),
                  const SizedBox(height: 12),
                  TextField(controller: _counts, maxLines: 2, minLines: 1, decoration: InputDecoration(labelText: fr ? 'Effectifs nᵢ (optionnel)' : 'Counts nᵢ (optional)')),
                ],
                if (_tab == 1)
                  TextField(
                    controller: _classes,
                    maxLines: 8,
                    minLines: 3,
                    decoration: InputDecoration(labelText: fr ? 'Classes : « a-b: effectif » par ligne' : 'Classes: “a-b: count” per line'),
                  ),
                if (_tab == 2) ...[
                  TextField(controller: _x, maxLines: 2, minLines: 1, decoration: const InputDecoration(labelText: 'x')),
                  const SizedBox(height: 12),
                  TextField(controller: _y, maxLines: 2, minLines: 1, decoration: const InputDecoration(labelText: 'y')),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: DropdownButtonFormField<RegressionKind>(
                        isExpanded: true,
                        key: ValueKey(_kind),
                        initialValue: _kind,
                        decoration: InputDecoration(labelText: fr ? 'Modèle' : 'Model'),
                        items: [for (final k in RegressionKind.values) DropdownMenuItem(value: k, child: Text(_kindName(k, fr)))],
                        onChanged: (k) => setState(() => _kind = k!),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(width: 140, child: NumField(label: fr ? 'Prévoir en x =' : 'Predict at x =', controller: _predictAt)),
                  ]),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(onPressed: _run, icon: const Icon(Icons.play_arrow_rounded), label: Text(fr ? 'Calculer' : 'Compute')),
              ],
            ),
          ),
          if (_error != null) ErrorNote(_error!),
          ?_out,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- graphiques
abstract class _ChartPainter extends CustomPainter {
  final ThemeData theme;
  _ChartPainter(this.theme);
  Color get accent => theme.colorScheme.primary;
  Color get ink => theme.colorScheme.onSurfaceVariant;

  void text(Canvas c, String s, Offset at, {bool center = false, double size = 11}) {
    final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(color: ink, fontSize: size)), textDirection: TextDirection.ltr)..layout();
    tp.paint(c, center ? at - Offset(tp.width / 2, 0) : at);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _BoxPainter extends _ChartPainter {
  final Descriptive d;
  _BoxPainter(this.d, super.theme);

  @override
  void paint(Canvas c, Size s) {
    final lo = d.min, hi = d.max == d.min ? d.min + 1 : d.max;
    double x(double v) => 20 + (v - lo) / (hi - lo) * (s.width - 40);
    final y = s.height / 2 - 10;
    final p = Paint()
      ..color = accent
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    c.drawLine(Offset(x(d.min), y), Offset(x(d.q1), y), p);
    c.drawLine(Offset(x(d.q3), y), Offset(x(d.max), y), p);
    c.drawRect(Rect.fromLTRB(x(d.q1), y - 22, x(d.q3), y + 22), Paint()..color = accent.withValues(alpha: 0.15));
    c.drawRect(Rect.fromLTRB(x(d.q1), y - 22, x(d.q3), y + 22), p);
    c.drawLine(Offset(x(d.median), y - 22), Offset(x(d.median), y + 22), p..strokeWidth = 3);
    for (final v in [d.min, d.max]) {
      c.drawLine(Offset(x(v), y - 10), Offset(x(v), y + 10), p..strokeWidth = 2);
    }
    c.drawCircle(Offset(x(d.mean), y), 4, Paint()..color = const Color(0xFFD9473A));
    for (final (v, l) in [(d.min, 'min'), (d.q1, 'Q1'), (d.median, 'Me'), (d.q3, 'Q3'), (d.max, 'max')]) {
      text(c, '$l\n${formatNumber(v, digits: 4)}', Offset(x(v), y + 26), center: true);
    }
  }
}

class _BarsPainter extends _ChartPainter {
  final List<double> v;
  final List<double>? w;
  _BarsPainter(this.v, this.w, super.theme);

  @override
  void paint(Canvas c, Size s) {
    final freq = <double, double>{};
    for (var i = 0; i < v.length; i++) {
      freq[v[i]] = (freq[v[i]] ?? 0) + (w?[i] ?? 1);
    }
    final keys = freq.keys.toList()..sort();
    if (keys.isEmpty) return;
    final maxF = freq.values.reduce(m.max);
    final lo = keys.first, hi = keys.length == 1 ? keys.first + 1 : keys.last;
    double x(double k) => 24 + (k - lo) / (hi - lo) * (s.width - 48);
    final base = s.height - 22;
    c.drawLine(Offset(10, base), Offset(s.width - 10, base), Paint()..color = ink);
    for (final k in keys) {
      final h = freq[k]! / maxF * (base - 16);
      c.drawLine(Offset(x(k), base), Offset(x(k), base - h), Paint()
        ..color = accent
        ..strokeWidth = m.max(3, m.min(18, (s.width - 48) / keys.length * 0.5)));
      if (keys.length <= 24) text(c, formatNumber(k, digits: 4), Offset(x(k), base + 4), center: true);
      text(c, formatNumber(freq[k]!, digits: 4), Offset(x(k), base - h - 14), center: true);
    }
  }
}

class _HistPainter extends _ChartPainter {
  final List<(double, double)> cls;
  final List<double> counts;
  _HistPainter(this.cls, this.counts, super.theme);

  @override
  void paint(Canvas c, Size s) {
    final lo = cls.map((e) => e.$1).reduce(m.min), hi = cls.map((e) => e.$2).reduce(m.max);
    final dens = [for (var i = 0; i < cls.length; i++) counts[i] / (cls[i].$2 - cls[i].$1)];
    final maxD = dens.reduce(m.max);
    double x(double v) => 20 + (v - lo) / (hi - lo) * (s.width - 40);
    final base = s.height - 22;
    for (var i = 0; i < cls.length; i++) {
      final h = maxD == 0 ? 0.0 : dens[i] / maxD * (base - 16);
      final r = Rect.fromLTRB(x(cls[i].$1), base - h, x(cls[i].$2), base);
      c.drawRect(r, Paint()..color = accent.withValues(alpha: 0.25));
      c.drawRect(r, Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5);
      text(c, formatNumber(counts[i], digits: 4), Offset(r.center.dx, base - h - 14), center: true);
      text(c, formatNumber(cls[i].$1, digits: 4), Offset(x(cls[i].$1), base + 4), center: true);
    }
    text(c, formatNumber(cls.last.$2, digits: 4), Offset(x(cls.last.$2), base + 4), center: true);
  }
}

class _ScatterPainter extends _ChartPainter {
  final List<double> x, y;
  final double Function(double)? fit;
  _ScatterPainter(this.x, this.y, this.fit, super.theme);

  @override
  void paint(Canvas c, Size s) {
    var x0 = x.reduce(m.min), x1 = x.reduce(m.max), y0 = y.reduce(m.min), y1 = y.reduce(m.max);
    final dx = (x1 - x0) == 0 ? 1 : (x1 - x0), dy = (y1 - y0) == 0 ? 1 : (y1 - y0);
    x0 -= dx * 0.08;
    x1 += dx * 0.08;
    y0 -= dy * 0.12;
    y1 += dy * 0.12;
    Offset at(double a, double b) => Offset(36 + (a - x0) / (x1 - x0) * (s.width - 48), s.height - 24 - (b - y0) / (y1 - y0) * (s.height - 36));
    final axis = Paint()..color = ink;
    c.drawLine(Offset(36, s.height - 24), Offset(s.width - 8, s.height - 24), axis);
    c.drawLine(const Offset(36, 8), Offset(36, s.height - 24), axis);
    text(c, formatNumber(x0 + dx * 0.08, digits: 4), Offset(at(x0 + dx * 0.08, y0).dx, s.height - 20), center: true);
    text(c, formatNumber(x1 - dx * 0.08, digits: 4), Offset(at(x1 - dx * 0.08, y0).dx, s.height - 20), center: true);
    text(c, formatNumber(y1 - dy * 0.12, digits: 4), Offset(0, at(x0, y1 - dy * 0.12).dy - 6));
    text(c, formatNumber(y0 + dy * 0.12, digits: 4), Offset(0, at(x0, y0 + dy * 0.12).dy - 6));
    if (fit != null) {
      final path = Path();
      var started = false;
      for (var i = 0; i <= 200; i++) {
        final a = x0 + (x1 - x0) * i / 200;
        final b = fit!(a);
        if (!b.isFinite) {
          started = false;
          continue;
        }
        final p = at(a, b.clamp(y0 - 10 * dy, y1 + 10 * dy));
        if (!started) {
          path.moveTo(p.dx, p.dy);
          started = true;
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      c.save();
      c.clipRect(Rect.fromLTRB(36, 0, s.width, s.height - 24));
      c.drawPath(path, Paint()
        ..color = const Color(0xFFD9473A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2);
      c.restore();
    }
    for (var i = 0; i < x.length; i++) {
      c.drawCircle(at(x[i], y[i]), 4.5, Paint()..color = accent);
    }
  }
}
