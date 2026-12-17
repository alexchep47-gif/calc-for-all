import 'package:flutter/material.dart';

import '../../core/modules.dart';
import '../../widgets/common.dart';

class Formula {
  final String fr, en, tex;

  /// Expression tracable (facultatif) pour « Ouvrir dans le graphique ».
  final String? plot;
  const Formula(this.fr, this.en, this.tex, {this.plot});
}

class FormulaSection {
  final String fr, en;
  final IconData icon;
  final List<Formula> items;
  const FormulaSection(this.fr, this.en, this.icon, this.items);
}

const kFormulas = <FormulaSection>[
  FormulaSection('Algèbre', 'Algebra', Icons.functions, [
    Formula('Identités remarquables', 'Special products', r'(a+b)^2 = a^2 + 2ab + b^2'),
    Formula('Différence de carrés', 'Difference of squares', r'a^2 - b^2 = (a-b)(a+b)'),
    Formula('Binôme de Newton', 'Binomial theorem', r'(a+b)^n = \sum_{k=0}^{n} \binom{n}{k} a^{k} b^{n-k}'),
    Formula('Discriminant', 'Discriminant', r'\Delta = b^2 - 4ac'),
    Formula('Racines du second degré', 'Quadratic formula', r'x = \frac{-b \pm \sqrt{\Delta}}{2a}'),
    Formula('Somme et produit des racines', 'Sum and product of roots', r'x_1 + x_2 = -\frac{b}{a},\quad x_1 x_2 = \frac{c}{a}'),
    Formula('Puissances', 'Powers', r'a^m a^n = a^{m+n},\quad (a^m)^n = a^{mn}'),
    Formula('Logarithme', 'Logarithm', r'\ln(ab) = \ln a + \ln b,\quad \ln(a^n) = n\ln a'),
    Formula('Changement de base', 'Change of base', r'\log_b x = \frac{\ln x}{\ln b}'),
  ]),
  FormulaSection('Trigonométrie', 'Trigonometry', Icons.architecture, [
    Formula('Relation fondamentale', 'Pythagorean identity', r'\cos^2 x + \sin^2 x = 1', plot: 'y = cos(x)^2 + sin(x)^2'),
    Formula('Tangente', 'Tangent', r'\tan x = \frac{\sin x}{\cos x}', plot: 'y = tan(x)'),
    Formula('Addition (cos)', 'Sum (cos)', r'\cos(a+b) = \cos a\cos b - \sin a \sin b'),
    Formula('Addition (sin)', 'Sum (sin)', r'\sin(a+b) = \sin a\cos b + \cos a \sin b'),
    Formula('Duplication', 'Double angle', r'\cos 2x = 2\cos^2 x - 1 = 1 - 2\sin^2 x'),
    Formula('Duplication (sin)', 'Double angle (sin)', r'\sin 2x = 2\sin x \cos x'),
    Formula('Al-Kashi', 'Law of cosines', r'a^2 = b^2 + c^2 - 2bc\cos\hat{A}'),
    Formula('Loi des sinus', 'Law of sines', r'\frac{a}{\sin \hat A} = \frac{b}{\sin \hat B} = \frac{c}{\sin \hat C} = 2R'),
  ]),
  FormulaSection('Dérivées usuelles', 'Common derivatives', Icons.show_chart, [
    Formula('Puissance', 'Power', r"(x^n)' = n x^{n-1}"),
    Formula('Exponentielle', 'Exponential', r"(e^{u})' = u' e^{u}"),
    Formula('Logarithme', 'Logarithm', r"(\ln u)' = \frac{u'}{u}"),
    Formula('Racine', 'Square root', r"(\sqrt{u})' = \frac{u'}{2\sqrt{u}}"),
    Formula('Produit', 'Product', r"(uv)' = u'v + uv'"),
    Formula('Quotient', 'Quotient', r"\left(\frac{u}{v}\right)' = \frac{u'v - uv'}{v^2}"),
    Formula('Composée', 'Chain rule', r"(f\circ g)' = g' \cdot f'\circ g"),
    Formula('Trigonométrie', 'Trigonometric', r"(\sin u)' = u'\cos u,\quad (\cos u)' = -u'\sin u"),
    Formula('Tangente', 'Tangent', r"(\tan u)' = u'(1+\tan^2 u)"),
    Formula('Arctangente', 'Arctangent', r"(\arctan u)' = \frac{u'}{1+u^2}"),
  ]),
  FormulaSection('Primitives et intégrales', 'Antiderivatives & integrals', Icons.area_chart_outlined, [
    Formula('Puissance', 'Power', r'\int x^n\,dx = \frac{x^{n+1}}{n+1} + C \;(n\neq -1)'),
    Formula('Inverse', 'Reciprocal', r'\int \frac{1}{x}\,dx = \ln|x| + C'),
    Formula('Forme u\'/u', 'u\'/u form', r"\int \frac{u'}{u}\,dx = \ln|u| + C"),
    Formula('Exponentielle', 'Exponential', r"\int u' e^{u}\,dx = e^{u} + C"),
    Formula('Par parties', 'By parts', r"\int_a^b u v' = [uv]_a^b - \int_a^b u' v"),
    Formula('Valeur moyenne', 'Mean value', r'\mu = \frac{1}{b-a}\int_a^b f(x)\,dx'),
  ]),
  FormulaSection('Suites', 'Sequences', Icons.format_list_numbered, [
    Formula('Arithmétique', 'Arithmetic', r'u_n = u_0 + nr,\quad S_n = \frac{(n+1)(u_0+u_n)}{2}'),
    Formula('Géométrique', 'Geometric', r'u_n = u_0 q^n,\quad S_n = u_0 \frac{1-q^{n+1}}{1-q}'),
    Formula('Somme des entiers', 'Sum of integers', r'\sum_{k=1}^{n} k = \frac{n(n+1)}{2}'),
    Formula('Somme des carrés', 'Sum of squares', r'\sum_{k=1}^{n} k^2 = \frac{n(n+1)(2n+1)}{6}'),
  ]),
  FormulaSection('Limites et développements', 'Limits & expansions', Icons.all_inclusive, [
    Formula('Limites remarquables', 'Standard limits', r'\lim_{x\to 0} \frac{\sin x}{x} = 1,\quad \lim_{x\to 0}\frac{e^x - 1}{x} = 1'),
    Formula('Croissances comparées', 'Growth rates', r'\lim_{x\to +\infty} \frac{e^x}{x^n} = +\infty,\quad \lim_{x\to +\infty}\frac{\ln x}{x} = 0'),
    Formula('Taylor', 'Taylor', r'f(x) = \sum_{k=0}^{n} \frac{f^{(k)}(a)}{k!}(x-a)^k + o((x-a)^n)'),
    Formula('Exponentielle', 'Exponential', r'e^x = 1 + x + \frac{x^2}{2!} + \frac{x^3}{3!} + \cdots'),
  ]),
  FormulaSection('Géométrie', 'Geometry', Icons.change_history, [
    Formula('Pythagore', 'Pythagoras', r'a^2 + b^2 = c^2'),
    Formula('Aire du disque', 'Disk area', r'\mathcal{A} = \pi r^2'),
    Formula('Héron', 'Heron', r'\mathcal{A} = \sqrt{p(p-a)(p-b)(p-c)}'),
    Formula('Volume de la sphère', 'Sphere volume', r'V = \frac{4}{3}\pi r^3'),
    Formula('Volume du cône', 'Cone volume', r'V = \frac{1}{3}\pi r^2 h'),
    Formula('Distance', 'Distance', r'AB = \sqrt{(x_B-x_A)^2 + (y_B-y_A)^2}'),
    Formula('Produit scalaire', 'Dot product', r'\vec u\cdot\vec v = \|\vec u\|\,\|\vec v\|\cos\theta'),
    Formula('Équation du cercle', 'Circle equation', r'(x-a)^2 + (y-b)^2 = r^2', plot: 'x^2 + y^2 = 4'),
  ]),
  FormulaSection('Complexes', 'Complex numbers', Icons.blur_circular, [
    Formula('Forme exponentielle', 'Exponential form', r'z = r e^{i\theta} = r(\cos\theta + i\sin\theta)'),
    Formula('Module', 'Modulus', r'|z| = \sqrt{a^2 + b^2}'),
    Formula('Moivre', 'De Moivre', r'(\cos\theta + i\sin\theta)^n = \cos n\theta + i\sin n\theta'),
    Formula('Euler', 'Euler', r'e^{i\pi} + 1 = 0'),
  ]),
  FormulaSection('Probabilités et statistiques', 'Probability & statistics', Icons.casino_outlined, [
    Formula('Probabilité conditionnelle', 'Conditional probability', r'P_B(A) = \frac{P(A\cap B)}{P(B)}'),
    Formula('Bayes', 'Bayes', r'P_B(A) = \frac{P_A(B)P(A)}{P(B)}'),
    Formula('Loi binomiale', 'Binomial law', r'P(X=k) = \binom{n}{k} p^k (1-p)^{n-k}'),
    Formula('Espérance et variance (binomiale)', 'Mean and variance (binomial)', r'E(X) = np,\quad V(X) = np(1-p)'),
    Formula('Loi normale', 'Normal law', r'f(x) = \frac{1}{\sigma\sqrt{2\pi}} e^{-\frac{(x-\mu)^2}{2\sigma^2}}', plot: 'y = exp(-x^2/2)/sqrt(2π)'),
    Formula('Variance', 'Variance', r'V = \frac{1}{n}\sum (x_i - \bar x)^2 = \overline{x^2} - \bar x^2'),
    Formula('Combinaisons', 'Combinations', r'\binom{n}{k} = \frac{n!}{k!(n-k)!}'),
  ]),
  FormulaSection('Finance', 'Finance', Icons.savings_outlined, [
    Formula('Intérêts composés', 'Compound interest', r'C_n = C_0 (1+i)^n'),
    Formula('Mensualité', 'Loan payment', r'M = \frac{C\,i}{1-(1+i)^{-n}}'),
    Formula('VAN', 'NPV', r'\mathrm{VAN} = \sum_{k=0}^{n} \frac{F_k}{(1+t)^k}'),
  ]),
  FormulaSection('Physique', 'Physics', Icons.bolt_outlined, [
    Formula('Loi d\'Ohm', 'Ohm\'s law', r'U = RI'),
    Formula('Énergie cinétique', 'Kinetic energy', r'E_c = \frac{1}{2} m v^2'),
    Formula('Poids', 'Weight', r'P = mg'),
    Formula('Chute libre', 'Free fall', r'z(t) = -\frac{1}{2} g t^2 + v_0 t + z_0', plot: 'y = -4.9x^2 + 10x'),
    Formula('Puissance électrique', 'Electric power', r'P = UI'),
  ]),
];

String _fold(String s) {
  const from = 'àâäéèêëîïôöùûüç';
  const to = 'aaaeeeeiioouuuc';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString();
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final fr = isFr(context);
    final q = _fold(_q.trim());
    final sections = <(FormulaSection, List<Formula>)>[];
    for (final s in kFormulas) {
      final match = q.isEmpty || _fold('${s.fr} ${s.en}').contains(q);
      final items = match ? s.items : s.items.where((f) => _fold('${f.fr} ${f.en} ${f.tex}').contains(q)).toList();
      if (items.isNotEmpty) sections.add((s, items));
    }
    return ModuleScaffold(
      title: fr ? 'Formulaire' : 'Formulas',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SearchBar(
            hintText: fr ? 'Rechercher une formule (ex. : dérivée, Bayes, cône)' : 'Search a formula (e.g. derivative, Bayes, cone)',
            leading: const Icon(Icons.search),
            onChanged: (v) => setState(() => _q = v),
          ),
          const SizedBox(height: 12),
          if (sections.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                fr ? 'Aucune formule ne correspond à « $_q ». Essayez un mot plus court.' : 'No formula matches "$_q". Try a shorter word.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final (s, items) in sections)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                key: PageStorageKey('${s.en}$q'),
                initiallyExpanded: q.isNotEmpty,
                leading: Icon(s.icon),
                title: Text(fr ? s.fr : s.en, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${items.length} ${fr ? 'formules' : 'formulas'}'),
                children: [
                  for (final f in items)
                    ListTile(
                      title: Text(fr ? f.fr : f.en, style: Theme.of(context).textTheme.bodySmall),
                      subtitle: Padding(padding: const EdgeInsets.only(top: 6), child: MathView(f.tex, fontSize: 17)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (f.plot != null)
                            IconButton(
                              tooltip: fr ? 'Tracer' : 'Plot',
                              icon: const Icon(Icons.show_chart),
                              onPressed: () => openInGraph(context, [f.plot!]),
                            ),
                          CopyButton(text: f.tex),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
