import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/settings.dart';

/// Touche : libellé affiché, texte inséré, recul du curseur après insertion.
class MKey {
  final String label;
  final String insert;
  final int back; // nombre de caractères à reculer après insertion
  final int flex;
  final MKeyKind kind;
  const MKey(this.label, [String? insert, this.back = 0, this.flex = 1, this.kind = MKeyKind.normal])
      : insert = insert ?? label;
}

enum MKeyKind { normal, digit, op, action, accent }

/// Clavier mathématique (pavé numérique, fonctions, lettres) qui écrit
/// dans un [TextEditingController] à la position du curseur.
class MathKeyboard extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback? onSubmit;
  final VoidCallback? onChanged;
  final List<MKey>? extraKeys;
  final bool showAns;
  const MathKeyboard({
    super.key,
    required this.controller,
    this.onSubmit,
    this.onChanged,
    this.extraKeys,
    this.showAns = false,
  });

  @override
  State<MathKeyboard> createState() => _MathKeyboardState();
}

class _MathKeyboardState extends State<MathKeyboard> {
  int page = 0;
  bool shift = false;

  TextEditingController get c => widget.controller;

  void _insert(String text, [int back = 0]) {
    if (context.read<Settings>().haptics) HapticFeedback.selectionClick();
    final v = c.value;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    final newText = v.text.replaceRange(sel.start, sel.end, text);
    final pos = sel.start + text.length - back;
    c.value = TextEditingValue(text: newText, selection: TextSelection.collapsed(offset: pos));
    widget.onChanged?.call();
  }

  void _backspace() {
    if (context.read<Settings>().haptics) HapticFeedback.selectionClick();
    final v = c.value;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    if (sel.start != sel.end) {
      c.value = TextEditingValue(
          text: v.text.replaceRange(sel.start, sel.end, ''),
          selection: TextSelection.collapsed(offset: sel.start));
    } else if (sel.start > 0) {
      // supprime un nom de fonction entier « sin( »
      final before = v.text.substring(0, sel.start);
      final mm = RegExp(r'(asin|acos|atan|sinh|cosh|tanh|sin|cos|tan|ln|log|sqrt|cbrt|abs|exp|nCr|nPr|floor|ceil|root|log_\d+)\($').firstMatch(before);
      final len = mm != null ? mm[0]!.length : 1;
      final start = sel.start - len;
      c.value = TextEditingValue(
          text: v.text.replaceRange(start, sel.start, ''),
          selection: TextSelection.collapsed(offset: start));
    }
    widget.onChanged?.call();
  }

  void _move(int d) {
    final v = c.value;
    final p = (v.selection.isValid ? v.selection.baseOffset : v.text.length) + d;
    c.selection = TextSelection.collapsed(offset: p.clamp(0, v.text.length));
  }

  void _clear() {
    c.clear();
    widget.onChanged?.call();
  }

  List<List<MKey>> get _basic => [
        [
          const MKey('x', 'x', 0, 1, MKeyKind.accent),
          const MKey('y', 'y', 0, 1, MKeyKind.accent),
          const MKey('a²', '^2'),
          const MKey('aᵇ', '^'),
          const MKey('7', '7', 0, 1, MKeyKind.digit),
          const MKey('8', '8', 0, 1, MKeyKind.digit),
          const MKey('9', '9', 0, 1, MKeyKind.digit),
          const MKey('÷', '/', 0, 1, MKeyKind.op),
        ],
        [
          const MKey('(', '('),
          const MKey(')', ')'),
          const MKey('√', 'sqrt()', 1),
          const MKey('π', 'π'),
          const MKey('4', '4', 0, 1, MKeyKind.digit),
          const MKey('5', '5', 0, 1, MKeyKind.digit),
          const MKey('6', '6', 0, 1, MKeyKind.digit),
          const MKey('×', '*', 0, 1, MKeyKind.op),
        ],
        [
          const MKey('|a|', 'abs()', 1),
          const MKey(','),
          const MKey('≤', '<='),
          const MKey('≥', '>='),
          const MKey('1', '1', 0, 1, MKeyKind.digit),
          const MKey('2', '2', 0, 1, MKeyKind.digit),
          const MKey('3', '3', 0, 1, MKeyKind.digit),
          const MKey('−', '-', 0, 1, MKeyKind.op),
        ],
        [
          if (widget.showAns) const MKey('ans') else const MKey('e'),
          const MKey('<'),
          const MKey('>'),
          const MKey('='),
          const MKey('0', '0', 0, 1, MKeyKind.digit),
          const MKey('.', '.', 0, 1, MKeyKind.digit),
          const MKey('(−)', '-', 0, 1, MKeyKind.digit),
          const MKey('+', '+', 0, 1, MKeyKind.op),
        ],
      ];

  List<List<MKey>> get _functions => [
        [
          const MKey('sin', 'sin()', 1),
          const MKey('cos', 'cos()', 1),
          const MKey('tan', 'tan()', 1),
          const MKey('ln', 'ln()', 1),
          const MKey('log', 'log()', 1),
          const MKey('eˣ', 'e^()', 1),
          const MKey('10ˣ', '10^()', 1),
          const MKey('n!', '!'),
        ],
        [
          const MKey('sin⁻¹', 'asin()', 1),
          const MKey('cos⁻¹', 'acos()', 1),
          const MKey('tan⁻¹', 'atan()', 1),
          const MKey('ⁿ√', 'root(,)', 2),
          const MKey('∛', 'cbrt()', 1),
          const MKey('logₐ', 'log_2()', 1),
          const MKey('%'),
          const MKey('°'),
        ],
        [
          const MKey('sinh', 'sinh()', 1),
          const MKey('cosh', 'cosh()', 1),
          const MKey('tanh', 'tanh()', 1),
          const MKey('nCr', 'nCr(,)', 2),
          const MKey('nPr', 'nPr(,)', 2),
          const MKey('pgcd', 'gcd(,)', 2),
          const MKey('ppcm', 'lcm(,)', 2),
          const MKey('mod', 'mod(,)', 2),
        ],
        [
          const MKey('Σ', 'sum(,n,1,10)', 9),
          const MKey('∫', 'int(,x,0,1)', 7),
          const MKey('d/dx', 'diff(,x,1)', 5),
          const MKey('⌊x⌋', 'floor()', 1),
          const MKey('θ'),
          const MKey('t'),
          const MKey('i'),
          const MKey('{ }', '{}', 1),
        ],
      ];

  List<List<MKey>> get _letters {
    const rows = ['azertyuiop', 'qsdfghjklm', 'wxcvbn'];
    return [
      for (final r in rows)
        [for (final ch in r.split('')) MKey(shift ? ch.toUpperCase() : ch)],
      [
        const MKey('α'),
        const MKey('β'),
        const MKey('λ'),
        const MKey('μ'),
        const MKey('σ'),
        const MKey('_', '_'),
        const MKey("f'", "'"),
        const MKey('[ ]', '[]', 1),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fr = context.watch<Settings>().fr;
    final rows = switch (page) { 0 => _basic, 1 => _functions, _ => _letters };
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  _tab('123', 0),
                  _tab('f(x)', 1),
                  _tab('abc', 2),
                  if (page == 2)
                    _actionKey(Icons.keyboard_capslock_rounded, fr ? 'Majuscules' : 'Shift',
                        () => setState(() => shift = !shift), selected: shift),
                  const Spacer(),
                  _actionKey(Icons.chevron_left_rounded, fr ? 'Curseur à gauche' : 'Cursor left', () => _move(-1)),
                  _actionKey(Icons.chevron_right_rounded, fr ? 'Curseur à droite' : 'Cursor right', () => _move(1)),
                  _actionKey(Icons.backspace_outlined, fr ? 'Effacer' : 'Backspace', _backspace,
                      onLong: _clear),
                ],
              ),
              const SizedBox(height: 4),
              for (final r in rows)
                Row(children: [for (final k in r) _key(k)]),
              Row(
                children: [
                  if (widget.extraKeys != null) for (final k in widget.extraKeys!) _key(k),
                  Expanded(
                    flex: 3,
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: SizedBox(
                        height: 46,
                        child: FilledButton(
                          onPressed: widget.onSubmit,
                          style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                          child: Semantics(
                            label: fr ? 'Valider' : 'Enter',
                            child: const Icon(Icons.keyboard_return_rounded),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(String label, int p) {
    final sel = page == p;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: SizedBox(
        height: 40,
        child: TextButton(
          style: TextButton.styleFrom(
            backgroundColor: sel ? cs.primary.withValues(alpha: 0.16) : Colors.transparent,
            foregroundColor: sel ? cs.primary : cs.onSurface,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(44, 40), // cible tactile ≥ 44 px sans débordement sur petit écran
          ),
          onPressed: () => setState(() => page = p),
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  Widget _actionKey(IconData icon, String tip, VoidCallback onTap, {VoidCallback? onLong, bool selected = false}) {
    return Tooltip(
      message: tip,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        onLongPress: onLong,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: selected
              ? BoxDecoration(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10))
              : null,
          child: Icon(icon, size: 22, semanticLabel: tip),
        ),
      ),
    );
  }

  Widget _key(MKey k) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = switch (k.kind) {
      MKeyKind.digit => cs.surface,
      MKeyKind.op => cs.surface,
      MKeyKind.accent => cs.primary.withValues(alpha: dark ? 0.22 : 0.10),
      _ => dark ? cs.surfaceContainerHighest.withValues(alpha: 0.6) : const Color(0xFFDCE0E6),
    };
    final fg = k.kind == MKeyKind.op || k.kind == MKeyKind.accent ? cs.primary : cs.onSurface;
    return Expanded(
      flex: k.flex,
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _insert(k.insert, k.back),
            child: SizedBox(
              height: 46,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    k.label,
                    style: TextStyle(
                      fontSize: k.kind == MKeyKind.digit ? 20 : 17,
                      fontWeight: k.kind == MKeyKind.digit ? FontWeight.w500 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
