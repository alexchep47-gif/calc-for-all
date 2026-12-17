/// Conversion d'unités (facteurs exacts SI) et de devises.
library;

class Unit {
  final String id;
  final String fr;
  final String en;
  final double factor; // vers l'unité de base
  final double offset; // pour les températures : base = v·factor + offset
  const Unit(this.id, this.fr, this.en, this.factor, [this.offset = 0]);
  String name(bool french) => french ? fr : en;
}

class UnitCategory {
  final String id, fr, en;
  final List<Unit> units;
  const UnitCategory(this.id, this.fr, this.en, this.units);
  String name(bool french) => french ? fr : en;
}

double convert(double v, Unit from, Unit to) {
  final base = v * from.factor + from.offset;
  return (base - to.offset) / to.factor;
}

const unitCategories = <UnitCategory>[
  UnitCategory('length', 'Longueur', 'Length', [
    Unit('km', 'kilomètre (km)', 'kilometre (km)', 1000),
    Unit('m', 'mètre (m)', 'metre (m)', 1),
    Unit('dm', 'décimètre (dm)', 'decimetre (dm)', 0.1),
    Unit('cm', 'centimètre (cm)', 'centimetre (cm)', 0.01),
    Unit('mm', 'millimètre (mm)', 'millimetre (mm)', 0.001),
    Unit('um', 'micromètre (µm)', 'micrometre (µm)', 1e-6),
    Unit('nm', 'nanomètre (nm)', 'nanometre (nm)', 1e-9),
    Unit('mi', 'mile (mi)', 'mile (mi)', 1609.344),
    Unit('yd', 'yard (yd)', 'yard (yd)', 0.9144),
    Unit('ft', 'pied (ft)', 'foot (ft)', 0.3048),
    Unit('in', 'pouce (in)', 'inch (in)', 0.0254),
    Unit('nmi', 'mille marin', 'nautical mile', 1852),
    Unit('au', 'unité astronomique (ua)', 'astronomical unit (au)', 149597870700),
    Unit('ly', 'année-lumière (al)', 'light-year (ly)', 9460730472580800),
  ]),
  UnitCategory('area', 'Aire', 'Area', [
    Unit('km2', 'km²', 'km²', 1e6),
    Unit('ha', 'hectare (ha)', 'hectare (ha)', 1e4),
    Unit('a', 'are (a)', 'are (a)', 100),
    Unit('m2', 'm²', 'm²', 1),
    Unit('dm2', 'dm²', 'dm²', 1e-2),
    Unit('cm2', 'cm²', 'cm²', 1e-4),
    Unit('mm2', 'mm²', 'mm²', 1e-6),
    Unit('acre', 'acre', 'acre', 4046.8564224),
    Unit('ft2', 'pied²', 'ft²', 0.09290304),
    Unit('in2', 'pouce²', 'in²', 0.00064516),
  ]),
  UnitCategory('volume', 'Volume', 'Volume', [
    Unit('m3', 'm³', 'm³', 1),
    Unit('dm3', 'dm³', 'dm³', 1e-3),
    Unit('cm3', 'cm³', 'cm³', 1e-6),
    Unit('L', 'litre (L)', 'litre (L)', 1e-3),
    Unit('dL', 'décilitre (dL)', 'decilitre (dL)', 1e-4),
    Unit('cL', 'centilitre (cL)', 'centilitre (cL)', 1e-5),
    Unit('mL', 'millilitre (mL)', 'millilitre (mL)', 1e-6),
    Unit('galUS', 'gallon US', 'US gallon', 0.003785411784),
    Unit('galUK', 'gallon UK', 'UK gallon', 0.00454609),
    Unit('ft3', 'pied³', 'ft³', 0.028316846592),
  ]),
  UnitCategory('mass', 'Masse', 'Mass', [
    Unit('t', 'tonne (t)', 'tonne (t)', 1000),
    Unit('q', 'quintal (q)', 'quintal (q)', 100),
    Unit('kg', 'kilogramme (kg)', 'kilogram (kg)', 1),
    Unit('g', 'gramme (g)', 'gram (g)', 1e-3),
    Unit('mg', 'milligramme (mg)', 'milligram (mg)', 1e-6),
    Unit('ug', 'microgramme (µg)', 'microgram (µg)', 1e-9),
    Unit('lb', 'livre (lb)', 'pound (lb)', 0.45359237),
    Unit('oz', 'once (oz)', 'ounce (oz)', 0.028349523125),
    Unit('ct', 'carat', 'carat', 0.0002),
  ]),
  UnitCategory('time', 'Temps', 'Time', [
    Unit('y', 'année (365,25 j)', 'year (365.25 d)', 31557600),
    Unit('wk', 'semaine', 'week', 604800),
    Unit('d', 'jour', 'day', 86400),
    Unit('h', 'heure', 'hour', 3600),
    Unit('min', 'minute', 'minute', 60),
    Unit('s', 'seconde', 'second', 1),
    Unit('ms', 'milliseconde', 'millisecond', 1e-3),
    Unit('us', 'microseconde', 'microsecond', 1e-6),
  ]),
  UnitCategory('speed', 'Vitesse', 'Speed', [
    Unit('mps', 'm/s', 'm/s', 1),
    Unit('kmh', 'km/h', 'km/h', 1 / 3.6),
    Unit('mph', 'mi/h', 'mph', 0.44704),
    Unit('kn', 'nœud', 'knot', 1852 / 3600),
    Unit('fps', 'pied/s', 'ft/s', 0.3048),
    Unit('c', 'vitesse de la lumière (c)', 'speed of light (c)', 299792458),
  ]),
  UnitCategory('temperature', 'Température', 'Temperature', [
    Unit('C', 'degré Celsius (°C)', 'Celsius (°C)', 1, 273.15),
    Unit('K', 'kelvin (K)', 'kelvin (K)', 1),
    Unit('F', 'degré Fahrenheit (°F)', 'Fahrenheit (°F)', 5 / 9, 273.15 - 32 * 5 / 9),
  ]),
  UnitCategory('energy', 'Énergie', 'Energy', [
    Unit('J', 'joule (J)', 'joule (J)', 1),
    Unit('kJ', 'kilojoule (kJ)', 'kilojoule (kJ)', 1e3),
    Unit('cal', 'calorie (cal)', 'calorie (cal)', 4.184),
    Unit('kcal', 'kilocalorie (kcal)', 'kilocalorie (kcal)', 4184),
    Unit('Wh', 'wattheure (Wh)', 'watt-hour (Wh)', 3600),
    Unit('kWh', 'kilowattheure (kWh)', 'kilowatt-hour (kWh)', 3.6e6),
    Unit('eV', 'électronvolt (eV)', 'electronvolt (eV)', 1.602176634e-19),
    Unit('BTU', 'BTU', 'BTU', 1055.05585262),
  ]),
  UnitCategory('power', 'Puissance', 'Power', [
    Unit('W', 'watt (W)', 'watt (W)', 1),
    Unit('kW', 'kilowatt (kW)', 'kilowatt (kW)', 1e3),
    Unit('MW', 'mégawatt (MW)', 'megawatt (MW)', 1e6),
    Unit('hp', 'cheval-vapeur (ch)', 'metric horsepower', 735.49875),
    Unit('hpUS', 'horsepower (hp)', 'horsepower (hp)', 745.69987158227022),
  ]),
  UnitCategory('pressure', 'Pression', 'Pressure', [
    Unit('Pa', 'pascal (Pa)', 'pascal (Pa)', 1),
    Unit('hPa', 'hectopascal (hPa)', 'hectopascal (hPa)', 100),
    Unit('kPa', 'kilopascal (kPa)', 'kilopascal (kPa)', 1000),
    Unit('bar', 'bar', 'bar', 1e5),
    Unit('atm', 'atmosphère (atm)', 'atmosphere (atm)', 101325),
    Unit('mmHg', 'mmHg', 'mmHg', 133.322387415),
    Unit('psi', 'psi', 'psi', 6894.757293168),
  ]),
  UnitCategory('force', 'Force', 'Force', [
    Unit('N', 'newton (N)', 'newton (N)', 1),
    Unit('kN', 'kilonewton (kN)', 'kilonewton (kN)', 1000),
    Unit('kgf', 'kilogramme-force', 'kilogram-force', 9.80665),
    Unit('lbf', 'livre-force', 'pound-force', 4.4482216152605),
    Unit('dyn', 'dyne', 'dyne', 1e-5),
  ]),
  UnitCategory('angle', 'Angle', 'Angle', [
    Unit('deg', 'degré (°)', 'degree (°)', 3.14159265358979323846 / 180),
    Unit('rad', 'radian (rad)', 'radian (rad)', 1),
    Unit('grad', 'grade (gon)', 'gradian (gon)', 3.14159265358979323846 / 200),
    Unit('turn', 'tour', 'turn', 2 * 3.14159265358979323846),
    Unit('arcmin', 'minute d\'arc', 'arcminute', 3.14159265358979323846 / 10800),
    Unit('arcsec', 'seconde d\'arc', 'arcsecond', 3.14159265358979323846 / 648000),
  ]),
  UnitCategory('data', 'Données', 'Data', [
    Unit('bit', 'bit', 'bit', 1 / 8),
    Unit('B', 'octet (o)', 'byte (B)', 1),
    Unit('kB', 'kilooctet (ko)', 'kilobyte (kB)', 1e3),
    Unit('MB', 'mégaoctet (Mo)', 'megabyte (MB)', 1e6),
    Unit('GB', 'gigaoctet (Go)', 'gigabyte (GB)', 1e9),
    Unit('TB', 'téraoctet (To)', 'terabyte (TB)', 1e12),
    Unit('KiB', 'kibioctet (Kio)', 'kibibyte (KiB)', 1024),
    Unit('MiB', 'mébioctet (Mio)', 'mebibyte (MiB)', 1048576),
    Unit('GiB', 'gibioctet (Gio)', 'gibibyte (GiB)', 1073741824),
  ]),
  UnitCategory('frequency', 'Fréquence', 'Frequency', [
    Unit('Hz', 'hertz (Hz)', 'hertz (Hz)', 1),
    Unit('kHz', 'kilohertz (kHz)', 'kilohertz (kHz)', 1e3),
    Unit('MHz', 'mégahertz (MHz)', 'megahertz (MHz)', 1e6),
    Unit('GHz', 'gigahertz (GHz)', 'gigahertz (GHz)', 1e9),
    Unit('rpm', 'tour/min', 'rpm', 1 / 60),
  ]),
  UnitCategory('fuel', 'Consommation', 'Fuel economy', [
    // base : km/L (les L/100 km sont gérés à part car inverses)
    Unit('kmL', 'km/L', 'km/L', 1),
    Unit('mpgUS', 'mpg (US)', 'mpg (US)', 0.425143707),
    Unit('mpgUK', 'mpg (UK)', 'mpg (UK)', 0.354006189),
  ]),
];

/// Devises : nombre de francs CFA (XAF) pour 1 unité.
/// L'euro est à parité fixe (655,957 XAF) ; les autres taux sont indicatifs
/// et modifiables par l'utilisateur (application hors ligne).
const Map<String, double> defaultCurrencyRates = {
  'XAF': 1,
  'XOF': 1,
  'EUR': 655.957,
  'USD': 605,
  'GBP': 765,
  'CHF': 690,
  'CAD': 440,
  'CNY': 83,
  'JPY': 4.05,
  'NGN': 0.39,
  'GHS': 40,
  'MAD': 61,
  'DZD': 4.5,
  'TND': 195,
  'ZAR': 33,
  'INR': 7.2,
  'BRL': 110,
  'AED': 165,
  'SAR': 161,
};

const Map<String, String> currencyNames = {
  'XAF': 'Franc CFA (CEMAC)',
  'XOF': 'Franc CFA (UEMOA)',
  'EUR': 'Euro',
  'USD': 'Dollar US',
  'GBP': 'Livre sterling',
  'CHF': 'Franc suisse',
  'CAD': 'Dollar canadien',
  'CNY': 'Yuan',
  'JPY': 'Yen',
  'NGN': 'Naira',
  'GHS': 'Cedi',
  'MAD': 'Dirham marocain',
  'DZD': 'Dinar algérien',
  'TND': 'Dinar tunisien',
  'ZAR': 'Rand',
  'INR': 'Roupie indienne',
  'BRL': 'Réal',
  'AED': 'Dirham (EAU)',
  'SAR': 'Riyal saoudien',
};

// ===================================================================
// Bases de numération
// ===================================================================

const _digits = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';

/// Convertit un entier (éventuellement signé) ou un nombre à virgule
/// d'une base à une autre (2 à 36). Partie fractionnaire : 24 chiffres max.
String convertBase(String input, int from, int to, {int fracDigits = 24}) {
  var s = input.trim().toUpperCase().replaceAll(' ', '').replaceAll(',', '.');
  if (s.isEmpty) throw const FormatException('vide');
  final neg = s.startsWith('-');
  if (neg) s = s.substring(1);
  final parts = s.split('.');
  if (parts.length > 2) throw const FormatException('nombre invalide');
  var intVal = BigInt.zero;
  final bf = BigInt.from(from);
  for (final c in parts[0].split('')) {
    final d = _digits.indexOf(c);
    if (d < 0 || d >= from) throw FormatException('chiffre « $c » invalide en base $from');
    intVal = intVal * bf + BigInt.from(d);
  }
  var out = intVal.toRadixString(to).toUpperCase();
  if (parts.length == 2 && parts[1].isNotEmpty) {
    // partie fractionnaire exacte : num/den
    var num = BigInt.zero, den = BigInt.one;
    for (final c in parts[1].split('')) {
      final d = _digits.indexOf(c);
      if (d < 0 || d >= from) throw FormatException('chiffre « $c » invalide en base $from');
      num = num * bf + BigInt.from(d);
      den *= bf;
    }
    final buf = StringBuffer();
    final bt = BigInt.from(to);
    for (var i = 0; i < fracDigits && num != BigInt.zero; i++) {
      num *= bt;
      buf.write(_digits[(num ~/ den).toInt()]);
      num = num % den;
    }
    if (buf.isNotEmpty) out = '$out.$buf${num != BigInt.zero ? '…' : ''}';
  }
  return neg ? '-$out' : out;
}
