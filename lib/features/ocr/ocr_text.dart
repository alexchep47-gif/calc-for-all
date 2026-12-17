/// Nettoyage du texte reconnu par l'OCR pour en faire une expression
/// compréhensible par le moteur. Fonction pure, testée unitairement.
String normalizeOcrText(String raw) {
  var s = raw.replaceAll('\u00A0', ' ').replaceAll(RegExp(r'[\r\n\t]+'), ' ');
  const map = {
    '×': '*', '·': '*', '∙': '*', '÷': '/', ':': '/',
    '−': '-', '–': '-', '—': '-',
    '²': '^2', '³': '^3', '⁴': '^4',
    '√': 'sqrt', 'Π': 'π',
    '≤': '<=', '≥': '>=', '∞': 'inf',
    '’': "'", '‘': "'",
  };
  s = s.replaceAllMapped(RegExp('[×·∙÷:−–—²³⁴√Π≤≥∞’‘]'), (m) => map[m.group(0)!]!);
  // Virgule décimale entre deux chiffres → point
  s = s.replaceAllMapped(RegExp(r'(\d),(\d)'), (m) => '${m[1]}.${m[2]}');
  // Confusions lettre/chiffre fréquentes, seulement entourées de chiffres
  s = s.replaceAllMapped(RegExp(r'(?<=\d)[oO](?=\d|\b)'), (_) => '0');
  s = s.replaceAllMapped(RegExp(r'(?<=\d)[lI](?=\d)'), (_) => '1');
  // Fonctions collées : sinx → sin(x), 5in → sin, c0s → cos
  s = s.replaceAll(RegExp(r'\b5in', caseSensitive: false), 'sin');
  s = s.replaceAll(RegExp(r'\bc0s', caseSensitive: false), 'cos');
  s = s.replaceAll(RegExp(r'\b5qrt', caseSensitive: false), 'sqrt');
  s = s.replaceAllMapped(
    RegExp(r'\b(sin|cos|tan|ln|log|exp|sqrt)\s*([a-z0-9])\b', caseSensitive: false),
    (m) => '${m[1]!.toLowerCase()}(${m[2]})',
  );
  // « y = » ou « f(x) = » en tête : on garde l'expression complète
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  // Point final ou signe égal orphelin
  s = s.replaceAll(RegExp(r'[.;]+$'), '');
  return s;
}
