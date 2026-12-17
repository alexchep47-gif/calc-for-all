import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/modules.dart';
import '../../core/settings.dart';
import '../../math/evaluator.dart';
import '../../math/parser.dart';
import '../../math/printer.dart';
import '../onboarding/onboarding.dart';

/// Accueil : recherche, calcul express, favoris, modules regroupés.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final s = context.read<Settings>();
      if (!s.onboardingDone && mounted) showOnboarding(context);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[àâä]'), 'a')
      .replaceAll(RegExp('[îï]'), 'i')
      .replaceAll(RegExp('[ôö]'), 'o')
      .replaceAll(RegExp('[ùûü]'), 'u')
      .replaceAll('ç', 'c');

  /// Calcul express : si la recherche est une expression numérique.
  String? _quickResult(Settings s) {
    final t = _q.trim();
    if (t.isEmpty || !RegExp(r'[0-9]').hasMatch(t)) return null;
    try {
      final e = parse(t);
      if (e.symbols.any((x) => !const {'pi', 'e', 'tau', 'phi'}.contains(x))) return null;
      final v = evaluate(e, MathContext(degrees: s.degrees));
      if (!v.isFinite) return null;
      final ex = exactForm(v);
      final dec = formatNumber(v, digits: s.digits);
      return ex != dec ? '$ex ≈ $dec' : dec;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Settings>();
    final fr = s.fr;
    final theme = Theme.of(context);
    final q = _norm(_q.trim());
    final filtered = q.isEmpty
        ? kModules
        : kModules
            .where((m) => _norm('${m.fr} ${m.en} ${m.descFr} ${m.descEn} ${m.keywords}').contains(q))
            .toList();
    final favs = kModules.where((m) => s.favorites.contains(m.route)).toList();
    final quick = _quickResult(s);

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, cons) {
          final cols = cons.maxWidth >= 1100 ? 4 : (cons.maxWidth >= 760 ? 3 : (cons.maxWidth >= 420 ? 2 : 1));
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset('assets/CFA.png', width: 40, height: 40,
                                errorBuilder: (_, _, _) => Icon(Icons.calculate_rounded, size: 40, color: theme.colorScheme.primary)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Calc for all', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
                                Text(fr ? 'Les maths, du collège à l\'université' : 'Math, from school to university',
                                    style: theme.textTheme.bodySmall),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: fr ? 'Historique' : 'History',
                            icon: const Icon(Icons.history_rounded),
                            onPressed: () => Navigator.pushNamed(context, Routes.history),
                          ),
                          IconButton(
                            tooltip: fr ? 'Réglages' : 'Settings',
                            icon: const Icon(Icons.settings_outlined),
                            onPressed: () => Navigator.pushNamed(context, Routes.settings),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SearchBar(
                            controller: _search,
                            hintText: fr ? 'Rechercher un outil ou calculer (ex. 2^10, √2)' : 'Search a tool or compute (e.g. 2^10, √2)',
                            leading: const Icon(Icons.search_rounded),
                            elevation: const WidgetStatePropertyAll(0),
                            backgroundColor: WidgetStatePropertyAll(theme.colorScheme.surface),
                            side: WidgetStatePropertyAll(BorderSide(color: theme.colorScheme.outlineVariant)),
                            trailing: [
                              if (_q.isNotEmpty)
                                IconButton(
                                  tooltip: fr ? 'Effacer' : 'Clear',
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _q = '');
                                  },
                                ),
                            ],
                            onChanged: (v) => setState(() => _q = v),
                          ),
                          if (quick != null)
                            Card(
                              margin: const EdgeInsets.only(top: 12),
                              child: ListTile(
                                leading: Icon(Icons.bolt_rounded, color: theme.colorScheme.primary),
                                title: Text('= $quick', style: theme.textTheme.titleLarge),
                                subtitle: Text(fr ? 'Ouvrir dans la calculatrice' : 'Open in calculator'),
                                onTap: () => Navigator.pushNamed(context, Routes.calculator, arguments: _q),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (q.isEmpty && favs.isNotEmpty) ...[
                    _header(context, fr ? 'Favoris' : 'Favorites'),
                    _grid(context, favs, cols, s),
                  ],
                  if (q.isNotEmpty) ...[
                    _header(context, fr ? '${filtered.length} résultat(s)' : '${filtered.length} result(s)'),
                    if (filtered.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            fr ? 'Aucun outil ne correspond. Essayez « dérivée », « matrice », « loi normale »…'
                                : 'No tool matches. Try “derivative”, “matrix”, “normal distribution”…',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    _grid(context, filtered, cols, s),
                  ] else
                    for (final g in ModuleGroup.values) ...[
                      _header(context, groupName(g, fr)),
                      _grid(context, kModules.where((m) => m.group == g).toList(), cols, s),
                    ],
                  const SliverToBoxAdapter(child: SizedBox(height: 32)),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _header(BuildContext context, String t) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
        sliver: SliverToBoxAdapter(
          child: Semantics(header: true, child: Text(t, style: Theme.of(context).textTheme.titleMedium)),
        ),
      );

  Widget _grid(BuildContext context, List<ModuleInfo> mods, int cols, Settings s) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          mainAxisExtent: 84,
          crossAxisSpacing: 4,
          mainAxisSpacing: 4,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, i) => _ModuleTile(m: mods[i], fav: s.favorites.contains(mods[i].route)),
          childCount: mods.length,
        ),
      ),
    );
  }
}

class _ModuleTile extends StatelessWidget {
  final ModuleInfo m;
  final bool fav;
  const _ModuleTile({required this.m, required this.fav});

  @override
  Widget build(BuildContext context) {
    final s = context.read<Settings>();
    final fr = s.fr;
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.all(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.pushNamed(context, m.route),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(m.icon, color: theme.colorScheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.title(fr), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(m.desc(fr), style: theme.textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              IconButton(
                tooltip: fav ? (fr ? 'Retirer des favoris' : 'Remove from favorites') : (fr ? 'Ajouter aux favoris' : 'Add to favorites'),
                icon: Icon(fav ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: fav ? const Color(0xFFF0A020) : theme.colorScheme.onSurfaceVariant),
                onPressed: () => s.toggleFavorite(m.route),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
