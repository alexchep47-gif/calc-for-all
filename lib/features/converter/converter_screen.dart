import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/settings.dart';
import '../../math/printer.dart';
import '../../math/units.dart';
import '../../widgets/common.dart';

/// Convertisseur d'unités (15 grandeurs) et de devises (base franc CFA,
/// taux modifiables hors ligne).
class ConverterScreen extends StatefulWidget {
  const ConverterScreen({super.key});

  @override
  State<ConverterScreen> createState() => _ConverterScreenState();
}

class _ConverterScreenState extends State<ConverterScreen> {
  int _tab = 0;
  UnitCategory _cat = unitCategories.first;
  late Unit _from = _cat.units.first, _to = _cat.units[1];
  final _value = TextEditingController(text: '1');
  final _amount = TextEditingController(text: '10000');
  String _cFrom = 'XAF', _cTo = 'EUR';
  late Map<String, double> _rates;

  static const _fixed = {'XAF', 'XOF', 'EUR'}; // parités fixes

  @override
  void initState() {
    super.initState();
    _rates = Map.of(defaultCurrencyRates);
    final saved = context.read<Settings>().getString('currency_rates');
    if (saved != null) {
      try {
        final j = jsonDecode(saved) as Map<String, dynamic>;
        for (final e in j.entries) {
          if (_rates.containsKey(e.key) && !_fixed.contains(e.key)) _rates[e.key] = (e.value as num).toDouble();
        }
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _value.dispose();
    _amount.dispose();
    super.dispose();
  }

  String _fmt(double v) => formatNumber(v, digits: 10);

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    return ModuleScaffold(
      title: fr ? 'Convertisseur' : 'Converter',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<int>(
            segments: [
              ButtonSegment(value: 0, label: Text(fr ? 'Unités' : 'Units'), icon: const Icon(Icons.straighten_rounded)),
              ButtonSegment(value: 1, label: Text(fr ? 'Devises' : 'Currencies'), icon: const Icon(Icons.payments_outlined)),
            ],
            selected: {_tab},
            onSelectionChanged: (v) => setState(() => _tab = v.first),
          ),
          const SizedBox(height: 12),
          if (_tab == 0) ..._units(fr) else ..._currencies(fr),
        ],
      ),
    );
  }

  List<Widget> _units(bool fr) {
    final v = readNumber(_value.text);
    final theme = Theme.of(context);
    return [
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in unitCategories)
                  ChoiceChip(
                    label: Text(c.name(fr)),
                    selected: c == _cat,
                    onSelected: (_) => setState(() {
                      _cat = c;
                      _from = c.units.first;
                      _to = c.units[1];
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            NumField(label: fr ? 'Valeur' : 'Value', controller: _value, onChanged: (_) => setState(() {})),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _unitDrop(_from, (u) => setState(() => _from = u), fr ? 'De' : 'From')),
                IconButton(
                  tooltip: fr ? 'Inverser' : 'Swap',
                  icon: const Icon(Icons.swap_horiz_rounded),
                  onPressed: () => setState(() {
                    final t = _from;
                    _from = _to;
                    _to = t;
                  }),
                ),
                Expanded(child: _unitDrop(_to, (u) => setState(() => _to = u), fr ? 'Vers' : 'To')),
              ],
            ),
            const SizedBox(height: 16),
            if (v == null)
              ErrorNote(fr ? 'Valeur invalide' : 'Invalid value', hint: fr ? 'Exemples : 12.5, 1/3, 2e3' : 'Examples: 12.5, 1/3, 2e3')
            else
              ResultRow(label: _to.name(fr), value: _fmt(convert(v, _from, _to)), emphasize: true),
          ],
        ),
      ),
      if (v != null)
        SectionCard(
          title: fr ? 'Toutes les unités' : 'All units',
          child: Column(children: [
            for (final u in _cat.units)
              ResultRow(label: u.name(fr), value: _fmt(convert(v, _from, u))),
          ]),
        ),
      Text(
        fr ? 'Facteurs de conversion exacts du Système international.' : 'Exact SI conversion factors.',
        style: theme.textTheme.bodySmall,
      ),
    ];
  }

  Widget _unitDrop(Unit u, ValueChanged<Unit> on, String label) {
    final fr = isFr(context);
    return DropdownButtonFormField<String>(
      key: ValueKey('${_cat.id}${u.id}$label'),
      initialValue: u.id,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [for (final x in _cat.units) DropdownMenuItem(value: x.id, child: Text(x.name(fr), overflow: TextOverflow.ellipsis))],
      onChanged: (id) => on(_cat.units.firstWhere((x) => x.id == id)),
    );
  }

  List<Widget> _currencies(bool fr) {
    final amount = readNumber(_amount.text);
    final codes = _rates.keys.toList();
    double conv(double a, String from, String to) => a * _rates[from]! / _rates[to]!;
    return [
      SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NumField(label: fr ? 'Montant' : 'Amount', controller: _amount, onChanged: (_) => setState(() {})),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _curDrop(_cFrom, codes, (c) => setState(() => _cFrom = c), fr ? 'De' : 'From')),
              IconButton(
                tooltip: fr ? 'Inverser' : 'Swap',
                icon: const Icon(Icons.swap_horiz_rounded),
                onPressed: () => setState(() {
                  final t = _cFrom;
                  _cFrom = _cTo;
                  _cTo = t;
                }),
              ),
              Expanded(child: _curDrop(_cTo, codes, (c) => setState(() => _cTo = c), fr ? 'Vers' : 'To')),
            ]),
            const SizedBox(height: 16),
            if (amount == null)
              ErrorNote(fr ? 'Montant invalide' : 'Invalid amount')
            else
              ResultRow(
                label: '${_fmtAmount(amount)} $_cFrom =',
                value: '${_fmtAmount(conv(amount, _cFrom, _cTo))} $_cTo',
                emphasize: true,
              ),
            ResultRow(label: fr ? 'Taux' : 'Rate', value: '1 $_cFrom = ${_fmt(conv(1, _cFrom, _cTo))} $_cTo'),
          ],
        ),
      ),
      SectionCard(
        title: fr ? 'Taux (XAF pour 1 unité)' : 'Rates (XAF per unit)',
        trailing: TextButton(
          onPressed: () => setState(() {
            _rates = Map.of(defaultCurrencyRates);
            context.read<Settings>().setString('currency_rates', jsonEncode(_rates));
          }),
          child: Text(fr ? 'Réinitialiser' : 'Reset'),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              fr
                  ? 'Parités fixes : 1 EUR = 655,957 XAF = 655,957 XOF. Les autres taux sont indicatifs : touchez-les pour les mettre à jour (l\'application fonctionne hors ligne).'
                  : 'Fixed pegs: 1 EUR = 655.957 XAF = 655.957 XOF. Other rates are indicative: tap to update them (the app works offline).',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            for (final c in codes)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('$c — ${currencyNames[c] ?? c}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(_fmt(_rates[c]!)),
                  const SizedBox(width: 4),
                  Icon(_fixed.contains(c) ? Icons.lock_outline : Icons.edit_outlined, size: 18),
                ]),
                onTap: _fixed.contains(c) ? null : () => _editRate(c, fr),
              ),
          ],
        ),
      ),
    ];
  }

  String _fmtAmount(double v) {
    // séparateur de milliers lisible
    final s = v.abs() >= 1e15 ? formatNumber(v) : v.toStringAsFixed(v.abs() >= 100 ? 2 : 4);
    if (s.contains('e') || s.contains('×')) return s;
    final parts = s.split('.');
    final ip = parts[0].replaceAll('-', '');
    final buf = StringBuffer();
    for (var i = 0; i < ip.length; i++) {
      if (i > 0 && (ip.length - i) % 3 == 0) buf.write(' ');
      buf.write(ip[i]);
    }
    var dec = parts.length > 1 ? parts[1].replaceFirst(RegExp(r'0+$'), '') : '';
    return '${v < 0 ? '−' : ''}$buf${dec.isEmpty ? '' : '.$dec'}';
  }

  Widget _curDrop(String v, List<String> codes, ValueChanged<String> on, String label) => DropdownButtonFormField<String>(
        key: ValueKey('$v$label'),
        initialValue: v,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final c in codes) DropdownMenuItem(value: c, child: Text('$c · ${currencyNames[c] ?? ''}', overflow: TextOverflow.ellipsis))],
        onChanged: (c) => on(c!),
      );

  Future<void> _editRate(String code, bool fr) async {
    final tc = TextEditingController(text: _fmt(_rates[code]!));
    final r = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(fr ? 'Taux $code' : '$code rate'),
        content: TextField(
          controller: tc,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: fr ? 'XAF pour 1 $code' : 'XAF per 1 $code'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(fr ? 'Annuler' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, readNumber(tc.text)), child: const Text('OK')),
        ],
      ),
    );
    tc.dispose();
    if (r != null && r > 0 && mounted) {
      setState(() => _rates[code] = r);
      context.read<Settings>().setString('currency_rates', jsonEncode(_rates));
    } else if (r != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(fr ? 'Le taux doit être strictement positif.' : 'Rate must be positive.')));
    }
  }
}
