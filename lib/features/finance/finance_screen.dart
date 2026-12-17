import 'dart:math' as m;

import 'package:flutter/material.dart';

import '../../math/numeric.dart';
import '../../math/printer.dart';
import '../../widgets/common.dart';

String money(double v, {int decimals = 2}) {
  if (!v.isFinite) return formatNumber(v);
  final neg = v < 0;
  final s = v.abs().toStringAsFixed(decimals);
  final parts = s.split('.');
  final buf = StringBuffer();
  final int0 = parts[0];
  for (var i = 0; i < int0.length; i++) {
    if (i > 0 && (int0.length - i) % 3 == 0) buf.write('\u202F');
    buf.write(int0[i]);
  }
  return '${neg ? '−' : ''}$buf${parts.length > 1 && decimals > 0 ? ',${parts[1]}' : ''}';
}

/// Mensualité constante d'un prêt.
double loanPayment(double principal, double annualRatePct, int months) {
  final i = annualRatePct / 100 / 12;
  if (i == 0) return principal / months;
  return principal * i / (1 - m.pow(1 + i, -months));
}

/// Valeur acquise avec versements périodiques (en fin de période).
double futureValue(double p0, double annualRatePct, double years, int perYear, double contribution) {
  final i = annualRatePct / 100 / perYear;
  final n = (years * perYear).round();
  if (i == 0) return p0 + contribution * n;
  return p0 * m.pow(1 + i, n) + contribution * (m.pow(1 + i, n) - 1) / i;
}

/// Taux de rendement interne d'une série de flux (période 0 en premier).
double? irr(List<double> flows) {
  double npv(double r) {
    var s = 0.0;
    for (var k = 0; k < flows.length; k++) {
      s += flows[k] / m.pow(1 + r, k);
    }
    return s;
  }

  final roots = findRoots(npv, -0.99, 10, samples: 4000);
  if (roots.isEmpty) return null;
  roots.sort((a, b) => a.abs().compareTo(b.abs()));
  return roots.first;
}

enum _Tab { interest, loan, percent, invest }

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  _Tab _tab = _Tab.interest;

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final labels = {
      _Tab.interest: (fr ? 'Épargne / intérêts' : 'Savings / interest', Icons.savings_outlined),
      _Tab.loan: (fr ? 'Emprunt' : 'Loan', Icons.account_balance_outlined),
      _Tab.percent: (fr ? 'Pourcentages / TVA' : 'Percent / VAT', Icons.percent),
      _Tab.invest: (fr ? 'VAN / TRI' : 'NPV / IRR', Icons.trending_up),
    };
    return ModuleScaffold(
      title: fr ? 'Finance' : 'Finance',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in _Tab.values)
              ChoiceChip(
                avatar: Icon(labels[t]!.$2, size: 18),
                label: Text(labels[t]!.$1),
                selected: _tab == t,
                onSelected: (_) => setState(() => _tab = t),
              ),
          ]),
          const SizedBox(height: 12),
          switch (_tab) {
            _Tab.interest => const _Interest(),
            _Tab.loan => const _Loan(),
            _Tab.percent => const _Percent(),
            _Tab.invest => const _Invest(),
          },
        ],
      ),
    );
  }
}

// ───────────────────────────── Épargne

class _Interest extends StatefulWidget {
  const _Interest();
  @override
  State<_Interest> createState() => _InterestState();
}

class _InterestState extends State<_Interest> {
  final _p = TextEditingController(text: '1000000');
  final _r = TextEditingController(text: '5');
  final _y = TextEditingController(text: '10');
  final _c = TextEditingController(text: '50000');
  int _perYear = 12;

  @override
  void dispose() {
    for (final c in [_p, _r, _y, _c]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final p = readNumber(_p.text), r = readNumber(_r.text), y = readNumber(_y.text), c = readNumber(_c.text) ?? 0;
    String? err;
    if (p == null || r == null || y == null) {
      err = fr ? 'Renseignez le capital, le taux et la durée.' : 'Enter capital, rate and duration.';
    } else if (y <= 0 || y > 200) {
      err = fr ? 'La durée doit être comprise entre 0 et 200 ans.' : 'Duration must be between 0 and 200 years.';
    }
    final points = <double>[];
    double? fv, invested;
    if (err == null) {
      for (var k = 0; k <= y!.ceil(); k++) {
        points.add(futureValue(p!, r!, m.min(k.toDouble(), y), _perYear, c));
      }
      fv = futureValue(p!, r!, y, _perYear, c);
      invested = p + c * (y * _perYear).round();
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionCard(
        title: fr ? 'Intérêts composés avec versements' : 'Compound interest with deposits',
        child: Column(children: [
          FieldGrid(children: [
            NumField(label: fr ? 'Capital initial' : 'Initial capital', controller: _p, onChanged: (_) => setState(() {})),
            NumField(label: fr ? 'Taux annuel (%)' : 'Annual rate (%)', controller: _r, onChanged: (_) => setState(() {})),
            NumField(label: fr ? 'Durée (années)' : 'Duration (years)', controller: _y, onChanged: (_) => setState(() {})),
            NumField(label: fr ? 'Versement par période' : 'Deposit per period', controller: _c, onChanged: (_) => setState(() {})),
          ]),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: [
              ButtonSegment(value: 1, label: Text(fr ? 'Annuel' : 'Yearly')),
              ButtonSegment(value: 4, label: Text(fr ? 'Trim.' : 'Quarterly')),
              ButtonSegment(value: 12, label: Text(fr ? 'Mensuel' : 'Monthly')),
            ],
            selected: {_perYear},
            onSelectionChanged: (s) => setState(() => _perYear = s.first),
          ),
        ]),
      ),
      if (err != null) ErrorNote(err),
      if (fv != null)
        SectionCard(
          title: fr ? 'Résultat' : 'Result',
          child: Column(children: [
            ResultRow(label: fr ? 'Valeur acquise' : 'Future value', value: money(fv), emphasize: true),
            ResultRow(label: fr ? 'Total versé' : 'Total deposited', value: money(invested!)),
            ResultRow(label: fr ? 'Intérêts gagnés' : 'Interest earned', value: money(fv - invested)),
            ResultRow(
              label: fr ? 'Taux effectif annuel' : 'Effective annual rate',
              value: '${formatNumber((m.pow(1 + r! / 100 / _perYear, _perYear) - 1) * 100, digits: 6)} %',
            ),
            ResultRow(label: fr ? 'Doublement (règle exacte)' : 'Doubling time', value: r > 0 ? '${formatNumber(m.log(2) / m.log(1 + r / 100), digits: 4)} ${fr ? 'ans' : 'years'}' : '—'),
            const SizedBox(height: 12),
            SizedBox(height: 180, child: _Bars(points, label: (k) => '${fr ? 'an' : 'yr'} $k')),
            StepsView([
              'Cₙ = C₀(1 + i)ⁿ + V·((1 + i)ⁿ − 1)/i',
              'i = ${formatNumber(r, digits: 6)} % / $_perYear = ${formatNumber(r / _perYear, digits: 6)} %',
              'n = ${(y! * _perYear).round()}',
            ]),
          ]),
        ),
    ]);
  }
}

// ───────────────────────────── Emprunt

class _Loan extends StatefulWidget {
  const _Loan();
  @override
  State<_Loan> createState() => _LoanState();
}

class _LoanState extends State<_Loan> {
  final _p = TextEditingController(text: '10000000');
  final _r = TextEditingController(text: '8');
  final _n = TextEditingController(text: '60');
  bool _showAll = false;

  @override
  void dispose() {
    for (final c in [_p, _r, _n]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final p = readNumber(_p.text), r = readNumber(_r.text), n = readNumber(_n.text);
    String? err;
    if (p == null || r == null || n == null) {
      err = fr ? 'Renseignez le montant, le taux et le nombre de mensualités.' : 'Enter amount, rate and number of payments.';
    } else if (p <= 0 || r < 0 || n < 1 || n != n.roundToDouble() || n > 1200) {
      err = fr ? 'Montant > 0, taux ≥ 0 et durée entière entre 1 et 1200 mois.' : 'Amount > 0, rate ≥ 0, whole duration from 1 to 1200 months.';
    }
    if (err != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_form(fr), ErrorNote(err)]);
    }
    final months = n!.toInt();
    final pay = loanPayment(p!, r!, months);
    final rows = <(int, double, double, double, double)>[];
    var bal = p;
    for (var k = 1; k <= months; k++) {
      final interest = bal * r / 100 / 12;
      final princ = pay - interest;
      bal = (bal - princ);
      if (k == months) bal = 0;
      rows.add((k, pay, interest, princ, bal));
    }
    final shown = _showAll ? rows : rows.take(12).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _form(fr),
      SectionCard(
        title: fr ? 'Résultat' : 'Result',
        child: Column(children: [
          ResultRow(label: fr ? 'Mensualité' : 'Monthly payment', value: money(pay), emphasize: true),
          ResultRow(label: fr ? 'Coût total' : 'Total paid', value: money(pay * months)),
          ResultRow(label: fr ? 'Coût du crédit (intérêts)' : 'Total interest', value: money(pay * months - p)),
          StepsView(['M = C·i / (1 − (1 + i)⁻ⁿ)', 'i = ${formatNumber(r / 12, digits: 6)} %', 'n = $months']),
        ]),
      ),
      SectionCard(
        title: fr ? 'Tableau d\'amortissement' : 'Amortization schedule',
        child: Column(children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 18,
              columns: [
                DataColumn(label: Text(fr ? 'Mois' : 'Month'), numeric: true),
                DataColumn(label: Text(fr ? 'Mensualité' : 'Payment'), numeric: true),
                DataColumn(label: Text(fr ? 'Intérêts' : 'Interest'), numeric: true),
                DataColumn(label: Text(fr ? 'Capital' : 'Principal'), numeric: true),
                DataColumn(label: Text(fr ? 'Restant dû' : 'Balance'), numeric: true),
              ],
              rows: [
                for (final row in shown)
                  DataRow(cells: [
                    DataCell(Text('${row.$1}')),
                    DataCell(Text(money(row.$2))),
                    DataCell(Text(money(row.$3))),
                    DataCell(Text(money(row.$4))),
                    DataCell(Text(money(row.$5))),
                  ]),
              ],
            ),
          ),
          if (rows.length > 12)
            TextButton(
              onPressed: () => setState(() => _showAll = !_showAll),
              child: Text(_showAll ? (fr ? 'Réduire' : 'Show less') : (fr ? 'Afficher les ${rows.length} mois' : 'Show all ${rows.length} months')),
            ),
        ]),
      ),
    ]);
  }

  Widget _form(bool fr) => SectionCard(
        title: fr ? 'Prêt à mensualités constantes' : 'Fixed-payment loan',
        child: FieldGrid(children: [
          NumField(label: fr ? 'Montant emprunté' : 'Amount', controller: _p, onChanged: (_) => setState(() {})),
          NumField(label: fr ? 'Taux annuel (%)' : 'Annual rate (%)', controller: _r, onChanged: (_) => setState(() {})),
          NumField(label: fr ? 'Durée (mois)' : 'Duration (months)', controller: _n, onChanged: (_) => setState(() {})),
        ]),
      );
}

// ───────────────────────────── Pourcentages

class _Percent extends StatefulWidget {
  const _Percent();
  @override
  State<_Percent> createState() => _PercentState();
}

class _PercentState extends State<_Percent> {
  final _a = TextEditingController(text: '25000');
  final _b = TextEditingController(text: '30000');
  final _t = TextEditingController(text: '19.25');
  final _pct = TextEditingController(text: '15');

  @override
  void dispose() {
    for (final c in [_a, _b, _t, _pct]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final a = readNumber(_a.text), b = readNumber(_b.text), t = readNumber(_t.text), pc = readNumber(_pct.text);
    void up(String _) => setState(() {});
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionCard(
        title: fr ? 'Valeurs' : 'Values',
        child: FieldGrid(children: [
          NumField(label: fr ? 'Valeur A (départ / HT)' : 'Value A (start / net)', controller: _a, onChanged: up),
          NumField(label: fr ? 'Valeur B (arrivée)' : 'Value B (end)', controller: _b, onChanged: up),
          NumField(label: fr ? 'Pourcentage p (%)' : 'Percent p (%)', controller: _pct, onChanged: up),
          NumField(label: fr ? 'Taux de TVA (%)' : 'VAT rate (%)', controller: _t, onChanged: up),
        ]),
      ),
      SectionCard(
        title: fr ? 'Résultats' : 'Results',
        child: Column(children: [
          if (a != null && b != null && a != 0) ...[
            ResultRow(label: fr ? 'Évolution de A à B' : 'Change from A to B', value: '${formatNumber((b - a) / a * 100, digits: 6)} %', emphasize: true),
            ResultRow(label: fr ? 'Coefficient multiplicateur' : 'Multiplier', value: formatNumber(b / a, digits: 8)),
            ResultRow(label: fr ? 'Évolution réciproque (B → A)' : 'Reverse change (B → A)', value: b != 0 ? '${formatNumber((a - b) / b * 100, digits: 6)} %' : '—'),
          ],
          if (a != null && b != null && b != 0) ResultRow(label: fr ? 'A représente … % de B' : 'A is … % of B', value: '${formatNumber(a / b * 100, digits: 6)} %'),
          if (a != null && pc != null) ...[
            ResultRow(label: fr ? 'p % de A' : 'p % of A', value: money(a * pc / 100)),
            ResultRow(label: fr ? 'A augmenté de p %' : 'A increased by p %', value: money(a * (1 + pc / 100))),
            ResultRow(label: fr ? 'A diminué de p %' : 'A decreased by p %', value: money(a * (1 - pc / 100))),
          ],
          if (a != null && t != null) ...[
            const Divider(),
            ResultRow(label: fr ? 'A HT → TTC' : 'A net → gross', value: money(a * (1 + t / 100)), emphasize: true),
            ResultRow(label: fr ? 'Montant de TVA' : 'VAT amount', value: money(a * t / 100)),
            ResultRow(label: fr ? 'A TTC → HT' : 'A gross → net', value: money(a / (1 + t / 100))),
          ],
        ]),
      ),
    ]);
  }
}

// ───────────────────────────── VAN / TRI

class _Invest extends StatefulWidget {
  const _Invest();
  @override
  State<_Invest> createState() => _InvestState();
}

class _InvestState extends State<_Invest> {
  final _flows = TextEditingController(text: '-1000000; 300000; 350000; 400000; 450000');
  final _rate = TextEditingController(text: '10');

  @override
  void dispose() {
    _flows.dispose();
    _rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final parts = _flows.text.split(RegExp(r'[;\n]+')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    final flows = <double>[];
    String? err;
    for (final s in parts) {
      final v = readNumber(s.replaceAll(' ', ''));
      if (v == null) {
        err = fr ? 'Flux illisible : « $s ». Séparez les flux par « ; ».' : 'Unreadable cash flow: "$s". Separate flows with ";".';
        break;
      }
      flows.add(v);
    }
    final r = readNumber(_rate.text);
    if (err == null && flows.length < 2) err = fr ? 'Entrez au moins deux flux (investissement initial négatif puis recettes).' : 'Enter at least two cash flows.';
    if (err == null && r == null) err = fr ? 'Taux d\'actualisation invalide.' : 'Invalid discount rate.';
    double? npv, rate, payback;
    if (err == null) {
      npv = 0;
      var cum = 0.0;
      for (var k = 0; k < flows.length; k++) {
        final d = flows[k] / m.pow(1 + r! / 100, k);
        npv = npv! + d;
        final prev = cum;
        cum += d;
        if (payback == null && prev < 0 && cum >= 0 && k > 0) payback = k - 1 + (-prev / d);
      }
      rate = irr(flows);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionCard(
        title: fr ? 'Projet d\'investissement' : 'Investment project',
        child: Column(children: [
          TextField(
            controller: _flows,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: fr ? 'Flux F₀; F₁; F₂ … (séparés par ;)' : 'Cash flows F₀; F₁; F₂ … (separated by ;)',
              border: const OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          NumField(label: fr ? 'Taux d\'actualisation (%)' : 'Discount rate (%)', controller: _rate, onChanged: (_) => setState(() {})),
        ]),
      ),
      if (err != null) ErrorNote(err),
      if (npv != null)
        SectionCard(
          title: fr ? 'Rentabilité' : 'Profitability',
          child: Column(children: [
            ResultRow(label: fr ? 'VAN' : 'NPV', value: money(npv), emphasize: true),
            ResultRow(label: fr ? 'TRI' : 'IRR', value: rate == null ? (fr ? 'aucun' : 'none') : '${formatNumber(rate * 100, digits: 6)} %'),
            ResultRow(label: fr ? 'Délai de récupération actualisé' : 'Discounted payback', value: payback == null ? (fr ? 'non atteint' : 'not reached') : '${formatNumber(payback, digits: 4)} ${fr ? 'périodes' : 'periods'}'),
            ResultRow(
              label: fr ? 'Décision' : 'Decision',
              value: npv >= 0 ? (fr ? 'Projet rentable (VAN ≥ 0)' : 'Profitable (NPV ≥ 0)') : (fr ? 'Projet non rentable (VAN < 0)' : 'Not profitable (NPV < 0)'),
            ),
            StepsView(['VAN = Σ Fₖ / (1 + t)ᵏ', fr ? 'TRI : taux t tel que VAN(t) = 0 (méthode de Brent)' : 'IRR: rate t such that NPV(t) = 0 (Brent method)']),
          ]),
        ),
    ]);
  }
}

class _Bars extends StatelessWidget {
  final List<double> values;
  final String Function(int) label;
  const _Bars(this.values, {required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(painter: _BarsPainter(values, scheme.primary, scheme.onSurface), size: Size.infinite);
  }
}

class _BarsPainter extends CustomPainter {
  final List<double> v;
  final Color color, fg;
  _BarsPainter(this.v, this.color, this.fg);

  @override
  void paint(Canvas canvas, Size size) {
    if (v.isEmpty) return;
    final maxV = v.reduce(m.max);
    if (maxV <= 0) return;
    final w = size.width / v.length;
    final paint = Paint()..color = color;
    for (var k = 0; k < v.length; k++) {
      final h = (v[k] / maxV).clamp(0.0, 1.0) * (size.height - 18);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(k * w + w * 0.15, size.height - 16 - h, w * 0.7, h), const Radius.circular(3)),
        paint..color = color.withValues(alpha: 0.45 + 0.55 * k / v.length),
      );
      if (v.length <= 16 || k % (v.length ~/ 8) == 0) {
        final tp = TextPainter(text: TextSpan(text: '$k', style: TextStyle(fontSize: 10, color: fg.withValues(alpha: 0.7))), textDirection: TextDirection.ltr)..layout();
        tp.paint(canvas, Offset(k * w + w / 2 - tp.width / 2, size.height - 13));
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.v != v || old.color != color;
}
