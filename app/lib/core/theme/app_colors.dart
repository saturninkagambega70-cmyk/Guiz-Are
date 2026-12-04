/// Jetons de couleurs QuizArena — **source unique de vérité**.
///
/// Valeurs reprises à l'identique du `:root` de quizarena.dev et du
/// [design style guide](https://design-style-guide.quizarena.dev/).
///
/// Règle QuizArena (Best Practices) :
/// > « We are strongly opinionated about adding new variables/tokens to the
/// > colors. After careful research, the colors have been chosen to respect
/// > the QuizArena brand identity, developer experience, and accessibility. »
///
/// Concrètement : **aucune couleur en dur ailleurs dans l'application**.
/// Si un besoin n'existe pas dans cette liste, on réutilise un jeton existant
/// plutôt que d'en créer un. `analysis_options.yaml` et les tests font foi.
library;

import 'package:material_ui/material_ui.dart';

/// Paires de mise en page : un fond clair et son équivalent sombre, à contraste
/// égal. Inverser la paire conserve la hiérarchie visuelle — c'est le mécanisme
/// qui rend le thème clair/sombre sans réécrire les composants.
abstract final class AppGray {
  static const Color gray00 = Color(0xFFFFFFFF);
  static const Color gray05 = Color(0xFFF5F6F7);
  static const Color gray10 = Color(0xFFDFDFE2);
  static const Color gray15 = Color(0xFFD0D0D5);
  static const Color gray40 = Color(0xFF939393);
  static const Color gray45 = Color(0xFF858591);
  static const Color gray50 = Color(0xFF626262);
  static const Color gray75 = Color(0xFF2D6A4F);
  static const Color gray80 = Color(0xFF1B5E45);
  static const Color gray85 = Color(0xFF134E3A);
  static const Color gray90 = Color(0xFF0B3D2E);
}

/// Accents **primaires** : réservés à un fond sombre.
abstract final class AppAccentPrimary {
  static const Color purple = Color(0xFFDBB8FF);
  static const Color yellow = Color(0xFFF1BE32);
  static const Color blue = Color(0xFF99C9FF);
  static const Color green = Color(0xFFACD157);
}

/// Accents **secondaires** : réservés à un fond clair.
abstract final class AppAccentSecondary {
  static const Color purple = Color(0xFF5A01A7);
  static const Color yellow = Color(0xFF4D3800);
  static const Color blue = Color(0xFF002EAD);
  static const Color green = Color(0xFF00471B);
}

/// Sémantique : les jetons réellement utilisés par l'interface, déjà nommés
/// par intention (et non par valeur) pour que les composants restent lisibles.
abstract final class AppColors {
  // ---------------------------------------------------------------- Fond/texte
  /// Fond principal (paire la plus contrastée : contenu sur fond primaire).
  static const Color background = AppGray.gray05;

  /// Surface élevée : cartes, champs, feuilles.
  static const Color surface = AppGray.gray00;

  /// Texte principal sur [background] / [surface].
  static const Color onBackground = AppGray.gray90;

  /// Texte secondaire (labels, métadonnées, icônes inactives).
  static const Color onBackgroundMuted = AppGray.gray50;

  /// Barre d'application et pieds de page « command line ».
  static const Color appBarBackground = AppGray.gray90;
  static const Color onAppBar = AppGray.gray00;

  // ------------------------------------------------------------------- Actions
  /// Bouton principal (CTA) — le jaune QuizArena.
  static const Color primary = Color(0xFFF1BE32);
  static const Color onPrimary = AppGray.gray90;

  /// Lien / action secondaire : le bleu de focus de QuizArena.
  static const Color link = Color(0xFF198EEE);
  static const Color onLink = AppGray.gray00;

  /// Bordures : 3px pour les boutons, 1.5px pour les champs.
  static const Color outline = AppGray.gray45;
  static const Color outlineStrong = AppGray.gray90;

  // ----------------------------------------------------------------- Sémantique
  static const Color success = Color(0xFFACD157);
  static const Color onSuccess = AppGray.gray90;

  static const Color danger = Color(0xFFF82153);
  static const Color onDanger = AppGray.gray00;

  static const Color warning = Color(0xFFFFBF00);
  static const Color onWarning = AppGray.gray90;

  /// Inverse du thème : snackbars et bandeaux sur fond sombre.
  static const Color inverseSurface = AppGray.gray90;
  static const Color onInverseSurface = AppGray.gray00;
}
