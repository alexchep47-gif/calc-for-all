# Calc for all 4.0

Calculatrice scientifique et suite d'outils mathématiques en Flutter (Android, iOS, Web), du collège à l'université. Tout le calcul se fait sur l'appareil, sans connexion et sans compte.

Version Web : https://calc-for-all-web.vercel.app/app/

## Modules

| Groupe | Module | Points forts |
|---|---|---|
| Essentiels | Calculatrice | Résultats exacts (fractions, √, π), développement décimal périodique, complexes, calcul littéral, mémoires `a = 5`, `ans`, clavier mathématique, degrés / radians |
| | Grapheur | Fonctions, `x = g(y)`, implicites, inégalités (régions), polaires, paramétriques, points, curseurs animés, fonctions nommées `f(x) = …`, restrictions `{0 < x < 2}`, racines / extremums / intersections cliquables, export PNG et PDF |
| Algèbre | Équations | Polynômes de degré n (racines rationnelles exactes, complexes, forme factorisée), équations quelconques, étapes |
| | Systèmes et inéquations | Gauss exact (fractions), solutions paramétriques, systèmes non linéaires, inéquations à 1 variable, régions à 2 variables dans le grapheur |
| | Matrices | Déterminant, inverse (Gauss-Jordan détaillé), FE/FER, rang, noyau, puissance, valeurs et vecteurs propres exacts |
| | Nombres complexes | Formes algébrique, trigonométrique et exponentielle, racines n-ièmes, plan d'Argand |
| | Arithmétique | Premiers, facteurs, diviseurs, φ, PGCD / PPCM (Euclide, Bézout), congruences, bases 2 à 36 |
| Analyse | Dérivées et intégrales | Dérivées formelles jusqu'à l'ordre 4 avec règles, tangente ; primitives formelles et intégrales définies (exactes ou Gauss-Kronrod, bornes infinies) ; limites ; étude complète (domaine, parité, asymptotes, tableaux de signes et de variations) |
| | Suites | Arithmétiques, géométriques, explicites, récurrentes : termes, sommes, monotonie, limite, graphique |
| | Cercle trigonométrique | Angle à faire glisser, valeurs exactes des angles multiples de 15° |
| Données | Statistiques | 1 variable (pondérée), classes, 2 variables avec 7 modèles de régression (dont Mayer), graphiques |
| | Probabilités | 10 lois (normale, binomiale, Poisson, Student, χ², Fisher…), P(X ≤ b), quantiles, dénombrement |
| | Finance | Intérêts composés avec versements, emprunt et tableau d'amortissement, pourcentages et TVA, VAN / TRI |
| Outils | Convertisseur | Unités par catégorie, devises (FCFA, euro… taux modifiables) |
| | Géométrie | Pythagore, triangle quelconque, Thalès, aires, volumes, deux points, vecteurs 3D |
| | Exercices | Générateur à 3 niveaux (équations, fractions, dérivées, systèmes…), correction détaillée, score et série |
| | Formulaire | Formules recherchables, rendu TeX, copie, tracé direct |
| | Scanner | Photo d'un exercice → expression modifiable → calcul, résolution ou tracé (ML Kit sur mobile, Tesseract.js sur le Web, sans envoi de l'image) |

Également : recherche avec calcul rapide sur l'accueil, favoris, historique, thème clair / sombre / OLED, taille du texte, français / anglais.

## Architecture

```text
lib/
  math/        moteur pur Dart, sans Flutter (parseur, évaluation réelle et complexe,
               dérivation et intégration formelles, simplification, solveurs,
               algèbre linéaire exacte, lois de probabilité, statistiques, unités)
  graph/       grapheur : modèle, échantillonnage adaptatif, marching squares,
               points remarquables, contrôleur, peintre
  features/    un dossier par module (écran + logique propre)
  widgets/     composants partagés (clavier mathématique, éditeur de matrice, TeX…)
  core/        réglages, historique, thème, registre des modules, export PDF / PNG
test/          moteur (avec l'oracle math_expressions), grapheur, modules, ouverture des écrans
```

Bibliothèques : `rational` (fractions exactes), `data` (fonctions spéciales et lois), `flutter_math_fork` (TeX), `pdf` / `printing` / `share_plus` (export), `google_mlkit_text_recognition` + `image_picker` (scanner). Tesseract.js 5.1.1 (Apache-2.0) est hébergé dans `web/vendor/`.

## Développement

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d chrome
flutter build web --release --no-web-resources-cdn --base-href /app/
flutter build apk --release
```

Flutter 3.50 ou plus récent (Dart 3.12+).

## Intégration continue

- `build.yml` : à chaque push sur `main` et sur chaque pull request vers `main`, analyse + tests (bloquants), puis APK universel (contrôle des architectures + lancement réel sur émulateur Android 10) et version Web ; le déploiement Vercel (secret `GH_PAT`) n'a lieu que hors pull request.
- `release.yml` : pousser un tag `v*` égal à la version du `pubspec.yaml` (`git tag v4.0.0 && git push origin v4.0.0`) relance analyse + tests, puis crée la release GitHub avec l'APK universel, le build Web zippé et `SHA256SUMS.txt`. Si la release existe déjà, ses fichiers sont remplacés. Un tag avec tiret (`v4.1.0-beta.1`) donne une préversion. Relançable à la main (onglet Actions, « Release »).
- `deploy-web.yml` : aperçu Web sur GitHub Pages.

Avant une publication sur le Play Store, remplacer la clé de signature de debug par une clé dédiée (voir `android/app/build.gradle`).
