import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/history.dart';
import '../../math/arith.dart';
import '../../math/units.dart' show convertBase;
import '../../core/settings.dart';
import '../../widgets/common.dart';

/// Arithmétique : nombres premiers et factorisation, PGCD / PPCM avec
/// Euclide et Bézout, congruences, bases de numération.
class ArithmeticScreen extends StatefulWidget {
  const ArithmeticScreen({super.key});

  @override
  State<ArithmeticScreen> createState() => _ArithmeticScreenState();
}

class _ArithmeticScreenState extends State<ArithmeticScreen> {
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
  final _n = TextEditingController(text: '360');
  final _a = TextEditingController(text: '252');
  final _b = TextEditingController(text: '198');
  final _m = TextEditingController(text: '7');
  final _baseIn = TextEditingController(text: '255');
  int _from = 10, _to = 2;
  Widget? _out;
  String? _error;

  @override
  void dispose() {
    for (final c in [_n, _a, _b, _m, _baseIn]) {
      c.dispose();
    }
    super.dispose();
  }

  BigInt? _big(TextEditingController c) => BigInt.tryParse(c.text.trim().replaceAll(' ', '').replaceAll('−', '-'));

  void _run() {
    final fr = context.read<Settings>().fr;
    final hist = context.read<HistoryStore>();
    setState(() {
      _error = null;
      _out = null;
      switch (_tab) {
        case 0:
          final n = _big(_n);
          if (n == null || n < BigInt.one) {
            _error = fr ? 'Entrez un entier naturel non nul.' : 'Enter a positive integer.';
            return;
          }
          if (n.bitLength > 200) {
            _error = fr ? 'Nombre trop grand (60 chiffres maximum).' : 'Number too large (60 digits max).';
            return;
          }
          final f = factorize(n);
          final prime = isProbablePrime(n);
          final ds = n.bitLength <= 64 ? divisors(n) : <BigInt>[];
          final sum = ds.fold(BigInt.zero, (a, b) => a + b);
          if (!_auto) hist.add('arithmetic', n.toString(), formatFactorization(f));
          _out = SectionCard(
            title: fr ? 'Résultat' : 'Result',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ResultRow(label: fr ? 'Premier ?' : 'Prime?', value: prime ? (fr ? 'oui' : 'yes') : (fr ? 'non' : 'no'), emphasize: true),
                ResultRow(label: fr ? 'Décomposition' : 'Factorization', value: n == BigInt.one ? '1' : formatFactorization(f)),
                if (ds.isNotEmpty) ...[
                  ResultRow(label: fr ? 'Nb de diviseurs' : 'Number of divisors', value: '${ds.length}'),
                  ResultRow(label: fr ? 'Diviseurs' : 'Divisors', value: ds.length <= 200 ? ds.join(', ') : '${ds.take(200).join(', ')}…'),
                  ResultRow(label: fr ? 'Somme des diviseurs' : 'Sum of divisors', value: '$sum'),
                  if (sum - n == n) ResultRow(label: '', value: fr ? 'Nombre parfait !' : 'Perfect number!'),
                ],
                ResultRow(label: 'φ(n) (Euler)', value: '${eulerPhi(n)}'),
              ],
            ),
          );
        case 1:
          final a = _big(_a), b = _big(_b);
          if (a == null || b == null || (a == BigInt.zero && b == BigInt.zero)) {
            _error = fr ? 'Entrez deux entiers (non tous deux nuls).' : 'Enter two integers (not both zero).';
            return;
          }
          final (g, steps) = euclid(a, b);
          final (_, u, v) = bezout(a, b);
          final l = g == BigInt.zero ? BigInt.zero : (a * b).abs() ~/ g;
          if (!_auto) hist.add('arithmetic', 'pgcd($a, $b)', '$g');
          _out = SectionCard(
            title: fr ? 'Résultat' : 'Result',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ResultRow(label: fr ? 'PGCD' : 'GCD', value: '$g', emphasize: true),
                ResultRow(label: fr ? 'PPCM' : 'LCM', value: '$l'),
                ResultRow(label: 'Bézout', value: '$a × ($u) + $b × ($v) = $g'),
                if (g == BigInt.one) ResultRow(label: '', value: fr ? '$a et $b sont premiers entre eux.' : '$a and $b are coprime.'),
                StepsView(steps, title: fr ? 'Algorithme d\'Euclide' : 'Euclidean algorithm', initiallyExpanded: true),
              ],
            ),
          );
        case 2:
          final a = _big(_a), m = _big(_m);
          if (a == null || m == null || m < BigInt.two) {
            _error = fr ? 'Entrez un entier a et un modulo m ≥ 2.' : 'Enter an integer a and a modulus m ≥ 2.';
            return;
          }
          final inv = modInverse(a, m);
          final r = a % m;
          final e = _big(_b);
          _out = SectionCard(
            title: fr ? 'Congruences' : 'Congruences',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ResultRow(label: 'a mod m', value: '$a ≡ $r [$m]', emphasize: true),
                ResultRow(
                  label: fr ? 'Inverse de a mod m' : 'Inverse of a mod m',
                  value: inv == null ? (fr ? 'n\'existe pas (pgcd(a, m) ≠ 1)' : 'does not exist (gcd(a, m) ≠ 1)') : '$inv  ($a × $inv ≡ 1 [$m])',
                ),
                if (e != null && e >= BigInt.zero)
                  ResultRow(label: 'a^b mod m', value: '${a.modPow(e, m)}  (b = $e)'),
              ],
            ),
          );
        case 3:
          try {
            final r = convertBase(_baseIn.text, _from, _to);
            if (!_auto) hist.add('arithmetic', '${_baseIn.text} (base $_from) → base $_to', r);
            final all = {
              for (final b in [2, 8, 10, 16]) b: convertBase(_baseIn.text, _from, b),
            };
            _out = SectionCard(
              title: fr ? 'Conversion' : 'Conversion',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ResultRow(label: '${fr ? 'Base' : 'Base'} $_to', value: r, emphasize: true),
                  const Divider(),
                  for (final e in all.entries) ResultRow(label: '${fr ? 'Base' : 'Base'} ${e.key}', value: e.value),
                ],
              ),
            );
          } on FormatException catch (e) {
            _error = fr ? 'Nombre invalide : ${e.message}' : 'Invalid number: ${e.message}';
          }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final tabs = [fr ? 'Premiers' : 'Primes', fr ? 'PGCD / PPCM' : 'GCD / LCM', fr ? 'Modulo' : 'Modular', fr ? 'Bases' : 'Bases'];
    return ModuleScaffold(
      title: fr ? 'Arithmétique' : 'Number theory',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<int>(
              segments: [for (var i = 0; i < tabs.length; i++) ButtonSegment(value: i, label: Text(tabs[i]))],
              selected: {_tab},
              onSelectionChanged: (v) => setState(() {
                _tab = v.first;
                _out = null;
                _error = null;
              }),
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_tab == 0) _intField(_n, 'n'),
                if (_tab == 1) FieldGrid(children: [_intField(_a, 'a'), _intField(_b, 'b')]),
                if (_tab == 2) FieldGrid(children: [_intField(_a, 'a'), _intField(_m, 'm'), _intField(_b, fr ? 'b (exposant, optionnel)' : 'b (exponent, optional)')]),
                if (_tab == 3) ...[
                  TextField(
                    controller: _baseIn,
                    decoration: InputDecoration(labelText: fr ? 'Nombre (ex. FF, 101.01)' : 'Number (e.g. FF, 101.01)'),
                    onSubmitted: (_) => _run(),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: _baseDrop(fr ? 'De la base' : 'From base', _from, (v) => setState(() => _from = v))),
                    IconButton(
                      tooltip: fr ? 'Inverser' : 'Swap',
                      icon: const Icon(Icons.swap_horiz_rounded),
                      onPressed: () => setState(() {
                        final t = _from;
                        _from = _to;
                        _to = t;
                      }),
                    ),
                    Expanded(child: _baseDrop(fr ? 'Vers la base' : 'To base', _to, (v) => setState(() => _to = v))),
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

  Widget _intField(TextEditingController c, String label) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(signed: true),
        decoration: InputDecoration(labelText: label),
        onSubmitted: (_) => _run(),
      );

  Widget _baseDrop(String label, int v, ValueChanged<int> on) => DropdownButtonFormField<int>(
        isExpanded: true,
        key: ValueKey('$label$v'),
        initialValue: v,
        decoration: InputDecoration(labelText: label),
        items: [for (var b = 2; b <= 36; b++) DropdownMenuItem(value: b, child: Text('$b${b == 2 ? ' (binaire)' : b == 8 ? ' (octal)' : b == 10 ? ' (décimal)' : b == 16 ? ' (hexa)' : ''}'))],
        onChanged: (x) => on(x!),
      );
}
