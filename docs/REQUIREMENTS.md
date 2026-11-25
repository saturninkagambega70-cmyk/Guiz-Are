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
| C1 | Enseignant crée des QCM (choix multiples) avec minuteur | ✅ | `quiz.service.create` + `timeLimitSeconds` (10s–2h, validé) |
| C2 | Étudiant rejoint un cours avec un code | ✅ | `course.service.joinByCode` + écran join optimiste (app) |
| C3 | Étudiant passe un quiz **une seule fois** | ✅ | clé unique (quizId, studentId, attemptIndex) → concurrent = 409, testé |
| C4 | **Notation automatique côté serveur** | ✅ | `submitAttempt` note côté serveur, test « la note est calculée par le serveur » |
| C5 | Résultats par question **et** par étudiant | ✅ | `getResults` (élève : la sienne ; teacher : toute la classe) + écran résultats app |
| C6 | Classement (leaderboard) | ✅ | API ✅ + écran Leaderboard (LeaderboardPage, route `/courses/:courseId/quizzes/:quizId/leaderboard`, liens depuis QuizzesPage et QuizFinished) |

### Règles serveur (§4 T17 — là où les points se perdent, les tester en premier)

| # | Règle | État | Test |
|---|---|---|---|
| R1 | Les bonnes réponses ne sont **jamais** envoyées au client avant soumission | ✅ | `select:false` + `toPublicQuestion()` · 5 tests API + 1 test bloc (pas de champ correction côté client) |
| R2 | Le minuteur est imposé **côté serveur** (pas de confiance au client) | ✅ | `deadlineAt` calculé serveur, tardif → `expired` score 0 · testé |
| R3 | Une seule tentative par étudiant (sauf autorisation explicite) | ✅ | index unique → E11000 mappé 409 · testé (dont course concurrent) |

---

## 1. API — Node.js + MongoDB (§3.1)

| # | Exigence | État | Preuve |
|---|---|---|---|
| A1 | Node ≥24, Express 5, Mongoose, TypeScript type-checké en CI | ✅ | Node 24.22.3, Express 5.1, `tsc --noEmit` dans la CI |
| A2 | Couches : routes, controllers, services, models — un module par ressource | ✅ | modules `auth/ courses/ quizzes/ attempts/ users/`, `core/` transverse |
| A3 | Config en variables d'env, validées au démarrage · aucun secret en Git | 🟨 | `.env.example`, CI secret check |
| A4 | Tout body/query/path validé par schéma (Zod) · champs inconnus droppés | ✅ | `core/validate.ts` sur chaque route · test « drops unknown fields » |
| A5 | Format d'erreur unique + codes HTTP significatifs | ✅ | `core/errors.ts` · tests 404/409/410/422/429 |
| A6 | Argon2id · access token court · refresh rotatif hashé · logout révoque | ✅ | Argon2id passwords, refresh HMAC-SHA256 rotatif · 6 tests dont anti-vol de famille |
| A7 | Autorisation objet sur chaque ressource · ≥1 règle avec rôles (teacher/student) | ✅ | 404 anti-fuite sur chaque ressource · 6 tests « B ne touche rien de A » |
| A8 | ≥3 ressources liées entre elles (courses → quizzes → questions → attempts) | ✅ | 4 ressources + `courseId`/`quizId`/`attemptId` propagés |
| A9 | Pagination sur chaque liste · page size capée · filtre/recherche sur ≥1 liste | ✅ | `MAX_PAGE_SIZE=50`, `search` sur courses+quizzes, filtre `quizId` sur attempts |
| A10 | Index sur les champs filtrés et triés | ✅ | index sur `code`, `teacherId`, `courseId`, `quizId`, `studentId`, clé unique composite |
| A11 | helmet, rate limiting sur l'auth, limite de taille de body | ✅ | helmet + 100/min global + 10/min auth + 100kb · test flood → 429 |
| A12 | Tests d'intégration : auth + opérations principales + **1 test d'autorisation par ressource** (user B ≠ user A) | ✅ | **33 tests** (`auth.integration`, `quiz-rules.integration`) |
| A13 | Doc API : table d'endpoints README + fichier `requests.http` | ✅ | table 24 endpoints dans le README + `api/requests.http` exécutable |
| A14 | API déployée en HTTPS (Atlas + hébergeur) | 🟨 | `api/render.yaml`, `api/DEPLOYMENT.md`, `api/Dockerfile` écrits · **comptes/credentials à créer avec l'équipe** |

## 2. App Flutter (§3.2)

| # | Exigence | État | Preuve |
|---|---|---|---|
| F1 | Flutter stable · feature-first domain/data/presentation · domain sans Flutter/Dio | ✅ | Flutter 3.50.1 · `core/` + `features/{auth,courses,quizzes}/` en 3 couches |
| F2 | BLoC/Cubit pour l'état · aucune logique métier dans les widgets | ✅ | AuthBloc, CoursesBloc, QuizzesBloc · widgets = affichage uniquement |
| F3 | Contrats de repository dans domain · implémentations dans data · failures mappées une fois (Result/Failure) | ✅ | contrats dans `domain/`, `Dio*Repository` dans `data/`, `mapDioError` unique |
| F4 | DI avec composition root unique (get_it) | ✅ | `core/di/injection.dart` seul point d'enregistrement |
| F5 | Navigation déclarative + garde de route liée à l'état d'auth (go_router) | ✅ | `redirect()` sur l'état AuthBloc + splash anti-clignotement |
| F6 | Tokens en storage sécurisé · refresh automatique concurrence-safe | ✅ | Keystore/Keychain + intercepteur à verrou single-flight (1 seul refresh en vol) |
| F7 | Chaque écran qui charge : loading / empty / error+retry / content distincts | ✅ | 4 états distincts sur courses, quizzes, prise de quiz, login |
| F8 | ≥1 update optimiste avec rollback · ≥1 transformer d'événement délibéré (debounce search…) | ✅ | join optimiste + rollback testé · `debounceTime(300ms)+switchMap` testé (1 requête pour 3 frappes) |
| F9 | Cache puis network pour la liste principale (démarrage offline) | ✅ | `SharedPreferences` cacheé de la liste + affichage immédiat (`isFromCache`) · 3 bloc tests |
| F10 | Forms validés côté client · erreurs serveur 422 affichées près des champs | ✅ | validate() client + `fieldErrors` serveur injectées sous chaque champ |
| F11 | `bloc_test` pour chaque bloc/cubit avec logique (succès + échec) | ✅ | **18 tests** (auth 7, courses 6, quizzes 5) dont échecs et rollback |
| F12 | `flutter analyze` propre (flutter_lints+) · code formaté | ✅ | `flutter analyze`: No issues found · `dart format` OK |
| F13 | URL API via `--dart-define`, pas dans le code source | ✅ | `ApiConfig.baseUrl = String.fromEnvironment('API_URL')` |
| F14 | Build release (APK) installé et démontré sur un vrai téléphone | ⬜ | |

## 3. Pratiques d'équipe (§3.3)

| # | Exigence | État | Preuve |
|---|---|---|---|
| P1 | Monorepo unique `api/` + `app/` · instructeur invité dès M0 | 🟨 | repo local (sans remote) — guide dans README, à faire avec l'équipe GitHub |
| P2 | Branches + PR revues · aucun push direct sur main après M1 | ⬜ | |
| P3 | CI sur chaque PR : typecheck+tests API · format+analyze+tests app | 🟨 | `.github/workflows/ci.yml` écrit · **jamais exécutée** (aucun remote) |
| P4 | Tableau d'issues à jour | ⬜ | |
| P5 | Historique Git montrant la contribution de chacin sur toute la période | ⬜ | |

## 4. Feature avancé (§3.4) — au moins un

| # | Feature | État | Preuve |
|---|---|---|---|
| AD1 | **Quiz en direct temps réel (WebSocket)** : un changement opé per apparaît sur l'autre appareil sans refresh — *décision du groupe* | ✅ | API (LiveRooms/live.service/routes) + App (LiveQuizBloc/Page) · 8 tests A12 |
| AD2+ | Bonus possibles (+2 pts chacun) : push FCM, analytics (pipeline Mongo), i18n FR/EN… | ⬜ | |

## 5. Interdits (§3.5) — vérifier avant chaque merge

- ✅ Aucun backend-as-a-service (Firebase/Supabase/Appwrite) pour les données core
- ✅ Aucun state management autre que BLoC/Cubit
- 🟨 Aucune ligne de code que le groupe ne sait pas expliquer (y compris généré par IA) — relecture + déclaration IA au rapport (§8) en cours

---

## 6. Livrables (§5) et jalons

| Jalon | Date | Livrable | État |
|---|---|---|---|
| M0 | S1 | Membres + sujet T17 + repo partagé (prof invité) | ✅ repo local + matrice REQUIREMENTS, remote GitHub manquant (guide README) |
| M1 | fin S2 | `docs/design.pdf` (6-10 p.) : user stories, modèle de données, table d'endpoints, wireframes, diagrammes, plan | ✅ |
| M2 | fin S4 | Auth bout-en-bout (register/login/refresh/logout), 1 ressource listée dans l'app, CI verte, API déployée | ⬜ |
| M3 | fin S6 | Toutes les fonctions core + tests des principaux blocs et endpoints | ⬜ |
| M4 | fin S7 | Feature avancé, polish, APK release, `docs/report.pdf`, slides, tag `v1.0.0`, code freeze | ⬜ |
| S8 | S8 | Soutenance 25 min (3 setup + 7 slides + 7 démo 2 rôles + 8 questions) | ⬜ |

Annexe A checklists : M2 `⬜` · M3 `⬜` · M4 `⬜`
