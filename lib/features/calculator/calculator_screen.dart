import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/history.dart';
import '../../core/modules.dart';
import '../../core/settings.dart';
import '../../math/printer.dart';
import '../../widgets/common.dart';
import '../../widgets/math_keyboard.dart';
import 'calc_engine.dart';

/// Calculatrice scientifique : résultat en direct, formes exactes,
/// mémoire de variables, ans, historique de session.
class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _Tape {
  final String input;
  final CalcResult r;
  _Tape(this.input, this.r);
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  final _engine = CalcEngine();
  final _scroll = ScrollController();
  final List<_Tape> _tape = [];
  CalcResult _live = const CalcResult();
  bool _showExact = true;
  bool _argsRead = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_argsRead) {
      _argsRead = true;
      final a = ModalRoute.of(context)?.settings.arguments;
      if (a is String && a.isNotEmpty) {
        _ctrl.text = a;
        _ctrl.selection = TextSelection.collapsed(offset: a.length);
        _update();
      }
      _showExact = context.read<Settings>().exactResults;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _update() {
    final s = context.read<Settings>();
    // on n'enregistre pas l'affectation pendant la saisie
    final saved = Map<String, double>.from(_engine.vars);
    final r = _engine.run(_ctrl.text, degrees: s.degrees, digits: s.digits);
    _engine.vars
      ..clear()
      ..addAll(saved);
    setState(() => _live = r);
  }

  void _submit() {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    final s = context.read<Settings>();
    final r = _engine.run(text, degrees: s.degrees, digits: s.digits);
    if (r.error != null) {
      setState(() => _live = r);
      if (s.haptics) HapticFeedback.heavyImpact();
      return;
    }
    if (r.value != null) _engine.ans = r.value;
    final main = r.main(_showExact);
    context.read<HistoryStore>().add('calculator', text, main);
    setState(() {
      _tape.add(_Tape(text, r));
      _ctrl.clear();
      _live = const CalcResult();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200), curve: Curves.easeInOut);
      }
    });
  }

  void _insert(String t) {
    final v = _ctrl.value;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    final nt = v.text.replaceRange(sel.start, sel.end, t);
    _ctrl.value = TextEditingValue(text: nt, selection: TextSelection.collapsed(offset: sel.start + t.length));
    _update();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final fr = s.fr;
    final theme = Theme.of(context);
    final mobile = theme.platform == TargetPlatform.android || theme.platform == TargetPlatform.iOS;

    return Scaffold(
      appBar: AppBar(
        title: Text(fr ? 'Calculatrice' : 'Calculator'),
        actions: [
          if (MediaQuery.sizeOf(context).width >= 480)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: false, label: Text('RAD')),
                  ButtonSegment(value: true, label: Text('DEG')),
                ],
                selected: {s.degrees},
                onSelectionChanged: (v) {
                  s.setDegrees(v.first);
                  _update();
                },
              ),
            )
          else
            // Petit écran : un seul bouton bascule, même fonction
            TextButton(
              onPressed: () {
                s.setDegrees(!s.degrees);
                _update();
              },
              child: Text(s.degrees ? 'DEG' : 'RAD', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          IconButton(
            tooltip: fr ? 'Forme exacte / décimale' : 'Exact / decimal',
            isSelected: _showExact,
            icon: const Text('≈', style: TextStyle(fontSize: 22)),
            selectedIcon: const Text('a/b', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            onPressed: () => setState(() => _showExact = !_showExact),
          ),
          IconButton(
            tooltip: fr ? 'Historique' : 'History',
            icon: const Icon(Icons.history_rounded),
            onPressed: () => Navigator.pushNamed(context, Routes.history),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                Expanded(
                  child: _tape.isEmpty && _engine.vars.isEmpty
                      ? _emptyHint(fr, theme)
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          itemCount: _tape.length + (_engine.vars.isEmpty ? 0 : 1),
                          itemBuilder: (context, i) {
                            if (i == 0 && _engine.vars.isNotEmpty) return _vars(fr, theme);
                            final t = _tape[i - (_engine.vars.isEmpty ? 0 : 1)];
                            return _tapeTile(t, fr, theme);
                          },
                        ),
                ),
                _inputArea(fr, theme, mobile),
                MathKeyboard(
                  controller: _ctrl,
                  showAns: _engine.ans != null,
                  onChanged: _update,
                  onSubmit: _submit,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyHint(bool fr, ThemeData theme) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.calculate_outlined, size: 48, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(
              fr
                  ? 'Saisissez un calcul. Résultats exacts : fractions, racines, π.\nMémoire : « a = 5 » puis « 2a ». Dernier résultat : ans.'
                  : 'Type a calculation. Exact results: fractions, roots, π.\nMemory: “a = 5” then “2a”. Last result: ans.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            ExampleChips(
              examples: const ['1/3 + 1/6', '√8 + √18', 'sin(π/3)', '(1+i)^8', '10!', '(x+1)^3', 'log_2(1024)', 'nCr(10,3)'],
              onPick: (e) {
                _ctrl.text = e;
                _ctrl.selection = TextSelection.collapsed(offset: e.length);
                _update();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _vars(bool fr, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final e in _engine.vars.entries)
            InputChip(
              label: Text('${e.key} = ${exactForm(e.value)}'),
              onPressed: () => _insert(e.key),
              onDeleted: () => setState(() => _engine.vars.remove(e.key)),
              deleteButtonTooltipMessage: fr ? 'Oublier' : 'Forget',
            ),
        ],
      ),
    );
  }

  Widget _tapeTile(_Tape t, bool fr, ThemeData theme) {
    final r = t.r;
    final main = r.main(_showExact);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _insert(r.value != null ? 'ans' : main),
      onLongPress: () {
        Clipboard.setData(ClipboardData(text: main));
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(fr ? 'Copié !' : 'Copied!')));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: r.tex != null
                  ? MathView(
                      r.assigned != null ? '${r.assigned} = ${r.tex}' : r.tex!,
                      fallback: t.input,
                      fontSize: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    )
                  : Text(t.input),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: SelectableText('= $main',
                      textAlign: TextAlign.right,
                      style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
                ),
                CopyButton(text: main),
              ],
            ),
            if (_showExact && r.exact != null && r.decimal != null && r.exact != r.decimal && r.symbolic == null)
              Text('≈ ${r.decimal}', style: theme.textTheme.bodySmall),
            const Divider(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _inputArea(bool fr, ThemeData theme, bool mobile) {
    final r = _live;
    final err = r.error;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.enter): _submit,
              const SingleActivator(LogicalKeyboardKey.numpadEnter): _submit,
            },
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              autofocus: !mobile,
              keyboardType: mobile ? TextInputType.none : TextInputType.text,
              showCursor: true,
              autocorrect: false,
              enableSuggestions: false,
              textAlign: TextAlign.right,
              style: theme.textTheme.headlineSmall,
              decoration: InputDecoration(
                hintText: fr ? 'Calcul…' : 'Expression…',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                suffixIcon: _ctrl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: fr ? 'Effacer' : 'Clear',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _ctrl.clear();
                          _update();
                        },
                      ),
              ),
              onChanged: (_) => _update(),
              onSubmitted: (_) => _submit(),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeInOut,
            child: err != null && _ctrl.text.trim().isNotEmpty
                ? Align(
                    alignment: Alignment.centerRight,
                    child: Text(err.message(fr),
                        style: TextStyle(color: theme.colorScheme.error, fontSize: 13), textAlign: TextAlign.right),
                  )
                : (r.ok
                    ? Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 12,
                          children: [
                            Text('= ${r.main(_showExact)}',
                                style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary)),
                            if (r.periodic != null)
                              Text(r.periodic!, style: theme.textTheme.bodySmall),
                            if (r.mixed != null)
                              Text(r.mixed!, style: theme.textTheme.bodySmall),
                            if (_showExact && r.exact != null && r.decimal != null && r.exact != r.decimal)
                              Text('≈ ${r.decimal}', style: theme.textTheme.bodySmall),
                          ],
                        ),
                      )
                    : const SizedBox(height: 4)),
          ),
        ],
      ),
    );
  }
}
