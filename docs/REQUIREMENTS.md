# REQUIREMENTS — Matrice de conformité QuizArena

> **Règle du projet** : une exigence n'est cochée que si (a) le code existe ET (b) un test la couvre
> ET (c) un membre du groupe peut l'expliquer à la soutenance.
> Source : `project_book.pdf` (Project Book, Dr Lebian Wilfried NIKIEMA).
> Sujet : **T17 – QuizArena** · Feature avancé retenu : **quiz en direct temps réel (WebSocket)**.

Légende : `⬜` pas commencé · `🟨` en cours · `✅` fait + testé · `❌` bloqué (à remonter tôt au prof)

---

## 0. Fonctions core (fiche T17) — perte de points garantie si absent

| # | Exigence | État | Preuve (code / test) |
|---|---|---|---|
| C1 | Enseignant crée des QCM (choix multiples) avec minuteur | ⬜ | |
| C2 | Étudiant rejoint un cours avec un code | ⬜ | |
| C3 | Étudiant passe un quiz **une seule fois** | ⬜ | |
| C4 | **Notation automatique côté serveur** | ⬜ | |
| C5 | Résultats par question **et** par étudiant | ⬜ | |
| C6 | Classement (leaderboard) | ⬜ | |

### Règles serveur (§4 T17 — là où les points se perdent, les tester en premier)

| # | Règle | État | Test |
|---|---|---|---|
| R1 | Les bonnes réponses ne sont **jamais** envoyées au client avant soumission | ⬜ | |
| R2 | Le minuteur est imposé **côté serveur** (pas de confiance au client) | ⬜ | |
| R3 | Une seule tentative par étudiant (sauf autorisation explicite) | ⬜ | |

---

## 1. API — Node.js + MongoDB (§3.1)

| # | Exigence | État | Preuve |
|---|---|---|---|
| A1 | Node ≥24, Express 5, Mongoose, TypeScript type-checké en CI | 🟨 | `api/package.json`, CI |
| A2 | Couches : routes, controllers, services, models — un module par ressource | ⬜ | |
| A3 | Config en variables d'env, validées au démarrage · aucun secret en Git | 🟨 | `.env.example`, CI secret check |
| A4 | Tout body/query/path validé par schéma (Zod) · champs inconnus droppés | ⬜ | |
| A5 | Format d'erreur unique + codes HTTP significatifs | ⬜ | |
| A6 | Argon2id · access token court · refresh rotatif hashé · logout révoque | ⬜ | |
| A7 | Autorisation objet sur chaque ressource · ≥1 règle avec rôles (teacher/student) | ⬜ | |
| A8 | ≥3 ressources liées entre elles (courses → quizzes → questions → attempts) | ⬜ | |
| A9 | Pagination sur chaque liste · page size capée · filtre/recherche sur ≥1 liste | ⬜ | |
| A10 | Index sur les champs filtrés et triés | ⬜ | |
| A11 | helmet, rate limiting sur l'auth, limite de taille de body | ⬜ | |
| A12 | Tests d'intégration : auth + opérations principales + **1 test d'autorisation par ressource** (user B ≠ user A) | ⬜ | |
| A13 | Doc API : table d'endpoints README + fichier `requests.http` | ⬜ | |
| A14 | API déployée en HTTPS (Atlas + hébergeur) | ⬜ | |

## 2. App Flutter (§3.2)

| # | Exigence | État | Preuve |
|---|---|---|---|
| F1 | Flutter stable · feature-first domain/data/presentation · domain sans Flutter/Dio | ⬜ | |
| F2 | BLoC/Cubit pour l'état · aucune logique métier dans les widgets | ⬜ | |
| F3 | Contrats de repository dans domain · implémentations dans data · failures mappées une fois (Result/Failure) | ⬜ | |
| F4 | DI avec composition root unique (get_it) | ⬜ | |
| F5 | Navigation déclarative + garde de route liée à l'état d'auth (go_router) | ⬜ | |
| F6 | Tokens en storage sécurisé · refresh automatique concurrence-safe | ⬜ | |
| F7 | Chaque écran qui charge : loading / empty / error+retry / content distincts | ⬜ | |
| F8 | ≥1 update optimiste avec rollback · ≥1 transformer d'événement délibéré (debounce search…) | ⬜ | |
| F9 | Cache puis network pour la liste principale (démarrage offline) | ⬜ | |
| F10 | Forms validés côté client · erreurs serveur 422 affichées près des champs | ⬜ | |
| F11 | `bloc_test` pour chaque bloc/cubit avec logique (succès + échec) | ⬜ | |
| F12 | `flutter analyze` propre (flutter_lints+) · code formaté | ⬜ | |
| F13 | URL API via `--dart-define`, pas dans le code source | ⬜ | |
| F14 | Build release (APK) installé et démontré sur un vrai téléphone | ⬜ | |

## 3. Pratiques d'équipe (§3.3)

| # | Exigence | État | Preuve |
|---|---|---|---|
| P1 | Monorepo unique `api/` + `app/` · instructeur invité dès M0 | 🟨 | repo créé |
| P2 | Branches + PR revues · aucun push direct sur main après M1 | ⬜ | |
| P3 | CI sur chaque PR : typecheck+tests API · format+analyze+tests app | 🟨 | `.github/workflows/ci.yml` |
| P4 | Tableau d'issues à jour | ⬜ | |
| P5 | Historique Git montrant la contribution de chacin sur toute la période | ⬜ | |

## 4. Feature avancé (§3.4) — au moins un

| # | Feature | État | Preuve |
|---|---|---|---|
| AD1 | **Quiz en direct temps réel (WebSocket/SSE)** : un changement opé par un utilisateur apparaît sur l'autre appareil sans refresh — *décision du groupe* | ⬜ | |
| AD2+ | Bonus possibles (+2 pts chacun) : push FCM, analytics (pipeline Mongo), i18n FR/EN… | ⬜ | |

## 5. Interdits (§3.5) — vérifier avant chaque merge

- ⬜ Aucun backend-as-a-service (Firebase/Supabase/Appwrite) pour les données core
- ⬜ Aucun state management autre que BLoC/Cubit
- ⬜ Aucune ligne de code que le groupe ne sait pas expliquer (y compris généré par IA)

---

## 6. Livrables (§5) et jalons

| Jalon | Date | Livrable | État |
|---|---|---|---|
| M0 | S1 | Membres + sujet T17 + repo partagé (prof invité) | 🟨 repo créé |
| M1 | fin S2 | `docs/design.pdf` (6-10 p.) : user stories, modèle de données, table d'endpoints, wireframes, diagrammes, plan | ⬜ |
| M2 | fin S4 | Auth bout-en-bout (register/login/refresh/logout), 1 ressource listée dans l'app, CI verte, API déployée | ⬜ |
| M3 | fin S6 | Toutes les fonctions core + tests des principaux blocs et endpoints | ⬜ |
| M4 | fin S7 | Feature avancé, polish, APK release, `docs/report.pdf`, slides, tag `v1.0.0`, code freeze | ⬜ |
| S8 | S8 | Soutenance 25 min (3 setup + 7 slides + 7 démo 2 rôles + 8 questions) | ⬜ |

Annexe A checklists : M2 `⬜` · M3 `⬜` · M4 `⬜`
