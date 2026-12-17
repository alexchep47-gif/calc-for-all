/// Arithmétique : décomposition en facteurs premiers, diviseurs, PGCD
/// (algorithme d'Euclide détaillé), Bézout, inverse modulaire, congruences.
library;

/// Facteurs premiers (p, exposant) — divisions successives puis
/// rho de Pollard pour les grands facteurs.
List<(BigInt, int)> factorize(BigInt n) {
  n = n.abs();
  final out = <BigInt, int>{};
  if (n < BigInt.two) return [];
  void add(BigInt p) => out[p] = (out[p] ?? 0) + 1;
  for (final p in [2, 3, 5]) {
    final bp = BigInt.from(p);
    while (n % bp == BigInt.zero) {
      add(bp);
      n ~/= bp;
    }
  }
  var d = BigInt.from(7);
  final inc = [4, 2, 4, 2, 4, 6, 2, 6];
  var i = 0;
  final limit = BigInt.from(1000000);
  while (d * d <= n && d < limit) {
    while (n % d == BigInt.zero) {
      add(d);
      n ~/= d;
    }
    d += BigInt.from(inc[i++ % 8]);
  }
  if (n > BigInt.one) {
    for (final f in _pollard(n)) {
      add(f);
    }
  }
  final keys = out.keys.toList()..sort();
  return [for (final k in keys) (k, out[k]!)];
}

bool isProbablePrime(BigInt n) {
  if (n < BigInt.two) return false;
  for (final p in [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37]) {
    final bp = BigInt.from(p);
    if (n == bp) return true;
    if (n % bp == BigInt.zero) return false;
  }
  var d = n - BigInt.one;
  var s = 0;
  while (d.isEven) {
    d >>= 1;
    s++;
  }
  for (final a in [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37]) {
    var x = BigInt.from(a).modPow(d, n);
    if (x == BigInt.one || x == n - BigInt.one) continue;
    var comp = true;
    for (var r = 1; r < s; r++) {
      x = x.modPow(BigInt.two, n);
      if (x == n - BigInt.one) {
        comp = false;
        break;
      }
    }
    if (comp) return false;
  }
  return true;
}

List<BigInt> _pollard(BigInt n) {
  if (n == BigInt.one) return [];
  if (isProbablePrime(n)) return [n];
  for (var c = 1; c < 50; c++) {
    var x = BigInt.two, y = BigInt.two, d = BigInt.one;
    final bc = BigInt.from(c);
    BigInt f(BigInt v) => (v * v + bc) % n;
    var steps = 0;
    while (d == BigInt.one && steps < 200000) {
      x = f(x);
      y = f(f(y));
      d = (x - y).abs().gcd(n);
      steps++;
    }
    if (d != n && d != BigInt.one) {
      return [..._pollard(d), ..._pollard(n ~/ d)]..sort();
    }
  }
  return [n];
}

String formatFactorization(List<(BigInt, int)> f) {
  if (f.isEmpty) return '1';
  const sup = '⁰¹²³⁴⁵⁶⁷⁸⁹';
  String s(int e) => e == 1 ? '' : e.toString().split('').map((c) => sup[int.parse(c)]).join();
  return f.map((p) => '${p.$1}${s(p.$2)}').join(' × ');
}

List<BigInt> divisors(BigInt n) {
  final f = factorize(n);
  var ds = [BigInt.one];
  for (final (p, e) in f) {
    final next = <BigInt>[];
    for (final d in ds) {
      var pk = BigInt.one;
      for (var k = 0; k <= e; k++) {
        next.add(d * pk);
        pk *= p;
      }
    }
    ds = next;
  }
  ds.sort();
  return ds;
}

/// Algorithme d'Euclide avec les étapes « a = b × q + r ».
(BigInt, List<String>) euclid(BigInt a, BigInt b) {
  a = a.abs();
  b = b.abs();
  final steps = <String>[];
  while (b != BigInt.zero) {
    final q = a ~/ b, r = a % b;
    steps.add('$a = $b × $q + $r');
    a = b;
    b = r;
  }
  return (a, steps);
}

/// Bézout : a·u + b·v = pgcd(a, b).
(BigInt g, BigInt u, BigInt v) bezout(BigInt a, BigInt b) {
  var oldR = a, r = b;
  var oldS = BigInt.one, s = BigInt.zero;
  var oldT = BigInt.zero, t = BigInt.one;
  while (r != BigInt.zero) {
    final q = oldR ~/ r;
    (oldR, r) = (r, oldR - q * r);
    (oldS, s) = (s, oldS - q * s);
    (oldT, t) = (t, oldT - q * t);
  }
  if (oldR.isNegative) return (-oldR, -oldS, -oldT);
  return (oldR, oldS, oldT);
}

BigInt? modInverse(BigInt a, BigInt m) {
  final (g, u, _) = bezout(a % m, m);
  if (g != BigInt.one) return null;
  return u % m;
}

/// Indicatrice d'Euler.
BigInt eulerPhi(BigInt n) {
  var r = n;
  for (final (p, _) in factorize(n)) {
    r = r ~/ p * (p - BigInt.one);
  }
  return r;
}

/// Nombres premiers jusqu'à n (crible d'Ératosthène).
List<int> primesUpTo(int n) {
  if (n < 2) return [];
  final sieve = List.filled(n + 1, true);
  sieve[0] = sieve[1] = false;
  for (var i = 2; i * i <= n; i++) {
    if (sieve[i]) {
      for (var j = i * i; j <= n; j += i) {
        sieve[j] = false;
      }
    }
  }
  return [for (var i = 2; i <= n; i++) if (sieve[i]) i];
}
