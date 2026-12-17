import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:provider/provider.dart';

import '../core/settings.dart';
import '../math/ast.dart';
import '../math/evaluator.dart';
import '../math/parser.dart';

/// Traduction rapide FR / EN.
String tr(BuildContext context, String fr, String en) =>
    context.read<Settings>().fr ? fr : en;

bool isFr(BuildContext context) => context.watch<Settings>().fr;

/// Échafaudage d'un module : largeur max lisible, marges 16.
class ModuleScaffold extends StatelessWidget {
  final String title;
  final List<Widget>? actions;
  final Widget body;
  final double maxWidth;
  final bool scroll;
  final Widget? floatingActionButton;
  final PreferredSizeWidget? bottom;

  const ModuleScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.maxWidth = 860,
    this.scroll = true,
    this.floatingActionButton,
    this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    final content = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: body,
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions, bottom: bottom),
      floatingActionButton: floatingActionButton,
      body: SafeArea(
        top: false,
        child: scroll ? SingleChildScrollView(child: content) : content,
      ),
    );
  }
}

/// Carte de section avec titre.
class SectionCard extends StatelessWidget {
  final String? title;
  final Widget child;
  final Widget? trailing;
  final EdgeInsets padding;
  const SectionCard({super.key, this.title, required this.child, this.trailing, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  // Wrap : sur petit écran, l'action passe sous le titre au lieu de déborder
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Text(title!, style: Theme.of(context).textTheme.titleMedium),
                      ?trailing,
                    ],
                  ),
                ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Formule rendue en TeX (repli texte si la formule ne se compose pas).
class MathView extends StatelessWidget {
  final String tex;
  final String? fallback;
  final double fontSize;
  final Color? color;
  final bool scrollable;
  const MathView(this.tex, {super.key, this.fallback, this.fontSize = 18, this.color, this.scrollable = true});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: fontSize, color: color ?? Theme.of(context).colorScheme.onSurface);
    final w = Math.tex(
      tex,
      textStyle: style,
      mathStyle: MathStyle.display,
      onErrorFallback: (_) => Text(fallback ?? tex, style: style),
    );
    final sem = Semantics(label: fallback ?? tex, child: ExcludeSemantics(child: w));
    if (!scrollable) return sem;
    return SingleChildScrollView(scrollDirection: Axis.horizontal, child: sem);
  }
}

/// Bloc de résultat avec bouton Copier (« Copié ! »).
class ResultRow extends StatelessWidget {
  final String label;
  final String value;
  final String? tex;
  final bool emphasize;
  const ResultRow({super.key, required this.label, required this.value, this.tex, this.emphasize = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final valueWidget = tex != null
        ? MathView(tex!, fallback: value, fontSize: emphasize ? 22 : 17)
        : SelectableText(
            value,
            style: (emphasize ? theme.textTheme.titleLarge : theme.textTheme.bodyLarge)
                ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: LayoutBuilder(builder: (context, box) {
        // Écran étroit : libellé au-dessus de la valeur
        if (box.maxWidth < 340) {
          return Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: theme.textTheme.bodySmall),
                valueWidget,
              ]),
            ),
            CopyButton(text: value),
          ]);
        }
        return Row(
          children: [
            SizedBox(width: 128, child: Text(label, style: theme.textTheme.bodySmall)),
            Expanded(child: valueWidget),
            CopyButton(text: value),
          ],
        );
      }),
    );
  }
}

class CopyButton extends StatelessWidget {
  final String text;
  const CopyButton({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tr(context, 'Copier', 'Copy'),
      icon: const Icon(Icons.copy_rounded, size: 18),
      onPressed: () async {
        await Clipboard.setData(ClipboardData(text: text));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text(tr(context, 'Copié !', 'Copied!')),
            duration: const Duration(milliseconds: 1200),
          ));
      },
    );
  }
}

/// Message d'erreur clair : quoi + comment corriger.
class ErrorNote extends StatelessWidget {
  final String message;
  final String? hint;
  const ErrorNote(this.message, {super.key, this.hint});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.error;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.withValues(alpha: 0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: c, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message, style: TextStyle(color: c, fontWeight: FontWeight.w600)),
                  if (hint != null) ...[
                    const SizedBox(height: 4),
                    Text(hint!, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Liste d'étapes numérotées, dépliable.
class StepsView extends StatelessWidget {
  final List<String> steps;
  final String? title;
  final bool initiallyExpanded;
  const StepsView(this.steps, {super.key, this.title, this.initiallyExpanded = false});

  @override
  Widget build(BuildContext context) {
    if (steps.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        initiallyExpanded: initiallyExpanded,
        title: Text(title ?? tr(context, 'Étapes détaillées', 'Detailed steps'),
            style: theme.textTheme.titleMedium),
        children: [
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    margin: const EdgeInsets.only(right: 10, top: 1),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Text('${i + 1}', style: TextStyle(fontSize: 12, color: theme.colorScheme.onPrimaryContainer)),
                  ),
                  Expanded(child: SelectableText(steps[i], style: theme.textTheme.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Champ numérique acceptant des expressions : « 1/3 », « √2 », « 2π ».
class NumField extends StatefulWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;
  final bool allowVariables;
  const NumField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.onChanged,
    this.onSubmitted,
    this.allowVariables = false,
  });

  @override
  State<NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<NumField> {
  String? _error;

  void _validate(String s) {
    String? err;
    if (s.trim().isNotEmpty && !widget.allowVariables) {
      final v = readNumber(s, degrees: context.read<Settings>().degrees);
      if (v == null) err = tr(context, 'Nombre invalide', 'Invalid number');
    }
    if (err != _error) setState(() => _error = err);
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(labelText: widget.label, hintText: widget.hint, errorText: _error),
      onChanged: (s) {
        _validate(s);
        widget.onChanged?.call(s);
      },
      onSubmitted: (_) => widget.onSubmitted?.call(),
    );
  }
}

/// Lit un nombre (ou une expression constante). Virgule décimale acceptée.
double? readNumber(String s, {bool degrees = false}) {
  var t = s.trim();
  if (t.isEmpty) return null;
  // virgule décimale française si pas de virgule de séparation d'arguments
  if (RegExp(r'^-?\d+,\d+$').hasMatch(t)) t = t.replaceAll(',', '.');
  try {
    final e = parse(t);
    if (e.symbols.any((x) => !const {'pi', 'e', 'tau', 'phi'}.contains(x))) return null;
    final v = evaluate(e, MathContext(degrees: degrees));
    return v.isFinite ? v : null;
  } on MathError {
    return null;
  } catch (_) {
    return null;
  }
}

Future<bool> confirmDialog(BuildContext context,
    {required String title, required String message, required String confirm}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(ctx, 'Annuler', 'Cancel'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Puces d'exemples cliquables.
class ExampleChips extends StatelessWidget {
  final List<String> examples;
  final ValueChanged<String> onPick;
  const ExampleChips({super.key, required this.examples, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in examples)
          ActionChip(label: Text(e), onPressed: () => onPick(e)),
      ],
    );
  }
}

/// Grille responsive de champs.
class FieldGrid extends StatelessWidget {
  final List<Widget> children;
  final double minItemWidth;
  const FieldGrid({super.key, required this.children, this.minItemWidth = 150});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = (c.maxWidth / minItemWidth).floor().clamp(1, children.length);
      final w = (c.maxWidth - (cols - 1) * 12) / cols;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
      );
    });
  }
}
