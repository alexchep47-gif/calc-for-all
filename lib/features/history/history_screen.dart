import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/history.dart';
import '../../core/modules.dart';
import '../../widgets/common.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _q = '';

  String _moduleName(String route, bool fr) {
    for (final m in kModules) {
      if (m.route.substring(1) == route || m.route == route) return m.title(fr);
    }
    return route;
  }

  String _date(DateTime d, bool fr) {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final time = '${two(d.hour)}:${two(d.minute)}';
    if (d.year == now.year && d.month == now.month && d.day == now.day) return fr ? 'Aujourd\'hui $time' : 'Today $time';
    return '${two(d.day)}/${two(d.month)}/${d.year} $time';
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final h = context.watch<HistoryStore>();
    final q = _q.toLowerCase();
    final items = h.items
        .where((e) => q.isEmpty || e.input.toLowerCase().contains(q) || e.result.toLowerCase().contains(q))
        .toList();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(fr ? 'Historique' : 'History'),
        actions: [
          if (h.items.isNotEmpty)
            IconButton(
              tooltip: fr ? 'Tout effacer' : 'Clear all',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () async {
                final ok = await confirmDialog(context,
                    title: fr ? 'Effacer l\'historique ?' : 'Clear history?',
                    message: fr
                        ? '${h.items.length} calcul(s) seront supprimés définitivement.'
                        : '${h.items.length} calculation(s) will be permanently deleted.',
                    confirm: fr ? 'Effacer' : 'Clear');
                if (ok) await h.clear();
              },
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: fr ? 'Rechercher dans l\'historique' : 'Search history',
                    ),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                ),
                Expanded(
                  child: items.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.history_toggle_off_rounded, size: 48, color: theme.colorScheme.onSurfaceVariant),
                                const SizedBox(height: 12),
                                Text(
                                  h.items.isEmpty
                                      ? (fr ? 'Aucun calcul pour l\'instant. Vos résultats apparaîtront ici.' : 'No calculations yet. Your results will appear here.')
                                      : (fr ? 'Aucun résultat pour « $_q ».' : 'No result for “$_q”.'),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final e = items[i];
                            return Dismissible(
                              key: ValueKey('${e.at.microsecondsSinceEpoch}-${e.input}'),
                              direction: DismissDirection.endToStart,
                              background: Container(
                                color: theme.colorScheme.error,
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20),
                                child: const Icon(Icons.delete_outline, color: Colors.white),
                              ),
                              confirmDismiss: (_) => confirmDialog(context,
                                  title: fr ? 'Supprimer ce calcul ?' : 'Delete this item?',
                                  message: e.input,
                                  confirm: fr ? 'Supprimer' : 'Delete'),
                              onDismissed: (_) => h.remove(e),
                              child: ListTile(
                                title: Text(e.input, maxLines: 2, overflow: TextOverflow.ellipsis),
                                subtitle: Text('${_moduleName(e.module, fr)} · ${_date(e.at, fr)}'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(maxWidth: 200),
                                      child: Text('= ${e.result}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.primary)),
                                    ),
                                    CopyButton(text: e.result),
                                  ],
                                ),
                                onTap: e.module == 'calculator'
                                    ? () => Navigator.pushNamed(context, Routes.calculator, arguments: e.input)
                                    : null,
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
