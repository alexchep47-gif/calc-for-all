import 'dart:async';
import 'dart:math' as m;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/export.dart';
import '../../core/settings.dart';
import '../../graph/graph_controller.dart';
import '../../graph/graph_model.dart';
import '../../graph/graph_painter.dart';
import '../../graph/poi.dart';
import '../../math/parser.dart';
import '../../math/printer.dart';
import '../../math/study.dart';
import '../../widgets/common.dart';
import '../../widgets/math_keyboard.dart';
import '../../widgets/study_view.dart';

/// Grapheur interactif : liste d'expressions + plan zoomable.
class GraphScreen extends StatefulWidget {
  /// Expressions à afficher (ouverture depuis un autre module).
  final List<String>? initial;
  const GraphScreen({super.key, this.initial});

  @override
  State<GraphScreen> createState() => _GraphScreenState();
}

class _GraphScreenState extends State<GraphScreen> with SingleTickerProviderStateMixin {
  final c = GraphController();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  Timer? _saveTimer;
  int? editingId;
  bool mathKeyboard = false;
  double listHeight = 0; // panneau bas (mobile)
  final Map<int, TextEditingController> _ctrls = {};
  final Map<int, FocusNode> _focus = {};
  bool _kbDefaultSet = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<Settings>();
    c.degrees = s.degrees;
    if (widget.initial != null && widget.initial!.isNotEmpty) {
      c.items.clear();
      for (final e in widget.initial!) {
        c.addItem(e, notify: false);
      }
      c.reanalyze(notify: false);
    } else {
      c.loadJson(s.getString('graph_state'));
    }
    c.addListener(_onChange);
    _ticker = createTicker((d) {
      final dt = _last == Duration.zero ? 0.016 : (d - _last).inMicroseconds / 1e6;
      _last = d;
      if (c.playing.isEmpty) {
        _ticker.stop();
        _last = Duration.zero;
        return;
      }
      c.tick(dt.clamp(0, 0.1));
      _syncControllers();
    });
  }

  /// Référence gardée pour pouvoir sauvegarder dans dispose() sans
  /// remonter l'arbre (interdit une fois le widget désactivé).
  Settings? _settings;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _settings = context.read<Settings>();
    if (!_kbDefaultSet) {
      _kbDefaultSet = true;
      final p = Theme.of(context).platform;
      mathKeyboard = p == TargetPlatform.android || p == TargetPlatform.iOS;
    }
  }

  void _onChange() {
    if (c.playing.isNotEmpty && !_ticker.isActive) _ticker.start();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      context.read<Settings>().setString('graph_state', c.toJsonString());
    });
    if (mounted) setState(() {});
  }

  /// Après animation d'un curseur, mettre à jour le texte des champs.
  void _syncControllers() {
    for (final it in c.items) {
      final tc = _ctrls[it.id];
      if (tc != null && tc.text != it.text && editingId != it.id) tc.text = it.text;
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _settings?.setString('graph_state', c.toJsonString());
    _ticker.dispose();
    c.removeListener(_onChange);
    c.dispose();
    for (final t in _ctrls.values) {
      t.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrlFor(GraphItem it) {
    final tc = _ctrls.putIfAbsent(it.id, () => TextEditingController(text: it.text));
    if (editingId != it.id && tc.text != it.text) tc.text = it.text;
    return tc;
  }

  FocusNode _focusFor(GraphItem it) => _focus.putIfAbsent(it.id, () {
        final f = FocusNode();
        f.addListener(() {
          if (!mounted) return;
          if (f.hasFocus) {
            setState(() => editingId = it.id);
            c.select(it.id);
          } else if (editingId == it.id) {
            // laisser le temps au clavier mathématique de reprendre le focus
            Future.delayed(const Duration(milliseconds: 120), () {
              if (!mounted) return;
              if (!(f.hasFocus) && editingId == it.id) setState(() => editingId = null);
            });
          }
        });
        return f;
      });

  void _edit(GraphItem it) {
    setState(() => editingId = it.id);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusFor(it).requestFocus());
  }

  void _newRowAfter(GraphItem it) {
    c.insertAfter(it.id, '');
    final idx = c.items.indexWhere((i) => i.id == it.id);
    final n = c.items[idx + 1];
    _edit(n);
  }

  void _addRow([String text = '']) {
    final it = c.addItem(text);
    if (text.isEmpty) _edit(it);
  }

  // ---------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final settings = context.watch<Settings>();
    if (settings.degrees != c.degrees) {
      WidgetsBinding.instance.addPostFrameCallback((_) => c.setDegrees(settings.degrees));
    }
    return LayoutBuilder(builder: (context, cons) {
      final wide = cons.maxWidth >= 900;
      final canvas = _GraphCanvas(controller: c, onBackgroundTap: () => FocusScope.of(context).unfocus());
      final editing = editingId != null ? c.byId(editingId!) : null;
      final keyboard = (mathKeyboard && editing != null)
          ? MathKeyboard(
              controller: _ctrlFor(editing),
              onChanged: () => c.setText(editing.id, _ctrlFor(editing).text),
              onSubmit: () => _newRowAfter(editing),
            )
          : null;

      final list = _ExpressionList(
        state: this,
        fr: fr,
      );

      final appBar = AppBar(
        title: Text(fr ? 'Grapheur' : 'Graphing'),
        actions: [
          IconButton(
            tooltip: fr ? 'Clavier mathématique' : 'Math keyboard',
            isSelected: mathKeyboard,
            icon: const Icon(Icons.keyboard_alt_outlined),
            selectedIcon: const Icon(Icons.keyboard_alt_rounded),
            onPressed: () => setState(() => mathKeyboard = !mathKeyboard),
          ),
          IconButton(
            tooltip: fr ? 'Étude de la courbe sélectionnée' : 'Study selected curve',
            icon: const Icon(Icons.query_stats_rounded),
            onPressed: _openStudy,
          ),
          IconButton(
            tooltip: fr ? 'Tableau de valeurs' : 'Table of values',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: _openTable,
          ),
          PopupMenuButton<String>(
            tooltip: fr ? 'Plus' : 'More',
            onSelected: _menu,
            itemBuilder: (_) => [
              PopupMenuItem(value: 'png', child: ListTile(leading: const Icon(Icons.image_outlined), title: Text(fr ? 'Exporter en PNG' : 'Export PNG'))),
              PopupMenuItem(value: 'pdf', child: ListTile(leading: const Icon(Icons.picture_as_pdf_outlined), title: Text(fr ? 'Exporter en PDF (avec étude)' : 'Export PDF (with study)'))),
              PopupMenuItem(value: 'examples', child: ListTile(leading: const Icon(Icons.auto_awesome_outlined), title: Text(fr ? 'Exemples' : 'Examples'))),
              PopupMenuItem(value: 'clear', child: ListTile(leading: const Icon(Icons.delete_sweep_outlined), title: Text(fr ? 'Tout effacer' : 'Clear all'))),
            ],
          ),
        ],
      );

      if (wide) {
        return Scaffold(
          appBar: appBar,
          body: SafeArea(
            top: false,
            child: Row(
              children: [
                SizedBox(
                  width: 380,
                  child: Column(
                    children: [
                      Expanded(child: list),
                      ?keyboard,
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: canvas),
              ],
            ),
          ),
        );
      }
      // mobile : plan en haut, liste redimensionnable en bas
      final h = cons.maxHeight;
      if (listHeight == 0) listHeight = h * 0.36;
      final maxList = h * 0.75;
      return Scaffold(
        appBar: appBar,
        resizeToAvoidBottomInset: !mathKeyboard,
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(child: canvas),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: (d) =>
                    setState(() => listHeight = (listHeight - d.delta.dy).clamp(64.0, maxList)),
                child: Semantics(
                  label: fr ? 'Redimensionner la liste' : 'Resize list',
                  child: Container(
                    height: 22,
                    alignment: Alignment.center,
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.outline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: keyboard != null ? m.min(listHeight, 150) : listHeight, child: list),
              ?keyboard,
            ],
          ),
        ),
      );
    });
  }

  // ---------------------------------------------------------------- actions
  Future<void> _menu(String v) async {
    final fr = context.read<Settings>().fr;
    switch (v) {
      case 'png':
        await _exportPng();
      case 'pdf':
        await _exportPdf();
      case 'clear':
        final ok = await confirmDialog(context,
            title: fr ? 'Tout effacer ?' : 'Clear everything?',
            message: fr ? 'Toutes les expressions seront supprimées.' : 'All expressions will be removed.',
            confirm: fr ? 'Effacer' : 'Clear');
        if (ok) c.clearAll();
      case 'examples':
        _examples();
    }
  }

  void _examples() {
    final fr = context.read<Settings>().fr;
    final ex = <(String, List<String>)>[
      (fr ? 'Parabole et curseurs' : 'Parabola with sliders', ['y = a(x - h)^2 + k', 'a = 1', 'h = 0', 'k = -2']),
      (fr ? 'Trigonométrie' : 'Trigonometry', ['y = sin(x)', 'y = cos(x)', 'y = tan(x)']),
      (fr ? 'Cercle et droite' : 'Circle and line', ['x^2 + y^2 = 9', 'y = 0.5x + 1']),
      (fr ? 'Inégalités' : 'Inequalities', ['y > x^2 - 4', 'y < 2 - x', 'x^2 + y^2 <= 16']),
      (fr ? 'Polaire : rosace' : 'Polar rose', ['r = 3cos(4θ)']),
      (fr ? 'Paramétrique : Lissajous' : 'Parametric: Lissajous', ['(3sin(3t), 3sin(2t))']),
      (fr ? 'Fonction définie et dérivée' : 'Defined function and derivative', ['f(x) = x^3 - 3x', "y = f'(x)", '(1, f(1))']),
      (fr ? 'Restriction de domaine' : 'Domain restriction', ['y = sqrt(x) {0 < x < 9}', 'y = -x + 2 {x < 0}']),
      (fr ? 'Asymptotes' : 'Asymptotes', ['y = (x^2 + 1)/(x - 1)', 'y = x + 1']),
      (fr ? 'Courbe du cœur' : 'Heart curve', ['(x^2 + y^2 - 1)^3 = x^2 y^3']),
    ];
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          for (final (t, l) in ex)
            ListTile(
              title: Text(t),
              subtitle: Text(l.join('   ')),
              onTap: () {
                Navigator.pop(ctx);
                c.items.clear();
                for (final e in l) {
                  c.addItem(e, notify: false);
                }
                c.reanalyze();
                c.zoomFit();
              },
            ),
        ],
      ),
    );
  }

  Size get _exportSize => const Size(1000, 700);

  Future<Uint8List> _renderPng() async {
    final style = GraphStyle.of(context);
    final saved = c.vp.copy();
    final size = _exportSize;
    // même cadrage (centre et échelle) que l'écran, dimensions fixes
    final png = await ExportWatermark.renderPng((canvas, sz) {
      GraphPainter(c, style, export: true).paint(canvas, sz);
    }, size);
    c.vp
      ..cx = saved.cx
      ..cy = saved.cy
      ..sx = saved.sx
      ..sy = saved.sy
      ..size = saved.size;
    return png;
  }

  Future<void> _exportPng() async {
    final fr = context.read<Settings>().fr;
    try {
      final png = await _renderPng();
      await ExportWatermark.sharePng(png, 'calc-for-all-graph.png');
    } catch (e) {
      _snack(fr ? 'Export impossible : $e' : 'Export failed: $e');
    }
  }

  Future<void> _exportPdf() async {
    final fr = context.read<Settings>().fr;
    try {
      final png = await _renderPng();
      final exprs = [
        for (final it in c.items)
          if (it.text.trim().isNotEmpty) '• ${it.text}${it.valueText != null ? '  = ${it.valueText}' : ''}'
      ];
      final sections = <(String, List<String>)>[(fr ? 'Expressions' : 'Expressions', exprs)];
      final st = _studyOfSelected();
      if (st != null) sections.add((fr ? 'Étude de la fonction' : 'Function study', StudyView.asLines(st, fr)));
      if (c.pinned.isNotEmpty) {
        sections.add((
          fr ? 'Points remarquables' : 'Points of interest',
          [for (final p in c.pinned) '${GraphPainter.poiKindLabel(p.kind, fr)} : (${GraphController.coord(p.x)} ; ${GraphController.coord(p.y)})']
        ));
      }
      final pdf = await ExportWatermark.buildPdf(
          title: fr ? 'Graphique — Calc for all' : 'Graph — Calc for all', image: png, sections: sections);
      await ExportWatermark.sharePdf(pdf, 'calc-for-all-graph.pdf');
    } catch (e) {
      _snack(fr ? 'Export impossible : $e' : 'Export failed: $e');
    }
  }

  void _snack(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  GraphItem? _selectedFunction() {
    final id = c.selectedId;
    GraphItem? it = id == null ? null : c.byId(id);
    if (it == null || (it.kind != PlotKind.functionX && it.kind != PlotKind.definition)) {
      it = c.items.where((i) => i.isPlottable && (i.kind == PlotKind.functionX || i.kind == PlotKind.definition)).firstOrNull;
    }
    return it;
  }

  FunctionStudy? _studyOfSelected() {
    final it = _selectedFunction();
    if (it == null) return null;
    final e = xExpression(it, c.analysis);
    if (e == null) return null;
    try {
      return studyFunction(e, ctx: c.analysis.ctx({'x'}), xMin: c.vp.xMin, xMax: c.vp.xMax);
    } catch (_) {
      return null;
    }
  }

  void _openStudy() {
    final fr = context.read<Settings>().fr;
    final it = _selectedFunction();
    if (it == null) {
      _snack(fr
          ? 'Sélectionnez une courbe y = f(x) (touchez-la ou touchez sa ligne).'
          : 'Select a y = f(x) curve (tap it or its row).');
      return;
    }
    c.select(it.id);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (ctx, sc) {
          final st = _studyOfSelected();
          return ListView(
            controller: sc,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Text(fr ? 'Étude de fonction' : 'Function study', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 12),
              if (st == null)
                ErrorNote(fr ? 'Étude impossible pour cette expression.' : 'This expression cannot be studied.',
                    hint: fr ? 'Vérifiez que la ligne est de la forme y = f(x).' : 'Check the row is of the form y = f(x).')
              else
                StudyView(st),
            ],
          );
        },
      ),
    );
  }

  void _openTable() {
    final fr = context.read<Settings>().fr;
    final fns = c.plots.where((p) => p.fx != null && !p.yIneq).toList();
    if (fns.isEmpty) {
      _snack(fr ? 'Aucune fonction y = f(x) à tabuler.' : 'No y = f(x) function to tabulate.');
      return;
    }
    final start = TextEditingController(text: '-5');
    final step = TextEditingController(text: '1');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final x0 = readNumber(start.text) ?? -5;
        final dx = readNumber(step.text) ?? 1;
        final rows = <List<String>>[];
        for (var i = 0; i < 21; i++) {
          final x = x0 + i * dx;
          rows.add([
            formatNumber(x, digits: 6),
            for (final f in fns) () {
              final y = f.fx!(x);
              return y.isFinite ? formatNumber(y, digits: 6) : '—';
            }(),
          ]);
        }
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (ctx, sc) => ListView(
            controller: sc,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Text(fr ? 'Tableau de valeurs' : 'Table of values', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: NumField(label: fr ? 'x de départ' : 'Start x', controller: start, onChanged: (_) => setS(() {}))),
                const SizedBox(width: 12),
                Expanded(child: NumField(label: fr ? 'Pas' : 'Step', controller: step, onChanged: (_) => setS(() {}))),
              ]),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: [
                    const DataColumn(label: Text('x')),
                    for (final f in fns)
                      DataColumn(
                        label: Row(children: [
                          Icon(Icons.circle, size: 10, color: Color(f.item.color)),
                          const SizedBox(width: 6),
                          Text(f.item.defName != null ? '${f.item.defName}(x)' : 'y${c.items.indexOf(f.item) + 1}'),
                        ]),
                      ),
                  ],
                  rows: [
                    for (final r in rows) DataRow(cells: [for (final s in r) DataCell(Text(s))]),
                  ],
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

// ======================================================================
// Liste des expressions
// ======================================================================
class _ExpressionList extends StatelessWidget {
  final _GraphScreenState state;
  final bool fr;
  const _ExpressionList({required this.state, required this.fr});

  @override
  Widget build(BuildContext context) {
    final c = state.c;
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 8),
        itemCount: c.items.length + 1,
        itemBuilder: (context, i) {
          if (i == c.items.length) {
            return Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => state._addRow(),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(fr ? 'Ajouter une expression' : 'Add expression'),
                    ),
                  ),
                ],
              ),
            );
          }
          return _ExpressionRow(key: ValueKey(c.items[i].id), state: state, item: c.items[i], index: i, fr: fr);
        },
      ),
    );
  }
}

class _ExpressionRow extends StatelessWidget {
  final _GraphScreenState state;
  final GraphItem item;
  final int index;
  final bool fr;
  const _ExpressionRow({super.key, required this.state, required this.item, required this.index, required this.fr});

  GraphController get c => state.c;

  String? _tex() {
    final t = item.text.trim();
    if (t.isEmpty || item.kind == PlotKind.error) return null;
    try {
      final opt = ParseOptions(userFunctions: c.analysis.functions.keys.toSet());
      var body = t;
      var restr = '';
      if (body.endsWith('}') && body.contains('{')) {
        final i = body.lastIndexOf('{');
        restr = body.substring(i + 1, body.length - 1);
        body = body.substring(0, i);
      }
      final rel = splitRelation(body);
      String tex;
      if (rel == null) {
        tex = toTex(parse(body, opt));
      } else {
        final (l, op, r) = rel;
        final ltex = RegExp(r'^\s*[A-Za-zα-ω]\s*\([A-Za-zθ, ]+\)\s*$').hasMatch(l)
            ? l.trim().replaceAll('θ', r'\theta ')
            : toTex(parse(l, opt));
        final opTex = switch (op) { '<' => '<', '>' => '>', '<=' => r'\le', '>=' => r'\ge', _ => '=' };
        tex = '$ltex $opTex ${toTex(parse(r, opt))}';
      }
      if (restr.isNotEmpty) {
        final rt = restr.replaceAll('<=', r'\le ').replaceAll('>=', r'\ge ').replaceAll('θ', r'\theta ');
        tex = '$tex \\;\\left\\{$rt\\right\\}';
      }
      return tex;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = c.selectedId == item.id;
    final editing = state.editingId == item.id;
    final col = Color(item.color);
    final tex = editing ? null : _tex();
    final hasSwatch = item.kind != PlotKind.value && item.kind != PlotKind.slider && item.kind != PlotKind.empty && item.kind != PlotKind.error;

    final field = tex == null
        ? TextField(
            controller: state._ctrlFor(item),
            focusNode: state._focusFor(item),
            autofocus: editing,
            keyboardType: state.mathKeyboard ? TextInputType.none : TextInputType.text,
            autocorrect: false,
            enableSuggestions: false,
            style: const TextStyle(fontSize: 18),
            decoration: InputDecoration(
              isDense: true,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              hintText: index == 0 ? 'y = x², x² + y² = 4, r = θ…' : null,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onChanged: (s) => c.setText(item.id, s),
            onSubmitted: (_) => state._newRowAfter(item),
          )
        : InkWell(
            onTap: () => state._edit(item),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Align(alignment: Alignment.centerLeft, child: MathView(tex, fallback: item.text, fontSize: 18)),
            ),
          );

    return Material(
      color: selected ? col.withValues(alpha: 0.06) : Colors.transparent,
      child: InkWell(
        onTap: () => c.select(item.id),
        child: Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6))),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // marge gauche : numéro + pastille de couleur
                Container(
                  width: 52,
                  color: selected ? col.withValues(alpha: 0.16) : theme.colorScheme.surfaceContainerLow,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text('${index + 1}', style: theme.textTheme.labelSmall),
                      if (hasSwatch)
                        Tooltip(
                          message: item.visible ? (fr ? 'Masquer (appui long : style)' : 'Hide (long press: style)') : (fr ? 'Afficher' : 'Show'),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => c.toggleVisible(item.id),
                            onLongPress: () => _styleDialog(context),
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: item.visible ? col : Colors.transparent,
                                  border: Border.all(color: col, width: 2.5),
                                ),
                                child: item.kind == PlotKind.inequality && item.visible
                                    ? const Icon(Icons.texture, size: 14, color: Colors.white)
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      if (item.kind == PlotKind.error)
                        Tooltip(
                          message: item.error(fr),
                          child: Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error, size: 22),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 10, right: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        field,
                        ..._extras(context),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: fr ? 'Supprimer' : 'Delete',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () {
                    c.removeItem(item.id);
                    if (c.items.isEmpty) c.addItem('');
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _extras(BuildContext context) {
    final theme = Theme.of(context);
    final out = <Widget>[];
    if (item.kind == PlotKind.error) {
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(item.error(fr), style: TextStyle(color: theme.colorScheme.error, fontSize: 13)),
      ));
    }
    if (item.missing.isNotEmpty) {
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(fr ? 'Ajouter un curseur :' : 'Add slider:', style: theme.textTheme.bodySmall),
            ActionChip(
              label: Text(item.missing.join(', ')),
              avatar: const Icon(Icons.tune_rounded, size: 16),
              onPressed: () => c.addSlidersFor(item.id),
            ),
          ],
        ),
      ));
    }
    if (item.kind == PlotKind.value && item.valueText != null) {
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Align(
          alignment: Alignment.centerRight,
          child: SelectableText('= ${item.valueText}',
              style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ),
      ));
    }
    if (item.kind == PlotKind.slider && item.slider != null) {
      final s = item.slider!;
      final playing = c.playing.contains(item.id);
      out.add(Row(
        children: [
          IconButton(
            tooltip: playing ? (fr ? 'Pause' : 'Pause') : (fr ? 'Animer' : 'Play'),
            icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded),
            color: theme.colorScheme.primary,
            onPressed: () => c.togglePlay(item.id),
          ),
          _bound(context, s.min, (v) => c.setSliderBounds(item.id, min: v)),
          Expanded(
            child: Slider(
              value: s.value.clamp(s.min, s.max),
              min: s.min,
              max: s.max,
              onChanged: (v) {
                c.setSlider(item.id, v);
                state._syncControllers();
              },
            ),
          ),
          _bound(context, s.max, (v) => c.setSliderBounds(item.id, max: v)),
        ],
      ));
    }
    if ((item.kind == PlotKind.parametric || item.kind == PlotKind.polar) && item.missing.isEmpty) {
      final v = item.kind == PlotKind.polar ? 'θ' : 't';
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            _bound(context, item.tMin, (x) => c.setRange(item.id, x, item.tMax)),
            Text('  ≤ $v ≤  ', style: theme.textTheme.bodySmall),
            _bound(context, item.tMax, (x) => c.setRange(item.id, item.tMin, x)),
          ],
        ),
      ));
    }
    return out;
  }

  Widget _bound(BuildContext context, double v, ValueChanged<double> onSet) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () async {
        final tc = TextEditingController(text: exactForm(v));
        final r = await showDialog<double>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(fr ? 'Borne' : 'Bound'),
            content: TextField(
              controller: tc,
              autofocus: true,
              decoration: const InputDecoration(hintText: '-10, 2π…'),
              onSubmitted: (s) => Navigator.pop(ctx, readNumber(s)),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(fr ? 'Annuler' : 'Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, readNumber(tc.text)), child: const Text('OK')),
            ],
          ),
        );
        if (r != null) onSet(r);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Text(exactForm(v), style: Theme.of(context).textTheme.bodySmall),
      ),
    );
  }

  void _styleDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(fr ? 'Couleur' : 'Color', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final col in kCurveColors)
                    Semantics(
                      button: true,
                      label: '#${col.toRadixString(16)}',
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          c.setColor(item.id, col);
                          setS(() {});
                        },
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Color(col),
                            shape: BoxShape.circle,
                            border: item.color == col ? Border.all(width: 3, color: Theme.of(ctx).colorScheme.onSurface) : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(fr ? 'Trait pointillé' : 'Dashed line'),
                value: item.dashed,
                onChanged: (v) {
                  c.setDashed(item.id, v);
                  setS(() {});
                },
              ),
            ],
          ),
        );
      }),
    );
  }
}

// ======================================================================
// Plan interactif
// ======================================================================
class _GraphCanvas extends StatefulWidget {
  final GraphController controller;
  final VoidCallback onBackgroundTap;
  const _GraphCanvas({required this.controller, required this.onBackgroundTap});

  @override
  State<_GraphCanvas> createState() => _GraphCanvasState();
}

class _GraphCanvasState extends State<_GraphCanvas> {
  GraphController get c => widget.controller;
  final _focus = FocusNode(debugLabel: 'graph');
  TracePoint? trace;
  bool _tracing = false;
  Offset _lastFocal = Offset.zero;
  double _lastScale = 1;
  int? _traceId;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// Courbe y = f(x) (ou x = g(y)) la plus proche du point écran p.
  (int, double, double)? _hitCurve(Offset p, {double tol = 16}) {
    final vp = c.vp;
    (int, double, double)? best;
    var bestD = tol;
    for (final cp in c.plots) {
      if (cp.yIneq) continue;
      if (cp.fx != null) {
        final x = vp.toWx(p.dx);
        final y = cp.fx!(x);
        if (!y.isFinite) continue;
        final d = (vp.toPy(y) - p.dy).abs();
        if (d < bestD) {
          bestD = d;
          best = (cp.item.id, x, y);
        }
      } else if (cp.gy != null) {
        final y = vp.toWy(p.dy);
        final x = cp.gy!(y);
        if (!x.isFinite) continue;
        final d = (vp.toPx(x) - p.dx).abs();
        if (d < bestD) {
          bestD = d;
          best = (cp.item.id, x, y);
        }
      }
    }
    return best;
  }

  Poi? _hitPoi(Offset p) {
    Poi? best;
    var bestD = 18.0;
    for (final q in [...c.visiblePois(), ...c.pinned]) {
      final d = (c.vp.toScreen(q.x, q.y) - p).distance;
      if (d < bestD) {
        bestD = d;
        best = q;
      }
    }
    return best;
  }

  void _traceAt(Offset p) {
    final id = _traceId;
    if (id == null) return;
    final cp = c.plots.where((q) => q.item.id == id).firstOrNull;
    if (cp == null) return;
    // aimantation vers les points remarquables proches
    for (final q in c.visiblePois()) {
      if (q.itemId == id && (c.vp.toScreen(q.x, q.y) - p).distance < 12) {
        setState(() => trace = TracePoint(q.x, q.y, id));
        return;
      }
    }
    if (cp.fx != null) {
      final x = c.vp.toWx(p.dx);
      final y = cp.fx!(x);
      setState(() => trace = y.isFinite ? TracePoint(x, y, id) : trace);
    } else if (cp.gy != null) {
      final y = c.vp.toWy(p.dy);
      final x = cp.gy!(y);
      setState(() => trace = x.isFinite ? TracePoint(x, y, id) : trace);
    }
  }

  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final center = Offset(c.vp.size.width / 2, c.vp.size.height / 2);
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.add || k == LogicalKeyboardKey.numpadAdd) {
      c.vp.zoomAt(center, 1.25);
    } else if (k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract) {
      c.vp.zoomAt(center, 0.8);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      c.vp.pan(const Offset(40, 0));
    } else if (k == LogicalKeyboardKey.arrowRight) {
      c.vp.pan(const Offset(-40, 0));
    } else if (k == LogicalKeyboardKey.arrowUp) {
      c.vp.pan(const Offset(0, 40));
    } else if (k == LogicalKeyboardKey.arrowDown) {
      c.vp.pan(const Offset(0, -40));
    } else if (k == LogicalKeyboardKey.digit0 || k == LogicalKeyboardKey.home) {
      c.vp.reset();
    } else if (k == LogicalKeyboardKey.escape) {
      c.select(null);
      setState(() => trace = null);
      return KeyEventResult.handled;
    } else {
      return KeyEventResult.ignored;
    }
    c.viewportChanged();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final style = GraphStyle.of(context);
    return LayoutBuilder(builder: (context, cons) {
      final size = Size(cons.maxWidth, cons.maxHeight);
      if (!c.viewportInitialized && size.width > 0 && size.height > 0) {
        c.vp.size = size;
        c.vp.reset();
        c.viewportInitialized = true;
      }
      c.vp.size = size;
      return Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        child: Stack(
          children: [
            Positioned.fill(
              child: Semantics(
                label: fr
                    ? 'Plan du graphique. Glisser pour déplacer, pincer ou molette pour zoomer, toucher une courbe pour ses points remarquables.'
                    : 'Graph plane. Drag to pan, pinch or scroll to zoom, tap a curve for its key points.',
                child: Listener(
                  onPointerSignal: (e) {
                    if (e is PointerScrollEvent) {
                      final f = m.exp(-e.scrollDelta.dy / 400);
                      c.vp.zoomAt(e.localPosition, f);
                      c.viewportChanged();
                    }
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) {
                      _focus.requestFocus();
                      widget.onBackgroundTap();
                      final p = d.localPosition;
                      final poi = _hitPoi(p);
                      if (poi != null) {
                        c.togglePin(poi);
                        return;
                      }
                      final hit = _hitCurve(p);
                      if (hit != null) {
                        c.select(hit.$1);
                        setState(() => trace = TracePoint(hit.$2, hit.$3, hit.$1));
                      } else {
                        c.select(null);
                        setState(() => trace = null);
                      }
                    },
                    onDoubleTapDown: (d) {
                      _lastFocal = d.localPosition;
                    },
                    onDoubleTap: () {
                      c.vp.zoomAt(_lastFocal, 2);
                      c.viewportChanged();
                    },
                    onScaleStart: (d) {
                      _lastFocal = d.localFocalPoint;
                      _lastScale = 1;
                      _tracing = false;
                      if (d.pointerCount == 1) {
                        final hit = _hitCurve(d.localFocalPoint, tol: 14);
                        if (hit != null) {
                          _tracing = true;
                          _traceId = hit.$1;
                          c.select(hit.$1);
                          _traceAt(d.localFocalPoint);
                        }
                      }
                    },
                    onScaleUpdate: (d) {
                      if (_tracing && d.pointerCount == 1) {
                        _traceAt(d.localFocalPoint);
                        return;
                      }
                      _tracing = false;
                      final delta = d.localFocalPoint - _lastFocal;
                      c.vp.pan(delta);
                      if (d.pointerCount >= 2) {
                        final f = d.scale / _lastScale;
                        // pincement horizontal / vertical indépendant si marqué
                        final hs = d.horizontalScale, vs = d.verticalScale;
                        if ((hs - vs).abs() > 0.35 * m.max(hs, vs)) {
                          c.vp.zoomAt(d.localFocalPoint, f * (hs > vs ? 1.0 : 1.0), f);
                        } else {
                          c.vp.zoomAt(d.localFocalPoint, f);
                        }
                        _lastScale = d.scale;
                      }
                      _lastFocal = d.localFocalPoint;
                      c.viewportChanged();
                    },
                    onScaleEnd: (_) {
                      if (_tracing) {
                        _tracing = false;
                      }
                    },
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: GraphPainter(c, style, trace: trace),
                        size: size,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // boutons de zoom
            Positioned(
              right: 12,
              top: 12,
              child: _ZoomButtons(c: c, fr: fr, onSettings: () => _settings(context)),
            ),
            if (c.selectedId != null && trace != null)
              Positioned(
                left: 12,
                bottom: 12,
                child: _TraceInfo(trace: trace!, c: c, fr: fr),
              ),
          ],
        ),
      );
    });
  }

  void _settings(BuildContext context) {
    final fr = context.read<Settings>().fr;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListenableBuilder(
        listenable: c,
        builder: (ctx, _) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            SwitchListTile(title: Text(fr ? 'Grille' : 'Grid'), value: c.showGrid, onChanged: (v) => c.setOption(grid: v)),
            SwitchListTile(title: Text(fr ? 'Grille secondaire' : 'Minor grid'), value: c.showMinorGrid, onChanged: (v) => c.setOption(minor: v)),
            SwitchListTile(title: Text(fr ? 'Axes' : 'Axes'), value: c.showAxes, onChanged: (v) => c.setOption(axes: v)),
            SwitchListTile(title: Text(fr ? 'Graduations et étiquettes' : 'Tick labels'), value: c.showLabels, onChanged: (v) => c.setOption(labels: v)),
            ListTile(
              title: Text(fr ? 'Graduations en π' : 'π ticks'),
              trailing: SegmentedButton<PiMode>(
                segments: [
                  ButtonSegment(value: PiMode.auto, label: Text(fr ? 'Auto' : 'Auto')),
                  const ButtonSegment(value: PiMode.on, label: Text('π')),
                  ButtonSegment(value: PiMode.off, label: Text(fr ? 'Non' : 'Off')),
                ],
                selected: {c.piMode},
                onSelectionChanged: (s) => c.setOption(pi: s.first),
              ),
            ),
            SwitchListTile(
              title: Text(fr ? 'Angles en degrés' : 'Degrees'),
              value: context.read<Settings>().degrees,
              onChanged: (v) {
                context.read<Settings>().setDegrees(v);
                c.setDegrees(v);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoomButtons extends StatelessWidget {
  final GraphController c;
  final bool fr;
  final VoidCallback onSettings;
  const _ZoomButtons({required this.c, required this.fr, required this.onSettings});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget btn(IconData i, String tip, VoidCallback f) => Tooltip(
          message: tip,
          child: Material(
            color: theme.colorScheme.surface,
            elevation: 2,
            shadowColor: Colors.black26,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: f,
              child: SizedBox(width: 44, height: 44, child: Icon(i, size: 22, semanticLabel: tip)),
            ),
          ),
        );
    Offset center() => Offset(c.vp.size.width / 2, c.vp.size.height / 2);
    return Column(
      children: [
        btn(Icons.settings_outlined, fr ? 'Réglages du graphique' : 'Graph settings', onSettings),
        const SizedBox(height: 8),
        btn(Icons.add_rounded, fr ? 'Zoom avant' : 'Zoom in', () {
          c.vp.zoomAt(center(), 1.5);
          c.viewportChanged();
        }),
        const SizedBox(height: 4),
        btn(Icons.remove_rounded, fr ? 'Zoom arrière' : 'Zoom out', () {
          c.vp.zoomAt(center(), 1 / 1.5);
          c.viewportChanged();
        }),
        const SizedBox(height: 4),
        btn(Icons.home_outlined, fr ? 'Vue par défaut' : 'Default view', () {
          c.vp.reset();
          c.viewportChanged();
        }),
        const SizedBox(height: 4),
        btn(Icons.fit_screen_outlined, fr ? 'Ajuster aux courbes' : 'Zoom to fit', c.zoomFit),
      ],
    );
  }
}

class _TraceInfo extends StatelessWidget {
  final TracePoint trace;
  final GraphController c;
  final bool fr;
  const _TraceInfo({required this.trace, required this.c, required this.fr});

  @override
  Widget build(BuildContext context) {
    final it = c.byId(trace.itemId);
    if (it == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    String slope = '';
    final cp = c.plots.where((p) => p.item.id == it.id).firstOrNull;
    if (cp?.fx != null) {
      final h = 1e-5 * m.max(1, trace.x.abs());
      final d = (cp!.fx!(trace.x + h) - cp.fx!(trace.x - h)) / (2 * h);
      if (d.isFinite) slope = "  ·  f'(x) ≈ ${formatNumber(d, digits: 5)}";
    }
    return Material(
      color: theme.colorScheme.surface,
      elevation: 3,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 12, color: Color(it.color)),
            const SizedBox(width: 8),
            Text('x = ${formatNumber(trace.x, digits: 6)}   y = ${formatNumber(trace.y, digits: 6)}$slope',
                style: theme.textTheme.bodyMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
          ],
        ),
      ),
    );
  }
}

