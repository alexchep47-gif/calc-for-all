import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/settings.dart';

/// Présentation au premier lancement (3 écrans, passable).
Future<void> showOnboarding(BuildContext context) async {
  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _OnboardingDialog(),
  );
  if (context.mounted) await context.read<Settings>().completeOnboarding();
}

class _OnboardingDialog extends StatefulWidget {
  const _OnboardingDialog();

  @override
  State<_OnboardingDialog> createState() => _OnboardingDialogState();
}

class _OnboardingDialogState extends State<_OnboardingDialog> {
  final _pc = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fr = context.watch<Settings>().fr;
    final theme = Theme.of(context);
    final pages = [
      (Icons.calculate_rounded, fr ? 'Calculs exacts' : 'Exact results',
          fr ? 'Fractions, racines et π conservés : 1/3 + 1/6 = 1/2, √8 = 2√2.' : 'Fractions, roots and π are kept exact: 1/3 + 1/6 = 1/2, √8 = 2√2.'),
      (Icons.show_chart_rounded, fr ? 'Grapheur interactif' : 'Interactive grapher',
          fr ? 'Pincez pour zoomer, touchez une courbe pour voir zéros, extremums et intersections. Ajoutez des curseurs animés.' : 'Pinch to zoom, tap a curve for zeros, extrema and intersections. Add animated sliders.'),
      (Icons.school_rounded, fr ? 'Pas à pas' : 'Step by step',
          fr ? 'Dérivées, intégrales, équations, matrices et systèmes expliqués étape par étape, hors ligne.' : 'Derivatives, integrals, equations, matrices and systems explained step by step, offline.'),
    ];
    final last = _page == pages.length - 1;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Expanded(
                child: PageView(
                  controller: _pc,
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    for (final (icon, title, body) in pages)
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 88,
                            height: 88,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(icon, size: 44, color: theme.colorScheme.primary),
                          ),
                          const SizedBox(height: 24),
                          Text(title, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          Text(body, style: theme.textTheme.bodyLarge, textAlign: TextAlign.center),
                        ],
                      ),
                  ],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < pages.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeInOut,
                      margin: const EdgeInsets.all(4),
                      width: i == _page ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _page ? theme.colorScheme.primary : theme.colorScheme.outline,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(fr ? 'Passer' : 'Skip'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      if (last) {
                        Navigator.pop(context);
                      } else {
                        _pc.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeInOut);
                      }
                    },
                    child: Text(last ? (fr ? 'Commencer' : 'Get started') : (fr ? 'Suivant' : 'Next')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
